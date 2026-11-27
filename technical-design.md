# Technical Design — williampickup.org Static Site Generator

**Version:** November 2026  
**File:** `build.rb` (~980 lines), ERB templates, YAML data

---

## Contents

- [Overview](#overview)
- [Directory Layout](#directory-layout)
- [Configuration Block](#configuration-block)
- [Front Matter Parsing](#front-matter-parsing)
- [The Dateable Module](#the-dateable-module)
- [Model Classes](#model-classes)
  - [attr_reader](#attr_reader)
  - [One-line method syntax](#one-line-method-syntax)
  - [Safe navigation operator](#safe-navigation-operator)
  - [Array coercion with reject](#array-coercion-with-reject)
  - [Boolean coercion](#boolean-coercion)
  - [The css_classes method](#the-css_classes-method)
  - [reading_time](#reading_time)
  - [Book cover URLs](#book-cover-urls)
  - [Journey](#journey)
- [Markdown Rendering](#markdown-rendering)
- [The Renderer Class](#the-renderer-class)
  - [render and partial](#render-and-partial)
  - [make_binding](#make_binding)
  - [Helper methods on Renderer](#helper-methods-on-renderer)
- [ERB Template Mechanics](#erb-template-mechanics)
  - [The local variable block pattern](#the-local-variable-block-pattern)
  - [Calling partials from templates](#calling-partials-from-templates)
  - [Conditional rendering](#conditional-rendering)
  - [Inline Ruby in output tags](#inline-ruby-in-output-tags)
  - [The head partial and extra_css](#the-head-partial-and-extra_css)
- [The Build Function](#the-build-function)
  - [Content loading](#content-loading)
  - [partition](#partition)
  - [Hash with a default block](#hash-with-a-default-block)
  - [select with Symbol#to_proc](#select-with-symbolto_proc)
  - [The sitemap template as data builder](#the-sitemap-template-as-data-builder)
  - [Generated text files](#generated-text-files)
  - [The guard at the bottom](#the-guard-at-the-bottom)
- [Partial Conventions](#partial-conventions)
  - [post_card partial](#post_card-partial)
- [Static Asset Handling](#static-asset-handling)
- [Feed Templates](#feed-templates)
- [The write Helper](#the-write-helper)
- [Environment Variable Override](#environment-variable-override)
- [Dependency Summary](#dependency-summary)
- [Data Flow Summary](#data-flow-summary)
- [send_webmentions.rb](#send_webmentionsrb)
  - [require_relative and the library boundary](#require_relative-and-the-library-boundary)
  - [State file design](#state-file-design)
  - [Incremental save](#incremental-save)
  - [Link extraction](#link-extraction)
  - [Seed mode](#seed-mode)
- [The Nova Task System](#the-nova-task-system)
  - [config.sh — shared configuration](#configsh--shared-configuration)
  - [build.sh and build-drafts.sh](#buildsh-and-build-draftssh)
  - [watch.sh](#watchsh)
  - [new-post.sh and new-note.sh](#new-postsh-and-new-notesh)
  - [promote-note.sh](#promote-notesh)
  - [publish-draft.sh, pagefind.sh, taxonomy-cheatsheet.sh](#publish-draftsh-pagefindsh-taxonomy-cheatsheetsh)
  - [deploy.sh](#deploysh)
- [GitHub Actions Deployment Pipeline](#github-actions-deployment-pipeline)
  - [Step by step](#step-by-step)
- [CSS Architecture](#css-architecture)
  - [Fragments and bundles](#fragments-and-bundles)
  - [Compositions, utilities and prose](#compositions-utilities-and-prose)
  - [Design tokens](#design-tokens)
  - [color-mix()](#color-mix)
  - [clamp() for fluid spacing](#clamp-for-fluid-spacing)
  - [Theme switching](#theme-switching)
  - [Category colour palette](#category-colour-palette)
  - [Self-hosted fonts](#self-hosted-fonts)

---

## Overview

The generator is a single Ruby script — `build.rb` — that reads source content from a set of convention-named directories, renders HTML through ERB templates, and writes a complete, self-contained static site into an output directory. There are no external frameworks, no build graphs, and no plugin system. The full build pipeline runs top-to-bottom in a single pass.

The design is deliberately conservative. Ruby is used as a scripting language, not as a framework — data flows in one direction (source → model → renderer → file), and every step is readable without reference to documentation.

---

## Directory Layout

```
williampickup-ssg/
├── build.rb                  # The entire build pipeline
├── send_webmentions.rb       # Post-build webmention dispatch (reuses build.rb models)
├── update_book_covers.rb     # Fetches/normalises book covers into assets/books/ (reuses build.rb models)
├── taxonomy.rb               # Writes taxonomy.md, a categories/tags cheatsheet (reuses build.rb)
├── pagefind.yml              # Pagefind indexing settings, shared by CI and local runs
├── deploy.sh                 # Local build + Pagefind index (deploys happen in CI)
├── extract.rb                # One-time Tinderbox migration tool — retired
├── Gemfile                   # One gem: kramdown
│
├── _posts/                   # Published long-form posts (Markdown + YAML front matter)
├── _drafts/                  # Draft posts — only included when --drafts flag is passed
├── _notes/                   # Short-form notes
├── _journeys/                # Undated photo essays
├── _photos/                  # Photo metadata files
├── _books/                   # Book records
├── _pages/                   # Static pages (bio, colophon, search, blogroll)
│
├── _templates/               # One .html.erb file per page type
├── _partials/                # Reusable ERB fragments (prefixed with _)
├── _data/                    # nav.yml, now.yml, blogroll.yml, series.yml, webmentions_sent.json
│
├── css/
│   ├── src/                  # CSS fragments (NN-name.css) — bundled by build.rb, not copied
│   └── blogroll.css          # Copied verbatim to output
├── javascript/               # Copied verbatim to output
├── fonts/                    # Copied verbatim to output
├── assets/                   # Copied verbatim to output
├── tools/                    # css_usage.py (CSS usage report), Publit Upload.app
│
├── worker/                   # Cloudflare Worker feed proxy for the blogroll (deployed separately)
├── .github/workflows/        # deploy.yml — CI build and GitHub Pages deploy
└── .nova/                    # Nova editor tasks and scripts
```

The output goes to `_out/` by default, overridable by the `SSG_OUT_DIR` environment variable. CI always uses the default `_out/`. The override exists for local builds: the Nova tasks set it so builds write to a local web server folder (`~/Sites/williampickup.org/_site`) without CI needing to know that path.

---

## Configuration Block

At the top of `build.rb`, a set of Ruby constants defines all site-level values:

```ruby
SITE_URL       = 'https://williampickup.org'
SITE_TITLE     = 'William Pickup'
SITE_DESC      = 'A personal notebook of making, reading, travelling, photography, and simpler ways of living.'
AUTHOR_NAME    = 'William Pickup'
AUTHOR_EMAIL   = 'will@williampickup.org'
COPYRIGHT_YEAR = Date.today.year

DEFAULT_OG_IMAGE  = "#{SITE_URL}/assets/WP-at-Stromlo.webp"  # og:image fallback
THEME_COLOR_LIGHT = '#f5f3ee'   # <meta name="theme-color"> and manifest.json
THEME_COLOR_DARK  = '#1c1916'
LISTENBRAINZ_USER = 'Wpickup'   # home page "Listening to" line; '' disables it
REPO_URL          = 'https://github.com/wpickup/williampickup-ssg'  # footer commit link
```

`TOPIC_LABELS` (a frozen hash of topic key → label) is the one closed vocabulary in the build. `taxonomy.rb` loads `build.rb` and uses the same constant, so the topic list only has to be maintained here.

These are Ruby **constants** (names beginning with a capital letter), which means Ruby will emit a warning if anything tries to re-assign them. Using constants rather than variables makes it immediately clear that these values are fixed for the lifetime of the build and safe to reference from anywhere — templates, models, helper methods — without being passed as arguments.

`BUILD_STAMP` and `BUILD_SHA` are computed once at startup:

```ruby
BUILD_STAMP = Time.now.utc.strftime("%-d %b '%y, %H:%M UTC")
BUILD_SHA   = begin
  sha = `git rev-parse --short HEAD 2>/dev/null`.strip
  sha.empty? ? nil : sha
rescue StandardError
  nil
end
```

`BUILD_SHA` uses a **backtick expression** — Ruby's notation for running a shell command and capturing its standard output as a string. The `2>/dev/null` redirect suppresses stderr so the build doesn't print a Git error when the project is not in a Git repository. The `rescue StandardError` wraps the whole block in case Git is not installed at all, returning `nil` gracefully. This is a `begin…rescue…end` block used as an expression — Ruby allows rescue at expression level, meaning the whole construct evaluates to either the SHA string or `nil`, and that value is assigned directly to the constant.

The `%-d` format code in `strftime` suppresses the leading zero from the day number (so `3` rather than `03`). Using UTC rather than the system local time ensures the stamp is identical whether the build runs locally in Sydney or on a GitHub Actions runner in an unknown timezone.

`DRAFTS` is set from the command-line arguments:

```ruby
DRAFTS = ARGV.include?('--drafts')
```

`ARGV` is Ruby's built-in array of command-line arguments. This evaluates to `true` or `false` at startup, making `DRAFTS` a boolean constant that the rest of the build can test anywhere without needing to pass it through function arguments.

`STATIC_DIRS` uses a **map transformation** on a literal array of directory names:

```ruby
STATIC_DIRS = %w[css javascript fonts assets].map { |d| File.join(SRC_DIR, d) }
```

`%w[...]` is Ruby's **word array literal** — it creates an array of strings split on whitespace without requiring quotes or commas. The `map` block then converts each bare name into a fully-qualified absolute path, which is what `FileUtils.cp_r` requires later.

---

## Front Matter Parsing

Every content file uses YAML front matter in the Jekyll convention:

```
---
title: Walking the Coast to Coast
date: 2024-09-12
topics:
  - places-experiences
---

Body text begins here...
```

The parsing function uses a **regular expression with two numbered capture groups** applied via `=~`:

```ruby
def parse_frontmatter(path)
  raw = File.read(path, encoding: 'utf-8')
  if raw =~ /\A---\s*\n(.*?)\n---\s*\n(.*)\z/m
    fm   = YAML.safe_load($1, permitted_classes: [Date, Time]) || {}
    body = $2.strip
  else
    fm   = {}
    body = raw.strip
  end
  [fm, body]
end
```

Several things worth examining here:

- `\A` anchors the match to the very start of the string (as opposed to `^`, which matches the start of any line). This ensures the function only recognises front matter if the file starts with `---`, not if `---` appears somewhere in the body.
- `\z` anchors to the very end of the string.
- The `m` flag after the closing `/` enables **multiline mode**, which makes `.` match newline characters. Without it, the `(.*?)` inside the front matter block and the `(.*)` for the body would stop at the first newline.
- `(.*?)` uses a **lazy (non-greedy) quantifier** — it matches as few characters as possible. This is essential: it makes the regex stop at the first closing `---` rather than the last one in the file if the body happens to contain `---`.
- `$1` and `$2` are Ruby's **match data globals** — they hold the content of the first and second capture groups from the most recent `=~` match. `$1` is the YAML front matter text; `$2` is the body.
- `YAML.safe_load` with `permitted_classes: [Date, Time]` is a security boundary. Plain `YAML.load` executes arbitrary Ruby objects from YAML (a known vulnerability). `safe_load` restricts deserialisation to basic types; the `permitted_classes` option adds only `Date` and `Time`, which are needed because YAML natively represents ISO date strings as Ruby `Date` objects.
- The `|| {}` after `safe_load` handles the edge case of an empty front matter block — an empty YAML document evaluates to `nil`, and `nil || {}` returns the empty hash.
- The function returns an **array literal** `[fm, body]`, which callers receive using Ruby's **multiple assignment**: `fm, body = parse_frontmatter(path)`. Ruby unpacks the array into the two variables in one step.

---

## The Dateable Module

The five content-bearing model classes (Post, Note, Photo, Book, Journey) need to coerce dates from YAML into Ruby `Date` objects. Rather than copying the method into each class, it is extracted into a module:

```ruby
module Dateable
  private
  def coerce_date(val)
    return val if val.is_a?(Date)
    Date.parse(val.to_s)
  rescue ArgumentError
    nil
  end
end
```

`module` in Ruby is a namespace that can be **mixed in** to a class with `include`. When a class calls `include Dateable`, the module's methods become instance methods of that class, as if they had been defined directly on it. This is Ruby's principal mechanism for sharing behaviour without inheritance — it avoids the coupling that a shared base class would create while keeping the logic in one place.

The `private` declaration before the method definition means `coerce_date` is only callable from within the class itself, not from outside. This is appropriate because it is an implementation detail of construction, not part of the public interface.

The early-return `return val if val.is_a?(Date)` handles the common case where YAML has already deserialized the value to a `Date` object (which happens when the value is an unquoted ISO date like `2024-09-12`). The rescue catches only `ArgumentError`, which is what `Date.parse` raises for an unparseable string — not a bare `rescue` that would swallow all exceptions including programming errors.

---

## Model Classes

There are six model classes: `Post`, `Note`, `Photo`, `Book`, `Journey`, and `Page` (the only one without dates, so it doesn't include `Dateable`). They follow a consistent pattern: the constructor receives a file path, calls `parse_frontmatter`, and assigns all front matter fields to instance variables. Computed properties are expressed as methods.

### attr_reader

```ruby
attr_reader :slug, :title, :date, :description, :lede,
            :categories, :tags, :topics, ...
```

`attr_reader` is a Ruby macro — a class method that generates simple getter methods at class-definition time. Each symbol in the list becomes a method that returns the corresponding instance variable. Writing `attr_reader :slug` is exactly equivalent to writing:

```ruby
def slug
  @slug
end
```

This is pure convenience — it eliminates repetitive boilerplate while keeping the public interface explicit. Only `attr_reader` is used (not `attr_writer` or `attr_accessor`), which means the attributes are **read-only from outside** the class. The instance variables are only set in `initialize`.

### One-line method syntax

Ruby 3.0 introduced a concise method definition syntax using `=`:

```ruby
def type          = 'post'
def url_path      = "#{draft ? 'drafts' : 'posts'}/#{slug}.html"
def url           = "#{SITE_URL}/#{url_path}"
def primary_topic = topics.first
def date_display  = date&.strftime('%-d %B %Y') || ''
def date_iso      = date&.iso8601 || ''
def year          = date&.year
```

These are **endless methods** — they define a method whose body is a single expression, with no `end` keyword required. They are equivalent to full `def…end` blocks but communicate clearly that the method is a pure computation returning one value.

### Safe navigation operator

The `&.` operator (sometimes called the "lonely operator") is used throughout the model methods:

```ruby
def date_display = date&.strftime('%-d %B %Y') || ''
def date_iso     = date&.iso8601 || ''
def year         = date&.year
```

`date&.strftime(...)` means: call `strftime` on `date` if `date` is not `nil`; if `date` is `nil`, return `nil` without raising a `NoMethodError`. Without it, a post with no date would raise an exception when `date_display` was called, because `nil` does not have a `strftime` method. The trailing `|| ''` converts any remaining `nil` to an empty string, which is safe to interpolate into HTML.

### Array coercion with reject

```ruby
@categories = Array(fm['categories']).reject(&:empty?)
@tags       = Array(fm['tags']).reject(&:empty?)
@topics     = Array(fm['topics']).reject(&:empty?)
```

`Array(value)` is a Ruby kernel method that **safely converts any value to an array**. If `value` is already an array, it is returned unchanged. If it is `nil`, an empty array is returned. If it is a single string, it is wrapped in a one-element array. This handles the three cases that can appear in YAML: a key that is absent (nil), a key with one string value, or a key with a proper list. Without this, the code would need an explicit type check.

`reject(&:empty?)` removes any blank strings that might slip through. The `&:empty?` syntax converts the symbol `:empty?` into a **proc** using `Symbol#to_proc`, and passes it as a block to `reject`. It is equivalent to `reject { |s| s.empty? }` but more concise.

### Boolean coercion

```ruby
@featured    = fm['featured'] == true
@has_sidenotes = fm['has_sidenotes'] == true
@draft       = fm['draft'] == true || force_draft
```

YAML parses `true` and `false` as Ruby booleans, but a missing key returns `nil`. Comparing with `== true` ensures the instance variable is always a genuine Ruby boolean, never `nil`. This matters because the variable is used in boolean contexts throughout templates and the build loop.

### The css_classes method

```ruby
def css_classes
  classes = ['h-entry']
  classes << "cat--#{primary_topic}" if primary_topic
  classes << 'has-sidenotes'         if has_sidenotes
  classes << "layout--#{layout}"    if layout && layout != 'standard'
  classes.join(' ')
end
```

This builds the `class` attribute string for the `<article>` element by starting with a base array and conditionally appending to it with `<<` (the array append operator), using **postfix if** — Ruby's inline conditional that reads as natural English: "append this if that". The final `join(' ')` converts the array to a space-separated string. This pattern is cleaner than string concatenation with conditionals because each class is handled independently and the base case is always guaranteed.

### reading_time

```ruby
def reading_time
  words = content_html.gsub(/<[^>]+>/, '').split.length
  "#{[(words / 200.0).ceil, 1].max} min read"
end
```

This strips HTML tags with a simple regex, splits on whitespace to count words, and divides by 200 (a standard words-per-minute estimate, using `200.0` to force **floating-point division** rather than integer division). `.ceil` rounds up to the nearest whole minute. `[result, 1].max` ensures the minimum is 1 minute even for very short posts — `Array#max` on a two-element array is a clean way to express a lower bound without an `if` statement.

### Book cover URLs

```ruby
def source_cover_url
  return cover_url if cover_url
  return nil unless isbn
  "https://covers.openlibrary.org/b/isbn/#{isbn}-M.jpg"
end

def cover_src
  path = local_cover_path
  return nil unless path
  "#{SITE_URL}/assets/books/#{File.basename(path)}"
end

private

def local_cover_path
  Dir[File.join(SRC_DIR, 'assets', 'books', "#{slug}.*")].first
end
```

`cover_src` is what templates actually call, and it never reaches the network — it just looks for `assets/books/<slug>.*` on disk (`local_cover_path`, a **guard clause** again: `return nil unless path` stops immediately if nothing's there) and returns a self-hosted URL if it finds one. This is a deliberate split from an earlier version of this method, which built an OpenLibrary or `cover_url` link directly and handed it straight to the browser — a live hotlink to a third party on every page view. OpenLibrary's cover CDN turned out to be unreliable enough that covers would silently fail to load. `source_cover_url` keeps the exact same guard-clause logic (`return cover_url if cover_url`, `return nil unless isbn`) that `cover_src` used to have, but it's now just a *source to fetch from once*, used by `update_book_covers.rb` — a separate script, not `build.rb` — to populate `assets/books/` ahead of time. By the time the site actually builds, `cover_src` is reading a file that's already there; nothing at build or page-load time depends on a third-party host being up.

### Journey

`Journey` looks like a stripped-down `Post`: it has `title`, `description`, `lede`, hero-image fields, `layout` and `draft`, but no `date`, topics, categories, tags or series. It has an `updated` date instead, shown as "Last updated July 2026". Two defaults differ from `Post`:

```ruby
@layout = fm['layout'] || 'photo-essay'
@draft  = fm['draft'] == true          # no force_draft — there's no _drafts/ equivalent
```

`load_journeys` sorts by `[updated, title]` descending, so `/journeys.html` shows the most recently updated journey first. An undated journey gets `Date.new(1970)`, which sorts it last, and the title breaks ties so the order doesn't depend on the order `Dir[]` returns files in. Journeys are kept out of the blog listing, archives and feeds simply because they're never added to the `posts` array.

---

## Markdown Rendering

```ruby
def md_to_html(text)
  return '' if text.nil? || text.empty?
  text = text.gsub(/~~(.+?)~~/m, '<del>\1</del>')
  text = text.gsub(/==(.+?)==/m, '<mark>\1</mark>')
  html = Kramdown::Document.new(text, input: :kramdown, smart_quotes: 'lsquo,rsquo,ldquo,rdquo', hard_wrap: false).to_html
  apply_smallcaps(html)
end
```

Every Markdown body (posts, notes, journeys, photos, books and pages) passes through this function. There are three stages:

1. **Pre-processing.** Two regex substitutions add syntax Kramdown doesn't have: `~~text~~` becomes `<del>` and `==text==` becomes `<mark>`. Before they run, code is set aside so they can't touch it. `FENCED_CODE_RE` matches ```` ``` ```` or `~~~` fenced blocks; each is rewritten as a Kramdown `~~~` fence, since Kramdown doesn't understand backtick fences. The new fence is one tilde longer than the longest tilde run in the code, so code containing `~~~` can't close it early. `INLINE_CODE_RE` matches `` `code spans` ``. Each piece of code is stored in an array and replaced with a `"\u0000N\u0000"` placeholder (a NUL character can't appear in normal Markdown), the substitutions run, and the placeholders are swapped back. The `guard` lambda keeps the store-and-replace step in one place for both regexes.
2. **Kramdown** with its native `kramdown` input format, not GFM. GFM tables and autolinked bare URLs aren't supported, while Kramdown extras such as `{: .class}` attribute lists are. `smart_quotes` sets the curly-quote characters to use. `syntax_highlighter: nil` makes Kramdown emit plain `<code class="language-x">` even if the Rouge gem is installed, leaving highlighting to Prism in the browser. `has_code_blocks?(html)` checks the output for that class, and the post and journey templates use it to include `_partials/_prism.html.erb` only when needed.
3. **`apply_smallcaps`** wraps runs of two or more capital letters in `<span class="acr">` so CSS can set them in small caps. It avoids changing `<pre>`/`<code>` contents by first swapping each of those blocks for a numbered placeholder, then running the substitution only on text between `>` and `<`, which skips tag attributes, and finally restoring the protected blocks.

---

## The Renderer Class

```ruby
class Renderer
  def initialize(all_posts, nav_data = {}, pages = [])
    @all_posts  = all_posts
    @nav_data   = nav_data
    @page_slugs = pages.map(&:slug)
  end
  ...
end
```

`nav_data = {}` and `pages = []` are **default parameters** — if `Renderer.new` is called with fewer arguments, they default to empty collections rather than raising an `ArgumentError`. This makes the class slightly more flexible without requiring callers to always supply every piece of data.

The `Renderer` is constructed once at the start of `build()` (`Renderer.new(posts, nav_data, pages)`) and shared across the entire build. It holds three pieces of state: the full post list (used for cross-linking between posts), the navigation data (used by every header and footer partial), and the slugs of the static pages being built this run (so templates can check a page exists before linking to it). Everything else is passed in as locals per render call.

### render and partial

```ruby
def render(template_name, locals = {})
  @template = template_name.to_s
  path     = File.join(TEMPLATES_DIR, "#{template_name}.html.erb")
  template = ERB.new(File.read(path), trim_mode: '-')
  b        = make_binding(locals)
  template.result(b)
end

def partial(name, locals = {})
  locals = locals.merge(extra_css: page_stylesheets(locals[:extra_css])) if name.to_s == 'head'
  path     = File.join(PARTIALS_DIR, "_#{name}.html.erb")
  template = ERB.new(File.read(path), trim_mode: '-')
  b        = make_binding(locals)
  template.result(b)
end
```

These two methods are nearly identical in structure, differing only in which directory they look in and whether they prepend an underscore to the filename (the underscore convention signals that a file is a partial, not a standalone page). Each call reads the template file fresh from disk, compiles it into an `ERB` object, and evaluates it in a custom binding.

`ERB.new(source, trim_mode: '-')` is the core template compilation step. The `trim_mode: '-'` option enables **dash trimming**: any ERB tag that ends with `-%>` will consume the newline that follows it in the template source, preventing blank lines from appearing in the rendered output. This is particularly important in loops — without it, each iteration of a post list would emit extra blank lines between list items.

`template.result(b)` evaluates the compiled template using binding `b` and returns the result as a string.

Two lines go beyond the basics. `render` records the template name in `@template`, and `partial` uses it when it is asked for the `head` partial: it merges a computed `extra_css` list into the locals, so every page's `<head>` links the right stylesheets without each template having to say so (see [Fragments and bundles](#fragments-and-bundles)). The name is instance state rather than a parameter because the head partial is rendered from inside the template that `render` is already running.

### make_binding

```ruby
def make_binding(locals)
  b = binding
  locals.each { |k, v| b.local_variable_set(k, v) }
  b.local_variable_set(:renderer, self)
  b
end
```

This is the mechanism by which ERB templates access their data. `binding` is a Ruby keyword that captures the current **execution context** — the local variables, the self reference, and the block. It returns a `Binding` object that ERB uses as the scope in which to evaluate the template.

`b.local_variable_set(k, v)` injects each key-value pair from the `locals` hash into that binding as a named local variable. So when `render('post', post: post, root: '../')` is called, the template can reference `post` and `root` directly as variables — not as hash lookups, but as genuine locals in scope.

The final `b.local_variable_set(:renderer, self)` injects the `Renderer` instance itself into the binding as `renderer`. This is how templates call `renderer.partial(...)`, `renderer.topic_label(...)`, and `renderer.breadcrumb_ld(...)`, so each template has a reference to the object that rendered it.

Templates can also call `h(...)` and `publit_srcset(...)` without a receiver. That works because `binding` is called inside a `Renderer` instance method, so the captured binding's `self` *is* the renderer, and a bare method call in the template resolves against it. The explicit `renderer` local makes those calls read clearly, but it isn't what makes them work. Top-level constants (`SITE_URL`, `BUILD_SHA`, …) are visible in every template for the same reason.

### Helper methods on Renderer

```ruby
def h(str)           = CGI.escapeHTML(str.to_s)
def publit_srcset(url, fp = nil) ...
def publit_width(url, w) = url.sub(%r{(publit\.io/file/)}, "\\1w_#{w}/")
def topic_label(id)  = TOPIC_LABELS[id] || id.to_s.gsub('-', ' ').split.map(&:capitalize).join(' ')
```

`h` is the standard Rails convention for HTML-escaping, replicated here without the framework. `CGI.escapeHTML` converts `<`, `>`, `&`, `"`, and `'` to their HTML entity equivalents. `.to_s` ensures that even a `nil` value becomes the empty string `""` rather than raising a `NoMethodError`.

`publit_srcset` generates a `srcset` attribute for Publitio CDN images. It works by inserting a width token into the URL path:

```ruby
def publit_width(url, w) = url.sub(%r{(publit\.io/file/)}, "\\1w_#{w}/")
```

`%r{...}` is Ruby's **regex literal** using braces as delimiters instead of the more common `/…/`. Braces are used here because the URL contains forward slashes, which would need escaping if `/…/` delimiters were used. The capture group `(publit\.io/file/)` matches the CDN path fragment, and `"\\1w_#{w}/"` replaces it with the same fragment followed by the width variant. `\\1` in the replacement string is a **backreference** to the first capture group; the double backslash is needed because the replacement string is a Ruby string literal where `\1` would otherwise be interpreted as an escape sequence.

`topic_label` uses a **fallback chain**: if the topic ID exists in `TOPIC_LABELS`, return its human label; otherwise, construct a label by replacing hyphens with spaces, splitting into words, capitalising each word with `map(&:capitalize)`, and joining back with spaces. An unknown topic therefore still renders a sensible label. It gets no card colour, though, because that comes from a `.cat--*` rule in the CSS.

`page_built?(slug)` reports whether a static page is part of this build. `load_pages` has already dropped draft pages from a production build, so this is false for a draft page. The footer partial uses it to link the build stamp to `colophon.html` only when that page exists, rather than linking to a 404.

`breadcrumb_ld(items)` returns a `<script type="application/ld+json">` tag containing a schema.org `BreadcrumbList`, built from an ordered array of `[name, url]` pairs. The last pair (the current page) passes `nil` as its URL, matching the unlinked last crumb in the visible breadcrumb. `each_with_index.map do |(name, url), i|` uses **block parameter destructuring**: the parentheses unpack each two-element pair into `name` and `url`, and `i` is the index. Topic, category, series, journey, photo and gallery-highlights templates call it.

`page_stylesheets(extra = nil)` returns the list of stylesheets, after `site.css`, that the page being rendered should link: the `PAGE_BUNDLES` entry for `@template`, followed by anything the template passed as `extra_css`, with duplicates removed (`uniq` keeps the first occurrence, so order is preserved). A template with no entry gets a warning and an empty list. `Hash#fetch` with a block is the idiom: the block runs only when the key is missing.

`content_css(entry)` decides which extra stylesheets a post or journey needs because of what it contains. It adds `code.css` if `has_code_blocks?` finds a language-tagged block, `sidenotes.css` if the entry has the `has_sidenotes` flag (checked with `respond_to?`, since `Journey` has no such field) or its HTML matches `SIDENOTE_MARKUP` (a regex for `sidenote` or `marginnote` inside a `class` attribute, which catches a post that uses a margin note without the flag), and `layout-<name>.css` when `layout` is one of `CONTENT_LAYOUTS`. `post.html.erb` and `journey.html.erb` pass the result as `extra_css`.

`add_list_roles(html)` is applied to the output of `render`, not `partial`, so it runs once per finished page. Safari with VoiceOver drops list semantics from a list whose bullets are removed with `list-style: none`, and the reset removes them from every `<ul>`. The method adds `role="list"` to each `<ul>` or `<ol>` that has no `role` already, using the pattern `LIST_OPEN = /<(ul|ol)(?=[\s>])(?![^>]*\srole=)/`: a literal `<ul` or `<ol`, then a positive lookahead for whitespace or `>` (so `<ulx>` and `<object>` don't match), then a negative lookahead that fails if a `role=` attribute appears before the tag closes. `gsub` replaces the match with `<\1 role="list"`, where `\1` is whichever of `ul`/`ol` was captured. It returns early unless the output contains `<!DOCTYPE html`, so the feeds and sitemap are untouched. Code samples are safe because kramdown escapes angle brackets inside code blocks. Lists created later by JavaScript aren't covered.

---

## ERB Template Mechanics

ERB (Embedded Ruby) is part of Ruby's standard library. Templates are plain text files with two kinds of embedded tags:

| Tag | Behaviour |
|-----|-----------|
| `<%= expression %>` | Evaluates the expression and inserts the result into the output |
| `<%- ... -%>` | Executes Ruby code with no output; the `-` on either end trims adjacent whitespace/newlines |
| `<%# comment %>` | A comment — not output, not executed |

### The local variable block pattern

Every template begins with an assignment block:

```erb
<%
  page_title    = "#{post.title} — #{SITE_TITLE}"
  description   = post.description
  canonical_url = post.url
  og_type       = 'article'
  og_title      = post.title
  og_image      = post.image_url
  date_iso      = post.date_iso
  img           = publit_srcset(post.image_url, post.image_focal_point) if post.use_featured_image && post.image_url
  primary_topic = post.primary_topic
  topic_lbl     = renderer.topic_label(primary_topic)
-%>
```

The trailing `-%>` on the closing tag trims the newline that follows, so this block contributes no blank lines to the output. These assignments normalise data into consistently-named variables that the rest of the template uses, regardless of which model object provided them. The pattern keeps the template body clean — it doesn't need to know whether it is working with a `Post` or a `Note` for these purposes.

The `img = ... if post.use_featured_image && post.image_url` line uses **conditional assignment in expression position** — Ruby's `if` used as a modifier on the right of an assignment. If the condition is false, `img` is assigned `nil`, which is then tested later with `<%- if img -%>`. This means no image markup is output when either condition fails.

### Calling partials from templates

```erb
<%= renderer.partial('head',
      page_title: page_title, description: description,
      canonical_url: canonical_url, og_type: og_type, og_title: og_title,
      og_image: og_image, date_iso: date_iso, root: root) %>
```

This is a regular Ruby method call. The hash argument (the keyword-style key: value pairs) is Ruby's **implicit hash** syntax — when the last argument to a method is a hash, the braces are optional. `renderer.partial` looks up `_head.html.erb`, injects those key-value pairs as local variables into a binding, evaluates the ERB, and returns the rendered string, which `<%= ... %>` inserts into the output.

The `root` variable is a relative path prefix (`''`, `'../'`, or `'/'`) that differs depending on how deep in the output hierarchy a page sits. All asset and page links are constructed as `<%= root %>css/site.css` rather than absolute paths, so the site can be served from a subdirectory during local development and from the root in production without changing any links.

### Conditional rendering

```erb
<%- if img -%>
        <figure class="post-hero-image">
          <img
            src="<%= img[:src] %>"
            srcset="<%= img[:srcset] %>"
            ...
            <% img[:style] %>>
        </figure>
<%- end -%>
```

`img` is a hash returned by `publit_srcset` — a Ruby hash with symbol keys `:src`, `:srcset`, and `:style`. The `img[:src]` syntax accesses values by key. Inside the `<img>` tag, `img[:style]` emits the `style="object-position: ..."` attribute string directly when a focal point was specified, or an empty string when it was not — so no conditional block is needed for the attribute itself.

### Inline Ruby in output tags

The post template constructs links inline within ERB output tags:

```erb
<time class="dt-published" datetime="<%= post.date_iso %>">
  <%= post.date&.strftime('%-d %B') %>
  <a href="<%= root %>archive/<%= post.year %>.html"><%= post.year %></a>
</time>
```

```erb
<%= post.categories.map { |c|
      %(<a href="#{root}categories/#{c}.html">#{h(c)}</a>)
    }.join(', ') %>
```

The second example uses `map` with a block that returns a string using `%(...)` — Ruby's **percent literal for strings**, equivalent to double-quoted string with interpolation. `join(', ')` assembles the array into a comma-separated list. The `h(c)` call HTML-escapes the category name. This is more robust than building the string with concatenation because `map` + `join` naturally handles the zero, one, and many cases (empty string, no separator needed, comma-separated respectively).

### The head partial and extra_css

The `_head.html.erb` partial includes a mechanism for optional extra stylesheets:

```erb
<%- Array(defined?(extra_css) ? extra_css : nil).each do |sheet| -%>
  <link rel="stylesheet" href="<%= root %>css/<%= sheet %>">
<%- end -%>
```

`defined?(extra_css)` is a Ruby keyword that returns a string describing what `extra_css` is (`"local-variable"`, `"constant"`, etc.) if it exists in scope, or `nil` if it does not. This is necessary because the partial is used in many templates, most of which do not pass `extra_css` as a local. If the code simply referenced `extra_css` without the `defined?` guard, it would raise a `NameError` in templates that do not define it. The ternary wraps the check, and `Array(nil)` produces an empty array, so the loop body never executes when no extra CSS was requested.

In practice the guard is now a safety net. `Renderer#partial` always supplies `extra_css` for the head partial, built from the template's `PAGE_BUNDLES` entry plus whatever the template passed itself: the blogroll passes `['blogroll.css']`, and posts and journeys pass `renderer.content_css(post)`. The partial's own link to `css/site.css` comes first, so the core is always loaded before any bundle.

---

## The Build Function

`build()` is a single top-level function that orchestrates the entire pipeline:

```
1. Wipe and recreate OUT_DIR
2. Load all content (posts, notes, photos, books, journeys, pages) and data files
3. Construct one Renderer
4. Render each content item, writing to file (drafts to drafts/ only with --drafts)
5. Render all index and listing pages (blog, notes, gallery, reading, now,
   journeys, home, archive, topics, categories, series, static pages, 404)
6. Render feeds, sitemap, robots.txt, llms.txt, .well-known/security.txt, manifest.json
7. Copy static assets, then bundle the CSS (bundle_css)
```

### Content loading

Each content type has its own loader function following the same pattern:

```ruby
def load_posts
  from_posts = Dir[File.join(POSTS_DIR, '*.md')]
    .map { |p| Post.new(p) rescue (warn "Error loading #{p}: #{$!}"; nil) }
  from_drafts = Dir.exist?(DRAFTS_DIR) ? Dir[File.join(DRAFTS_DIR, '*.md')]
    .map { |p| Post.new(p, force_draft: true) rescue (warn "Error loading #{p}: #{$!}"; nil) } : []
  (from_posts + from_drafts)
    .compact.reject { |p| p.draft && !DRAFTS }
    .sort_by { |p| p.date || Date.new(1970) }.reverse
end
```

`Dir[pattern]` is Ruby's **glob expansion** — it returns an array of all file paths matching the pattern. This is a method call on the `Dir` class using the `[]` indexing operator (which is actually a method named `[]`), not a hash lookup.

The `rescue` on the same line as `.map { |p| Post.new(p) rescue ... }` is a compact form of **inline rescue**. If `Post.new(p)` raises any exception, the rescue clause runs instead, printing a warning and returning `nil`. This means a single malformed content file does not abort the entire build.

`$!` is Ruby's **global error variable** — it holds the most recently raised exception. Using it in the rescue clause prints the error message without needing to name the exception in the rescue signature (`rescue => e`).

`.compact` removes `nil` values from the array — the `nil` entries inserted by the inline rescue for any files that failed to load.

`.sort_by { |p| p.date || Date.new(1970) }.reverse` sorts by date, using `Date.new(1970)` (the Unix epoch) as a fallback for posts with no date, which sorts them to the end. `.reverse` produces descending (newest-first) order.

### partition

```ruby
published_posts, draft_posts = posts.partition { |p| !p.draft }
```

`partition` splits an array into two arrays in one pass based on whether the block returns true or false. The result is a two-element array that Ruby unpacks directly via multiple assignment. This is cleaner than two separate `select` calls and makes the intent explicit — the post list is divided into exactly two categories.

### Hash with a default block

```ruby
topic_groups = Hash.new { |h, k| h[k] = [] }
posts.each { |p| p.topics.each { |t| topic_groups[t] << p } }
```

`Hash.new { |h, k| h[k] = [] }` creates a hash whose **default block** is invoked whenever a key is accessed that does not yet exist. When `topic_groups['books-ideas']` is accessed for the first time, the block runs, creates an empty array for that key, and returns it. This means `topic_groups[t] << p` (append post `p` to the array for topic `t`) works correctly without first needing to check whether the key exists and initialise it. The block form (rather than `Hash.new([])`) is essential because `Hash.new([])` would share a single array object across all missing keys.

### select with Symbol#to_proc

```ruby
featured_posts = posts.select(&:featured).first(6)
now_books      = books.select(&:on_now_page)
```

`&:featured` converts the symbol `:featured` to a proc via `Symbol#to_proc`, producing the equivalent of `select { |p| p.featured }`. It is a concise way to filter a collection by a boolean attribute method.

### The sitemap template as data builder

The `sitemap.html.erb` template is notable because it builds its data structure in the front section rather than delegating that work to the builder:

```erb
<%
  urls = []
  urls << [SITE_URL + '/', Date.today.iso8601]
  posts.each { |p| urls << [p.url, (p.date || Date.today).iso8601] }
  notes.each { |n| urls << [n.url, (n.date || Date.today).iso8601] }
  ...
  journeys.each { |j| urls << [j.url, j.updated_iso.empty? ? nil : j.updated_iso] }

  %w[blog notes gallery reading now archive journeys].each { |slug| urls << ["#{SITE_URL}/#{slug}.html", nil] }
-%>
```

This builds an array of `[url, lastmod]` pairs before the XML output begins, then iterates over it. The two-element array pairs are a lightweight alternative to a struct — they work well here because the sitemap only needs two things about each URL.

`build()` passes the sitemap `posts.reject(&:draft)`, `notes.reject(&:draft)` and `journeys.reject(&:draft)`. That filter is redundant in a production build, which never loads drafts, but it keeps drafts out of the sitemap even in a `--drafts` build. `pages` is not filtered this way, so a `--drafts` build's sitemap does include draft pages.

### Generated text files

After the sitemap, `build()` writes four more files, all rebuilt on every build:

- **`robots.txt`**, a heredoc that disallows `/drafts/` and explicitly allows a list of named AI crawlers.
- **`llms.txt`**, assembled line by line into an array and joined with `"\n"`. It lists the 20 newest published posts, every topic from `TOPIC_LABELS`, published journeys (the section is skipped if there are none) and fixed links to the site's index pages.
- **`.well-known/security.txt`**, whose `Expires` value is `Date.today >> 12`. `Date#>>` adds months, so every build moves the expiry to a year ahead and it never lapses.
- **`manifest.json`**, a Ruby hash written out with `JSON.pretty_generate`.

### The guard at the bottom

```ruby
build if __FILE__ == $0
```

`__FILE__` is a Ruby special variable that holds the path of the current source file. `$0` is the path of the main script being run. They are equal when `build.rb` is executed directly (`ruby build.rb`), but not when another file loads it with `require_relative 'build'`. This guard is what allows `send_webmentions.rb` to do:

```ruby
require_relative 'build'
```

...and gain access to `Post`, `load_posts`, `Note`, `load_notes`, and all the helper functions, without triggering a full site build as a side effect. `update_book_covers.rb` uses the same pattern to call `load_books` and `Book#source_cover_url`. It is the standard Ruby pattern for a file that is both a standalone script and a reusable library.

`taxonomy.rb` does the same, reusing `parse_frontmatter`, `POSTS_DIR`/`DRAFTS_DIR`, `SRC_DIR` and `TOPIC_LABELS`. (An earlier version avoided loading `build.rb`, keeping its own copy of the parser and `eval`-ing `TOPIC_LABELS` out of the source text.)

---

## Partial Conventions

Partials are ERB files in `_partials/`, named with a leading underscore (`_header.html.erb`, `_post_card.html.erb`). They are called via `renderer.partial('header', ...)` — the method prepends the underscore and appends the extension.

The header and footer partials use a `defined?` guard for the `current` variable:

```erb
<%- nav = defined?(current) ? current : nil -%>
```

This identifies the active navigation item. Templates pass `current: 'writing'` (or `'reading'`, `'notes'`, etc.) to the header and footer when rendering, and the partial uses it to emit `aria-current="page"` on the matching navigation link:

```erb
<%= ' aria-current="page"' if nav && nav == item['current'] %>
```

The space before `aria-current` is significant — it is inside the string literal, so the attribute is separated from whatever precedes it in the tag.

### post_card partial

```erb
<%
  primary_topic  = post.primary_topic
  topic_lbl      = renderer.topic_label(primary_topic)
  all_topics_str = post.topics.join(';')
  all_tags_str   = post.tags.join(';')
  img            = publit_srcset(post.image_url, post.image_focal_point) if post.image_url
-%>
<li class="post-card<%= " cat--#{primary_topic}" if primary_topic %>"
    data-category="<%= all_topics_str %>"
    data-tags="<%= all_tags_str %>">
```

The `data-category` and `data-tags` attributes are **data attributes** read by `main.js` to implement client-side filtering. The semicolon-joined strings (`post.topics.join(';')`) are a simple encoding that JavaScript can split on to get an array of values.

Filtering hides cards with the `hidden` attribute, not inline styles. That works on cards that set `display: flex` only because the reset stylesheet has a global `[hidden] { display: none !important }` rule; without it an author `display` value would override the browser's own `[hidden]` rule. Featured posts get no special treatment in the blog list: they appear like any other post, as well as in the home page's "Start here" card.

`" cat--#{primary_topic}" if primary_topic` uses string interpolation inside a conditional — the entire interpolated string (including the leading space) is only produced if `primary_topic` is truthy. When it is `nil`, the expression returns `nil`, and `<%= nil %>` emits an empty string.

---

## Static Asset Handling

```ruby
STATIC_DIRS.each do |src|
  next unless Dir.exist?(src)
  dest = File.join(OUT_DIR, File.basename(src))
  FileUtils.rm_rf(dest)
  FileUtils.cp_r(src, dest)
end
```

`next unless Dir.exist?(src)` is a **guard clause in a loop** — `next` skips to the next iteration immediately. This tolerates missing directories without an error. `FileUtils.rm_rf(dest)` removes the destination directory if it already exists (from a previous build), and `FileUtils.cp_r(src, dest)` copies the entire source directory tree recursively. The `r` in both method names stands for "recursive".

`File.basename(src)` extracts just the final component of the path (e.g. `css` from `/path/to/williampickup-ssg/css`), which is the subdirectory name that should appear in the output.

`css/` goes through the same copy, so `css/src/` is copied into the output too. `bundle_css` runs straight afterwards: it deletes that copied `src/` folder and writes the real stylesheets, one file per entry in `CSS_BUNDLES` (see [Fragments and bundles](#fragments-and-bundles)). `css/blogroll.css` isn't touched, so it stays in the output exactly as copied.

---

## Feed Templates

The RSS feed illustrates a technique used throughout the project — duck typing on `respond_to?`:

```erb
<%- if entry.respond_to?(:description) && entry.description -%>
  <description><![CDATA[<%= entry.description %>]]></description>
<%- end -%>
<%- if entry.respond_to?(:categories) -%>
<%- entry.categories.each do |cat| -%>
  <category><%= h(cat) %></category>
<%- end -%>
<%- end -%>
```

`respond_to?(:description)` asks whether the object has a method named `description` — it does not care what class the object is. This is **duck typing**: the template works correctly with any object that has the right methods, without needing to check its class. Here, both `Post` objects (which have `description`, `categories`, and `topics`) and `Note` objects (which do not have those methods) could in principle be passed as `entry`, and the template handles both without a type check.

`CDATA` sections in the feed (`<![CDATA[...]]>`) allow the HTML content to be embedded in XML without escaping every `<` and `&`. The content is delimited by the CDATA markers rather than entity-encoded, which means feed readers receive the raw HTML.

---

## The write Helper

```ruby
def write(path, content)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, content, encoding: 'utf-8')
  puts "  #{path.sub(OUT_DIR + '/', '')}"
end
```

`FileUtils.mkdir_p` creates the full directory tree to the destination file if it does not already exist. The `p` stands for "parents" — it creates intermediate directories. Without it, writing to `_out/posts/some-slug.html` would fail with a `No such file or directory` error when the `posts/` directory had not yet been created.

`path.sub(OUT_DIR + '/', '')` strips the output directory prefix from the path before printing it, so the console shows `posts/some-slug.html` rather than the full absolute path. This makes the build log readable without being noisy.

---

## Environment Variable Override

```ruby
OUT_DIR = ENV['SSG_OUT_DIR'] || File.join(__dir__, '_out')
```

`ENV` is Ruby's representation of the process environment — it behaves like a hash where the keys are environment variable names. `ENV['SSG_OUT_DIR']` returns the value of that variable, or `nil` if it is not set. The `||` then falls back to the default `_out` path. This is the standard Ruby pattern for environment-configurable defaults. Here it lets the Nova tasks write to a local web server folder while CI, which doesn't set the variable, writes to `_out/`.

Because `build()` starts with `FileUtils.rm_rf(OUT_DIR)`, whatever folder `SSG_OUT_DIR` names is deleted in full on every build. It must be a folder used only for build output.

---

## Dependency Summary

The Gemfile declares a single gem:

```ruby
gem "kramdown", "~> 2.5"   # Markdown-to-HTML conversion
```

`Gemfile.lock` pins kramdown 2.5.2 plus its one dependency, `rexml`. Everything else `build.rb` uses (`erb`, `date`, `fileutils`, `yaml`, `cgi`, `json`) is part of Ruby's standard library, as are `net/http` and `uri` in the helper scripts. The only external code running on every build is Kramdown.

Some tools run outside Bundler and aren't in the Gemfile:

- **`extract.rb`**, the retired Tinderbox importer, needs `nokogiri`.
- **`start-ruby-language-servers.sh`** runs `bundle exec ruby-lsp`, `rubocop --lsp` and `erb_lint --lsp`, so those gems would have to be added to the Gemfile before it can work.
- **`update_book_covers.rb`** calls ImageMagick's `magick` command.
- **Pagefind** is run through `npx`, which needs Node.
- **`watch.sh`** needs `fswatch`.

Ruby versions: `.ruby-version` pins 4.0.6 for local development, and CI uses Ruby 3.3.

---

## Data Flow Summary

```
_posts/*.md      ─┐
_drafts/*.md     ─┤
_notes/*.md      ─┤
_journeys/*.md   ─┤── parse_frontmatter()  ──►  Model objects (Post, Note, ...)
_photos/*.md     ─┤
_books/*.md      ─┤
_pages/*.md      ─┘

_data/nav.yml      ─┐
_data/now.yml      ─┤
_data/blogroll.yml ─┤── YAML.safe_load()   ──►  Plain Ruby hashes
_data/series.yml   ─┘

Model objects + hashes
        │
        ▼
  Renderer.new(all_posts, nav_data, pages)
        │
        ├── render('post',  post: p, prev_post: ..., root: '../')
        ├── render('home',  posts: ..., featured_posts: ..., root: '')
        ├── render('blog',  posts: ..., root: '')
        ├── ...
        │       │
        │       ├── partial('head',    page_title: ..., ...)
        │       ├── partial('header',  root: ..., current: ...)
        │       ├── partial('post_card', post: ..., root: ...)
        │       └── partial('footer',  root: ..., current: ...)
        │
        ▼
  write(OUT_DIR/posts/slug.html, html_string)
  write(OUT_DIR/index.html, html_string)
  ...
  FileUtils.cp_r(css/, OUT_DIR/css/)
```

---

## send_webmentions.rb

`send_webmentions.rb` is a post-build script that discovers all outbound links in published post HTML, compares them against a persistent record of what has already been sent, and dispatches webmention notifications for anything new via the Telegraph API. It is a standalone script but deliberately shares all of `build.rb`'s models and loaders.

### require_relative and the library boundary

```ruby
require_relative 'build'
```

This loads `build.rb` as a library. Because `build.rb` ends with `build if __FILE__ == $0`, the full build pipeline does not run — only the constant definitions, model classes, and loader functions are brought into scope. `send_webmentions.rb` then calls `load_posts` directly to get the same post objects the builder uses, without duplicating any parsing or model logic.

### State file design

The script tracks sent webmentions in `_data/webmentions_sent.json`, a JSON file committed to the repository:

```ruby
STATE_FILE = File.join(__dir__, '_data', 'webmentions_sent.json')

def load_state
  return {} unless File.exist?(STATE_FILE)
  JSON.parse(File.read(STATE_FILE))
rescue JSON::ParserError
  {}
end

def save_state(state)
  FileUtils.mkdir_p(File.dirname(STATE_FILE))
  File.write(STATE_FILE, JSON.pretty_generate(state.sort.to_h))
end
```

The state is a hash keyed by post slug, where each value is an array of target URLs already settled. `JSON.pretty_generate` with `state.sort.to_h` produces deterministic output — the keys are always alphabetically sorted, which keeps Git diffs readable and means the file does not change spuriously between runs.

`rescue JSON::ParserError` handles a corrupted state file by starting fresh rather than crashing. `return {} unless File.exist?` is a guard clause that handles the first-run case where no state file has been created yet.

The state file is committed to the repository because CI and local builds need to agree on what has already gone out. If it were local-only, a CI run would re-send every webmention that a previous local run had sent, causing duplicates.

### Incremental save

```ruby
new_targets.each do |target|
  code, body = send_webmention(post.url, target)

  if [200, 201].include?(code)
    state[post.slug] << target
    sent_count += 1
  elsif SETTLED_ERRORS.include?(body['error'])
    state[post.slug] << target   # won't retry
    err_count += 1
  else
    err_count += 1               # will retry — not added to state
  end

  save_state(state)  # after every single target
end
```

`save_state` is called after every individual target, not once at the end of the loop. This is a deliberate design choice: if the script is interrupted mid-run (network timeout, Ctrl-C, CI job cancelled), the state file contains everything that had been settled up to that point, and the next run continues from where it stopped rather than starting over and re-sending. The comment in the script header documents why — this behaviour was learned from experience with the previous version.

The three-way branch on response code is worth examining:
- HTTP 200 or 201 means the webmention was accepted → add to state (won't retry)
- A `SETTLED_ERRORS` error code means the target definitively doesn't support webmentions, the link wasn't found, or the source wasn't valid HTML → add to state (won't retry, but not a success)
- Any other error means a transient failure → do not add to state (will retry on next run)

```ruby
SETTLED_ERRORS = %w[not_supported invalid_parameter no_link_found source_not_html].freeze
```

`SETTLED_ERRORS` is frozen (`.freeze` prevents any code from accidentally modifying the array at runtime) and uses `%w[]` for conciseness.

### Link extraction

```ruby
def extract_targets(html)
  html.scan(/href="(https?:\/\/[^"]+)"/).flatten.uniq.select do |url|
    host = URI(url).host
    host && !EXCLUDED_HOSTS.include?(host)
  rescue URI::InvalidURIError
    false
  end
end
```

`String#scan` with a capture group returns an array of arrays — each inner array contains the captures from one match. `.flatten` collapses this to a flat array of URL strings. `.uniq` removes duplicates (so linking to the same external URL twice in a post doesn't send two webmentions).

The `.select` block uses `URI(url).host` to extract the hostname for filtering. `rescue URI::InvalidURIError` inside the block handles any malformed URLs — a block-level rescue returns `false` for that element, which `select` treats as rejection. Own-site URLs and CDN hosts are excluded via `EXCLUDED_HOSTS`.

```ruby
EXCLUDED_HOSTS = [
  URI(SITE_URL).host,
  'media.publit.io',
].freeze
```

`URI(SITE_URL).host` extracts the hostname from the `SITE_URL` constant at load time, so the exclusion list doesn't need to be maintained separately from the main site configuration.

### Seed mode

```ruby
SEED_MODE = ARGV.include?('--seed')

if SEED_MODE
  load_posts.each do |post|
    targets = extract_targets(post.content_html)
    next if targets.empty?
    state[post.slug] = (state[post.slug] || []) | targets
    save_state(state)
  end
  puts "Seeded #{state.values.flatten.length} existing post/target pairs as already-settled."
  exit 0
end
```

Seed mode marks the entire back-catalogue as already sent without making any network calls. `(state[post.slug] || []) | targets` merges any existing entries with the newly found targets using the **array union operator** `|`, which produces a deduplicated result. `exit 0` terminates the process with a success code after seeding.

The `--seed` flag solves a practical problem: the very first run on a site with existing posts would otherwise fire webmentions for years of old content, which is both noisy for recipients and contrary to the protocol's intent. Run once with `--seed`, commit the state file, and from that point only new posts trigger real sends.

---

## The Nova Task System

Nova is a macOS code editor (by Panic) with a built-in task runner. The project's Nova tasks expose the key build operations as named commands reachable from a menu or keyboard shortcut, without requiring a terminal. All tasks are thin wrappers around shell scripts stored in `.nova/Scripts/`.

### config.sh — shared configuration

Every script begins by sourcing `config.sh`:

```bash
source "$( dirname "${BASH_SOURCE[0]}" )/config.sh"
```

`${BASH_SOURCE[0]}` is the path to the currently-executing script file. `dirname` extracts its directory. This pattern resolves the config file relative to the script's own location, so the scripts work correctly regardless of the working directory when they are called.

`config.sh` sets up two things for all scripts. (It once also held SSH details for the old rsync deploy target and loaded a webmention token from a gitignored `.webmention-token` file; both went once deploys and webmention sending moved to GitHub Actions — see "GitHub Actions Deployment Pipeline" below.)

```bash
PROJECT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )/../.." && pwd )"

OUT_DIR="${SSG_OUT_DIR:-/Users/will/Sites/williampickup.org/_site}"
export SSG_OUT_DIR="$OUT_DIR"
```

`PROJECT_DIR` is resolved by navigating two levels up from the Scripts directory (`../..` from `.nova/Scripts/` lands at the project root) and calling `pwd` to get the absolute path. This is the standard Bash pattern for finding a project root relative to a known file location.

`${SSG_OUT_DIR:-/Users/will/Sites/williampickup.org/_site}` is Bash **parameter expansion with a default**: use `$SSG_OUT_DIR` if it is set and non-empty; otherwise use the fallback path. The comment in the file explains the Nova-specific context: because Nova launches tasks through a GUI process rather than an interactive shell, shell profile exports (`export SSG_OUT_DIR=...` in `.zshrc`) are not reliably inherited. Defining the value in `config.sh` and re-exporting it ensures all child processes in the task see it.

### build.sh and build-drafts.sh

`build.sh` calls `ruby build.rb "$@"`, passing through any arguments from Nova's task configuration. `build-drafts.sh` calls `ruby build.rb --drafts`, explicitly. The `set -e` at the top of each script causes the script to exit immediately if any command fails — Nova displays a failure indicator in its UI when a task script exits non-zero.

### watch.sh

`watch.sh` uses `fswatch`, a macOS file system event monitor:

```bash
fswatch -o \
  "$PROJECT_DIR/_posts" \
  "$PROJECT_DIR/_drafts" \
  "$PROJECT_DIR/_notes" \
  "$PROJECT_DIR/_journeys" \
  "$PROJECT_DIR/_pages" \
  "$PROJECT_DIR/_photos" \
  "$PROJECT_DIR/_books" \
  "$PROJECT_DIR/_data" \
  "$PROJECT_DIR/_templates" \
  "$PROJECT_DIR/_partials" \
  "$PROJECT_DIR/build.rb" \
  "$PROJECT_DIR/css" \
  "$PROJECT_DIR/javascript" \
  "$PROJECT_DIR/fonts" \
  "$PROJECT_DIR/assets" \
  | while read -r count; do
      ruby build.rb --drafts && echo "  ✓ Done" || echo "  ✗ Build failed"
    done
```

The list covers every directory `build.rb` reads from (its `*_DIR` constants and `STATIC_DIRS`), so it has to be kept in step by hand when a new one is added. `_drafts/` is gitignored and may not exist on a fresh clone, so the script runs `mkdir -p` on it first, because `fswatch` fails on a missing path. The script also checks for `fswatch` with `command -v` and prints install instructions if it's missing.

`fswatch -o` outputs a count of changed events (as a number) to stdout each time one or more files change in any of the watched directories. The pipe to `while read -r count` reads each output line — each line represents a batch of changes — and triggers a rebuild. The `&&` / `||` conditional chains report success or failure without aborting the watch loop (if `set -e` were in effect inside the while loop, a build failure would kill the watcher).

### new-post.sh and new-note.sh

Both scripts use `osascript` to present a macOS dialog for user input:

```bash
TITLE=$(osascript -e '
  tell application "Nova"
    activate
  end tell
  set result to text returned of (display dialog "New post title:" ...)
' 2>/dev/null) || exit 0
```

`osascript -e '...'` runs an AppleScript expression and captures its output. The `|| exit 0` after the command substitution exits cleanly if the user presses Cancel — AppleScript raises an error on Cancel, which causes the subshell to exit non-zero, triggering the `||` branch. `exit 0` is used (not `exit 1`) so that Nova does not show the task as failed when the user simply cancelled.

The slug is derived from the title using a pipeline of `tr` and `sed` commands:

```bash
SLUG=$(echo "$TITLE" \
  | tr '[:upper:]' '[:lower:]' \
  | sed 's/[^a-z0-9 ]//g' \
  | sed 's/  */ /g' \
  | sed 's/ /-/g' \
  | sed 's/^-//;s/-$//')
```

`tr '[:upper:]' '[:lower:]'` lowercases the entire string. The first `sed` strips any character that is not a letter, digit, or space. The second collapses multiple consecutive spaces to one. The third replaces spaces with hyphens. The fourth removes any leading or trailing hyphens that might result from a title starting or ending with punctuation.

The front matter is written with a heredoc:

```bash
cat > "$FILE" << FRONTMATTER
---
title: $TITLE
slug: $SLUG
date: $TODAY
description:
topics:
categories:
...
---

FRONTMATTER
```

The two scripts name files differently. `new-post.sh` writes `_drafts/${TODAY}-${SLUG}.md` with `slug: $SLUG`, so the date is in the filename but not the URL. `new-note.sh` writes `_notes/${TODAY}-${SLUG}.md` with `slug: ${TODAY}-${SLUG}`, so the date is in the note's URL too. The title is optional for notes: an empty one gives the slug `untitled` and no `title:` line. The note is written in two heredocs so the `title:` line can be added conditionally between them, and it ends with `draft: true`.

`<< FRONTMATTER` is a **here-document** — it feeds all text until the matching `FRONTMATTER` delimiter to `cat` as stdin. Variables inside the heredoc are expanded because the delimiter is unquoted (quoting the delimiter, e.g. `<< 'FRONTMATTER'`, would suppress expansion). The `cat > "$FILE"` redirects the output to the new file.

### promote-note.sh

This script moves a note from `_notes/` to `_posts/`, scaffolding in the post-specific front matter fields that notes don't carry. The file list is presented as a macOS `choose from list` dialog:

```bash
shopt -s nullglob
NOTE_FILES=("$NOTES_DIR"/*.md)
shopt -u nullglob
```

`shopt -s nullglob` sets the shell option that makes glob patterns expand to nothing (rather than being returned literally) when no files match. Without it, if `_notes/` were empty, `NOTE_FILES` would contain the literal string `"$NOTES_DIR/*.md"` as its one element. The option is unset immediately after with `shopt -u nullglob` to avoid affecting subsequent glob operations.

The missing post fields are added without re-parsing the YAML, using `awk`:

```bash
ADD=""
grep -q '^description:' "$DEST" || ADD="${ADD}description: \n"
grep -q '^topics:'      "$DEST" || ADD="${ADD}topics: \n"
...

if [ -n "$ADD" ]; then
  awk -v add="$ADD" '
    NR==1 && /^---$/ { print; printf "%s", add; next }
    { print }
  ' "$DEST" > "$DEST.tmp" && mv "$DEST.tmp" "$DEST"
fi
```

Each `grep -q` silently checks for the presence of a field. The `||` operator means: if grep finds nothing (exit 1), append the field name to `ADD`. The `awk` script then inserts all missing fields immediately after the opening `---` delimiter — `NR==1` matches only the first line, ensuring the fields appear at the top of the front matter block rather than somewhere in the body. Writing to a `.tmp` file and then `mv`-ing it is the standard safe-write pattern — it prevents a half-written file if the process is interrupted.

The script also prefers `git mv` over plain `mv` when the file is tracked:

```bash
if git ls-files --error-unmatch "_notes/$CHOSEN" >/dev/null 2>&1; then
  git mv "_notes/$CHOSEN" "_posts/$CHOSEN"
else
  mv "$SRC" "$DEST"
fi
```

`git ls-files --error-unmatch` exits non-zero if the file is not tracked. Using `git mv` rather than `mv` preserves the file's Git history through the rename, so `git log --follow` on the post file shows its entire history including when it was a note.

### publish-draft.sh, pagefind.sh, taxonomy-cheatsheet.sh

`publish-draft.sh` works like `promote-note.sh`: it lists `_drafts/*.md` in a `choose from list` dialog, refuses to overwrite a file already in `_posts/`, and moves the chosen file with `git mv` if Git tracks it, otherwise with `mv`. Posts need no front matter changes when published, so it doesn't add any fields. `_drafts/` is gitignored, so in practice the plain `mv` branch is the one that runs.

`pagefind.sh` (the **Build and Index** task) runs a production `ruby build.rb` and then `npx --yes pagefind --site "$OUT_DIR"` from the project root. Indexing options aren't passed on the command line; Pagefind reads them from `pagefind.yml` in its working directory, so the Nova task, `deploy.sh` and CI all build the same index.

`taxonomy-cheatsheet.sh` runs `ruby taxonomy.rb` and opens the resulting `taxonomy.md` in Nova. `authoring-guide.sh` just opens `DOCUMENTATION.md`.

### deploy.sh

`deploy.sh` lives at the project root, not in `.nova/Scripts/`, and no Nova task runs it. The site used to deploy by rsyncing a local build to the Vultr box, so this script once ran the whole pipeline: build, index, rsync, send webmentions, and then check the live Content-Security-Policy header for `wasm-unsafe-eval`, which Pagefind's WebAssembly search needs. An intermediate version triggered the GitHub Actions workflow with `gh workflow run` and watched the run.

Now that every push to `main` deploys, the script only builds locally so you can preview first:

```bash
set -euo pipefail

cd "$(dirname "$0")"

OUT_DIR="${SSG_OUT_DIR:-_out}"

ruby build.rb "$@"
npx --yes pagefind --site "$OUT_DIR"
```

`cd "$(dirname "$0")"` moves to the script's own directory (the project root) first, so Pagefind finds `pagefind.yml` wherever the script is run from. `"$@"` passes the script's arguments through, so `./deploy.sh --drafts` builds with drafts. `set -euo pipefail` stops on the first failing command (`-e`), treats unset variables as errors (`-u`), and makes a pipeline fail if any stage fails (`pipefail`). `${SSG_OUT_DIR:-_out}` uses the same default as `build.rb`, so Pagefind indexes the folder the build just wrote.

The CSP check no longer applies. GitHub Pages doesn't allow custom response headers the way the old Vultr `relayd` config did, so there's no server-side CSP for a build to break. Pagefind's search works on GitHub Pages without it.

---

## GitHub Actions Deployment Pipeline

The `deploy.yml` workflow builds, indexes and publishes the site on GitHub's infrastructure. It runs on **every push to `main`**, so committing and pushing is the deploy step. `workflow_dispatch` is kept so a rebuild can be triggered without a new commit (`gh workflow run deploy.yml`, or the button in the Actions UI). The workflow used to be manual-only, from when a deploy meant a deliberate rsync to the Vultr box. Once the site moved to GitHub Pages there was no reason to keep the manual step. Drafts sit in the gitignored `_drafts/` folder, so pushing can't publish one.

```yaml
on:
  push:
    branches: [main]
  workflow_dispatch: {}

concurrency:
  group: pages
  cancel-in-progress: false

permissions:
  contents: write
  pages: write
  id-token: write
```

`concurrency: group: pages` runs one deploy at a time. With `cancel-in-progress: false`, a push that arrives mid-deploy waits for the current run to finish instead of cancelling it, so the webmention-state commit at the end of a run isn't cut off.

`contents: write` is required because the workflow commits the updated webmention state back to the repository at the end — without it, the default read-only permissions would cause the final git push to fail. `pages: write` and `id-token: write` are what let the workflow publish to GitHub Pages directly, using GitHub's own OIDC token rather than a stored credential (see the custom-domain/publish steps below) — these two didn't exist in this workflow at all before the move off Vultr's rsync deploy.

### Step by step

**Checkout and Ruby setup:**

```yaml
- uses: actions/checkout@v4
- uses: ruby/setup-ruby@v1
  with:
    ruby-version: '3.3'
    bundler-cache: true
```

`bundler-cache: true` caches the installed gems between workflow runs using GitHub's action cache. On subsequent runs, the gems are restored from cache rather than downloaded and compiled, making the step near-instant.

**Build:**

```yaml
- name: Build site
  run: bundle exec ruby build.rb
```

`bundle exec` runs the command within the Bundler context — it ensures the exact gem versions specified in `Gemfile.lock` are used, not whatever happens to be installed globally on the runner. This is the primary guarantee of build reproducibility between local and CI environments.

**Pagefind index:**

```yaml
- uses: actions/setup-node@v4
  with:
    node-version: '20'
- run: npx --yes pagefind --site _out
```

Node is required solely to run Pagefind via `npx`. The `--yes` flag suppresses the prompt npx shows when downloading a package for the first time. Steps run from the repository root, so Pagefind reads `pagefind.yml` automatically. The index is generated inside `_out/pagefind/`, which becomes part of the Pages artifact uploaded a few steps later.

**Custom domain, then publish steps:**

```yaml
- name: Add custom domain file
  run: echo "williampickup.org" > _out/CNAME

- name: Configure Pages
  uses: actions/configure-pages@v5

- name: Upload Pages artifact
  uses: actions/upload-pages-artifact@v3
  with:
    path: _out

- name: Deploy to GitHub Pages
  id: deployment
  uses: actions/deploy-pages@v4
```

This replaced an SSH-key-setup step and an `rsync -avz --delete` transfer to the Vultr box entirely — there's no server to SSH into anymore, and correspondingly nothing here that needs a stored private key, a known-hosts entry, or a `--delete`/`--exclude` flag to keep a remote directory in sync (`actions/upload-pages-artifact` already only ever contains exactly what `_out/` has, so there's nothing stale to delete).

Writing the `CNAME` file directly in the workflow (rather than relying on the GitHub UI's "custom domain" field, or a `CNAME` file already sitting in the repo) means the custom domain survives even if that dashboard setting is ever cleared — every deploy re-asserts it. `actions/configure-pages@v5` and `actions/upload-pages-artifact@v3` prepare and package `_out/` as a Pages-compatible artifact; `actions/deploy-pages@v4` is what actually publishes it, authenticating via the `id-token: write` permission set earlier — GitHub issues a short-lived OIDC token scoped to this specific workflow run, rather than the workflow needing a long-lived secret like the old `DEPLOY_SSH_KEY` did. `id: deployment` names this step so its output (`steps.deployment.outputs.page_url`, the live URL) can be referenced elsewhere in the workflow, e.g. in the `environment: url:` field shown in the Actions UI.

**Webmention sending:**

```yaml
- name: Send webmentions for new outbound links
  env:
    WEBMENTION_TOKEN: ${{ secrets.WEBMENTION_TOKEN }}
  run: bundle exec ruby send_webmentions.rb
```

The token is injected via environment variable from a GitHub Actions secret rather than being stored in any file. `bundle exec` is used for the same reproducibility reason as the build step.

**Committing updated state:**

```yaml
- run: |
    if ! git diff --quiet -- _data/webmentions_sent.json; then
      git config user.name "github-actions[bot]"
      git config user.email "github-actions[bot]@users.noreply.github.com"
      git add _data/webmentions_sent.json
      git commit -m "Update webmention state [skip ci]"
      git push
    fi
```

`git diff --quiet` exits 0 if there are no changes and 1 if there are. The `if !` inverts this, so the block only runs when the state file was actually modified (i.e., webmentions were sent). Committing an unchanged file would create a spurious empty commit.

`[skip ci]` in the commit message is a convention recognised by GitHub Actions: it prevents the push from triggering a new workflow run. This matters now that the workflow runs on every push to `main`. Without it, the state commit would trigger another deploy, which could make another state commit, and so on. (A push made with the workflow's own `GITHUB_TOKEN` doesn't start a new run anyway, so the two safeguards overlap.)

One consequence: that bot commit lands on `main` after your push, so pull before your next local commit or your push will be rejected as behind.

`git config user.name "github-actions[bot]"` sets the commit author for this one run. GitHub Actions runners have no global Git identity configured, so the identity must be set before any commit. The `github-actions[bot]` email is the conventional identity for bot commits on GitHub and causes the commit to be attributed to the Actions bot user in the repository history.

---

## CSS Architecture

The site's CSS is written as small fragments and assembled into several stylesheets at build time. The layering inside it is unchanged — font declarations, design tokens, reset and base styles, layout primitives, component styles, theme overrides — but each layer is now a numbered file in `css/src/`, and the page-type split is expressed in two tables in `build.rb`. Nothing beyond that is enforced by tooling: the numbering and the tables are the convention.

### Fragments and bundles

`css/src/` holds about fifty fragments named `NN-name.css` (`00-tokens`, `04-post-card`, `29-webmentions`, …). They are not served. Two constants in `build.rb` decide how they are assembled:

```ruby
CSS_BUNDLES = {
  'site.css'    => %w[00-tokens 01-reset-base 01a-utilities 01b-compositions
                      02-header-nav 03-page-scaffold 08-motion 15-page-hero ...],
  'cards.css'   => %w[04-post-card],
  'article.css' => %w[10-post-header 11-post-body 12-post-media
                      14-post-footer-nav 44-editorial-markup],
  'home.css'    => %w[21-gallery-items 34-home-masthead 36-home-posts-sidebar ...],
  'gallery.css' => %w[21-gallery-items 21a-gallery-cards 21b-gallery-image-page],
  # ... one entry per output stylesheet
}.freeze

PAGE_BUNDLES = {
  'home'    => %w[cards.css home.css],
  'blog'    => %w[cards.css blog.css],
  'post'    => %w[prose.css article.css webmentions.css],
  'journey' => %w[prose.css article.css],
  'gallery' => %w[gallery.css],
  # ... one entry per template
}.freeze
```

`CSS_BUNDLES` maps an output file to the fragments that make it up, in order. A fragment can appear in more than one bundle (`21-gallery-items` is in both `home.css` and `gallery.css`), which duplicates its bytes in the output but keeps one source of truth. `PAGE_BUNDLES` maps a template to the bundles it loads after `site.css`.

`bundle_css` does the assembly after the static copy:

```ruby
CSS_BUNDLES.each do |bundle, fragments|
  text = fragments.map do |name|
    path = File.join(src_dir, "#{name}.css")
    abort "CSS bundle #{bundle}: missing fragment css/src/#{name}.css" unless File.exist?(path)
    used << name
    File.read(path, encoding: 'utf-8')
  end.join
  File.write(File.join(out_css, bundle), text)
end

unassigned = fragments - used
warn "  CSS fragments in no bundle: ..." unless unassigned.empty?
```

`fragments.map { ... }.join` turns each name into that file's text and concatenates the lot; `used << name` records what was consumed as a side effect. A bundle that names a missing fragment stops the build with `abort`. The last two lines use array subtraction (`Array#-`) to find fragments that no bundle claims, which is almost always a forgotten entry, so it warns instead of staying silent.

Three kinds of bundle exist:

- **The core**, `site.css`, loads on every page: tokens, reset, header, footer, page hero, breadcrumb, themes, motion and the shared utilities.
- **Page-type bundles** (`cards.css`, `home.css`, `gallery.css`, `reading.css`, …) are chosen by `PAGE_BUNDLES`, which `Renderer#page_stylesheets` consults whenever the head partial is rendered.
- **Content bundles** (`code.css`, `sidenotes.css`, `layout-editorial.css`, `layout-feature.css`, `layout-photo-essay.css`, `layout-dispatch.css`) are chosen by `Renderer#content_css` from what a particular post or journey contains.

The point of all this is that a page loads only the CSS it can use. A list page needs the core plus cards; a post that has no code, no sidenotes and no special layout skips three or four further stylesheets; none of the published posts currently uses a magazine layout (only drafts and one journey do), so the editorial, feature and dispatch CSS isn't sent to any published page. GitHub Pages already compresses text, so the saving on the wire is modest. The larger gains are less CSS for the browser to parse and match on every page, and a stylesheet per concern that is easy to find.

**Cascade across bundles.** Within a bundle, fragment order is the old source order. Across bundles it is link order: `site.css`, then the page bundles in `PAGE_BUNDLES` order, then the content bundles. Two rules of equal specificity that now sit in different bundles therefore resolve by that link order, not by the fragment numbers. When the stylesheet was first split, every fragment moved into the core was checked for classes it shares with earlier fragments, and there were none. If you move a fragment between bundles, run `tools/css_usage.py` and check for selectors the two bundles share.

**Third-party stylesheets.** The Prism theme (on posts with code) and Pagefind's UI (on the search page) are linked after the site's own CSS, so rules that override them depend on selector specificity and, for Pagefind, `!important`. For that reason the site CSS doesn't use `@layer`: an unlayered third-party sheet would beat every layered site rule.

**`tools/css_usage.py`** is a read-only report. It reads every fragment into rules, collects the classes each template and partial uses (following `renderer.partial(...)` calls), the classes JS and `build.rb` refer to, and the classes used in markdown content (raw `class="…"`, kramdown `{: .class}` lists, and `layout`/`has_sidenotes` front matter). It then reports, for each rule, which templates it is live on. A rule is live on a page only if every class in at least one of its selectors can appear there. The report also lists classes found nowhere, which are candidates for deletion. It over-counts rather than under-counts, so a bundle may carry a little more than it needs but should never lose a style a page uses.

### Compositions, utilities and prose

Three small pieces are shared across bundles. They live in the core (`01a-utilities.css`, `01b-compositions.css`) or, for prose, in the prose bundle.

**`.grid`** is the one grid composition:

```css
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(var(--grid-min, 280px), 100%), 1fr));
  gap: var(--grid-gap, var(--space-md));
}
```

`repeat(auto-fill, minmax(…, 1fr))` makes as many columns as fit, each at least `--grid-min` wide, so the grid goes from several columns to one as space shrinks with no media query. `min(var(--grid-min, 280px), 100%)` stops a column's minimum from exceeding a very narrow container. The two custom properties have fallbacks, so `<ol class="grid">` works on its own, and a block overrides them in its own rule (`.book-grid { --grid-min: 160px }`, `.blog-list { --grid-gap: clamp(…) }`) instead of repeating the grid declaration. The blog, topic, category, series and journey lists, the gallery cards, the book grids and the home page's recent writing all use it.

**`.text-label`** is a small uppercase, letter-spaced label. Three sizes come from tokens in `00-tokens.css`:

```css
--label-sm: 0.65rem;  --label-sm-tracking: 0.12em;
--label-md: 0.72rem;  --label-md-tracking: 0.1em;
--label-lg: 0.78rem;  --label-lg-tracking: 0.12em;
```

`.text-label` uses the medium step; `.text-label--sm` and `.text-label--lg` override it. Colour and weight stay with the element. Templates, partials and the webmentions markup in `main.js` put the class on label elements, and the component rules for those elements no longer set size, tracking or case. Rules that can't take a class still refer to the tokens directly: Markdown output (`.post-body h3`, blockquote `cite`, `.epigraph footer`, the photo-essay `.part-label`) and `.breadcrumb`, which `build.rb` also mentions. Larger uppercase headings are deliberately left on their own sizes.

**`.prose`** is a class that every block of rendered markdown carries (`.post-body`, `.note-single__body`, `.notes-list__body`, in addition to their own classes). Shared rules — blockquotes, quotebacks, highlight and strikethrough, pull quotes, epigraphs, the external-link marker — target `.prose` once instead of listing each wrapper. `main.js` uses it too, selecting `.prose blockquote:not(.quoteback)` to promote attributed blockquotes. `.acr`, the small-caps span that `apply_smallcaps` adds, sits in the utilities fragment because acronyms can appear on any page that renders markdown. Next to it is `.link-inherit`, a link that keeps its surrounding colour on hover as well (`.link-inherit, .link-inherit:hover { color: inherit }`); it replaced two inline `style="color:inherit"` attributes on the eyebrow links of the /now and archive-year pages.

### Design tokens

All visual values that might need to change together — colours, spacing, typography, animation curves — are defined as CSS custom properties on `:root`:

```css
:root {
  --warm-white:   #f0ede8;
  --warm-black:   #1c1916;
  --clay:         #c07a4a;

  --bg:           var(--warm-black);
  --ink:          var(--warm-white);
  --accent:       var(--clay);

  --border:       color-mix(in srgb, var(--ink) 10%, transparent);
  --surface-raised: color-mix(in srgb, var(--ink) 6%, var(--bg));

  --font-display: 'Cormorant Garamond', 'Georgia', serif;
  --font-body:    'Jost', system-ui, sans-serif;

  --gutter:  clamp(1.25rem, 4vw, 3rem);
  --gap:     clamp(0.75rem, 2vw, 1.5rem);
  --max-w:   1360px;
  --ease-out: cubic-bezier(0.22, 1, 0.36, 1);
}
```

The palette is split into two layers. The **raw palette** (`--warm-white`, `--warm-black`, `--clay`, etc.) names the actual colour values. The **semantic tokens** (`--bg`, `--ink`, `--accent`, etc.) map roles onto palette values. All component rules reference only the semantic layer — no component uses `--warm-black` directly; it uses `--ink`. This separation is what makes theme switching possible: changing the theme means only redefining the semantic tokens, not editing every component rule.

### color-mix()

```css
--border:         color-mix(in srgb, var(--ink) 10%, transparent);
--border-mid:     color-mix(in srgb, var(--ink) 18%, transparent);
--surface-raised: color-mix(in srgb, var(--ink) 6%, var(--bg));
```

`color-mix()` is a CSS function that blends two colours in a specified colour space. `color-mix(in srgb, var(--ink) 10%, transparent)` produces a version of `--ink` at 10% opacity, expressed as a fully-resolved colour value rather than using `rgba()` or an `opacity` property. This matters for several reasons:

- It works with any underlying colour, including CSS custom properties that themselves reference other properties. `rgba(var(--ink), 0.1)` would not work because `rgba()` expects individual R, G, B numbers, not a colour value.
- It participates in cascade inheritance normally, unlike `opacity`, which affects the entire element including its children.
- Because the percentage is relative to `--ink` (whatever colour that resolves to in the current theme), the border colour automatically adjusts for both dark and light themes without being explicitly redefined. A 10% ink border is visually light in both themes.

`color-mix(in srgb, var(--ink) 6%, var(--bg))` produces a colour that is 6% ink blended into the background — a very subtle surface lift used for raised elements like labels and badges. This is more robust than a fixed colour because the raised surface always sits in the correct relationship to the background regardless of which theme is active.

### clamp() for fluid spacing

```css
--gutter: clamp(1.25rem, 4vw, 3rem);
--gap:    clamp(0.75rem, 2vw, 1.5rem);
```

`clamp(min, preferred, max)` returns the `preferred` value when it falls between `min` and `max`, otherwise clamping to the boundary. `clamp(1.25rem, 4vw, 3rem)` means: use 4% of the viewport width as the gutter, but never less than 1.25rem (tight on small screens) and never more than 3rem (generous on wide screens). This replaces a set of media query breakpoints with a single continuously-responsive value.

Similar patterns appear for post-specific spacing:

```css
--post-gutter: clamp(var(--gutter), 8vw, 6rem);
```

This creates a wider gutter specifically for post pages, relative to the base gutter token, again without breakpoints.

### Theme switching

The CSS defaults to dark: the `:root` tokens are the dark palette. In practice `main.js` always sets `data-theme` on `<html>` when a page loads, using the saved `localStorage` choice or, if there isn't one, the system `prefers-color-scheme` setting. So a first-time visitor sees whichever theme their system prefers. The media-query rule below covers the moment before the script runs, and visitors with JavaScript turned off.

The light values themselves are defined once, as `--light-*` tokens on `:root`, and both light-theme rules point at them with `var(--light-…)` so the two can't drift apart. The light theme can be switched on in two ways, and both have to be handled:

```css
/* Mechanism 1 — system preference, no explicit user override */
@media (prefers-color-scheme: light) {
  :root:not([data-theme="dark"]) {
    --warm-white:   var(--light-warm-white);
    --warm-gray:    var(--light-warm-gray);
    --bg:           var(--warm-white);
    --ink:          var(--warm-black);
    --accent:       var(--clay);
    /* ... */
  }
}

/* Mechanism 2 — user explicitly selected light */
html[data-theme="light"] {
  --warm-white:   var(--light-warm-white);
  --warm-gray:    var(--light-warm-gray);
  --bg:           var(--warm-white);
  --ink:          var(--warm-black);
  /* ... */
}

/* Mechanism 3 — user explicitly selected dark (overrides system light preference) */
html[data-theme="dark"] {
  --warm-white:   #f0ede8;
  --bg:           var(--warm-black);
  --ink:          var(--warm-white);
  /* ... */
}
```

The `:root:not([data-theme="dark"])` selector in the media query is the key detail. Without the `:not()`, a user whose system is set to light mode could not override to dark — the media query would always override their explicit `data-theme="dark"` selection. The `:not([data-theme="dark"])` clause exempts the element from the media query rule when the user has explicitly chosen dark, allowing the `html[data-theme="dark"]` rule to win instead.

The logic in full:

| System preference | `data-theme` attribute | Result |
|---|---|---|
| dark | not set | `:root` dark defaults — dark |
| light | not set | `@media (prefers-color-scheme: light) :root:not([dark])` — light |
| dark | `"light"` | `html[data-theme="light"]` — light |
| light | `"dark"` | `html[data-theme="dark"]` (`:not([dark])` excludes media query) — dark |
| either | `"dark"` | `html[data-theme="dark"]` — dark |

The toggle button in `_header.html.erb` switches the attribute between `dark` and `light` and saves the choice to `localStorage`.

The theme toggle icon is handled purely in CSS:

```css
/* Default (dark theme): show sun icon */
.theme-toggle .icon-sun  { display: block; }
.theme-toggle .icon-moon { display: none; }

/* Light theme: show sun icon */
html[data-theme="light"] .theme-toggle .icon-sun  { display: none; }
html[data-theme="light"] .theme-toggle .icon-moon { display: block; }

@media (prefers-color-scheme: light) {
  :root:not([data-theme="dark"]) .theme-toggle .icon-sun  { display: none; }
  :root:not([data-theme="dark"]) .theme-toggle .icon-moon { display: block; }
}
```

The icon that is shown is the one the user would switch *to*, not the one currently active — so the light theme shows the moon (click to go dark) and the dark theme shows the sun (click to go light).

### Category colour palette

Each of the six topics has a named colour. Five come from a dedicated category palette; `learning-making` reuses the site accent, `--clay`:

```css
--sage:         #7ab68a;  /* simple-living */
--slate-blue:   #5e9cb8;  /* books-ideas */
--violet-muted: #a48fd0;  /* systems-thinking */
--ochre:        #c4a84a;  /* places-experiences */
--dusty-rose:   #cc7a9e;  /* health-wellbeing */
--clay:         #c07a4a;  /* learning-making (also the site accent) */
```

These are applied via the `cat--{topic-id}` class the builder adds to each post card and post article (the rules are in `css/src/03-page-scaffold.css`, part of the core stylesheet):

```css
.cat--simple-living      { --cat-color: var(--sage); }
.cat--books-ideas        { --cat-color: var(--slate-blue); }
.cat--learning-making    { --cat-color: var(--clay); }
.cat--systems-thinking   { --cat-color: var(--violet-muted); }
.cat--places-experiences { --cat-color: var(--ochre); }
.cat--health-wellbeing   { --cat-color: var(--dusty-rose); }
```

Setting `--cat-color` as a local custom property on the element means any descendant can reference it — the post card's category label, the accent bar on the post header, or any other element that wants to be coloured by the post's topic. The colour palettes for dark and light themes are different sets of values (lighter, more saturated values for dark backgrounds; darker, less saturated for light), and both are defined in the respective theme blocks.

### Self-hosted fonts

All typefaces are served from `/fonts/` rather than a CDN:

```css
@font-face {
  font-family: 'Cormorant Garamond';
  font-style:  normal;
  font-weight: 400;
  font-display: swap;
  src: url('../fonts/cormorant-garamond-v21-latin-regular.woff2') format('woff2');
}
```

`font-display: swap` instructs the browser to render text immediately in the fallback font (`Georgia` for the display face, `system-ui` for the body face) and swap to the web font when it finishes loading. This prevents invisible text during font load (FOIT — Flash of Invisible Text) at the cost of a brief layout shift (FOUT — Flash of Unstyled Text), which is the accepted trade-off for readability.

Only `woff2` format is declared. `woff2` has near-universal browser support in any context where CSS custom properties and `color-mix()` also work, so the older `woff` fallback format is unnecessary.

