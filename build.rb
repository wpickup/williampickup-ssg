#!/usr/bin/env ruby
# build.rb — static site builder for williampickup.org

require 'erb'
require 'date'
require 'fileutils'
require 'yaml'
require 'kramdown'
require 'cgi'
require 'json'
require_relative 'tools/responsive-images/generate'

# ── Configuration ─────────────────────────────────────────────────────────────

SITE_URL       = 'https://williampickup.org'
SITE_TITLE     = 'William Pickup'
SITE_DESC      = 'A personal notebook of making, reading, travelling, photography, and simpler ways of living.'
AUTHOR_NAME    = 'William Pickup'
AUTHOR_EMAIL   = 'will@williampickup.org'
COPYRIGHT_YEAR = Date.today.year

# Fallback image for pages that don't set their own og:image (posts and books
# usually do). Used so every page gets a social-preview image instead of a
# blank card when shared. Swap for a dedicated banner/logo asset if you'd
# rather not use the bio portrait here.
DEFAULT_OG_IMAGE = "#{SITE_URL}/assets/WP-at-Stromlo.webp"

# Theme colours for <meta name="theme-color">, matching css/site.css's
# --bg token for each mode (html[data-theme="light"] / ["dark"]).
THEME_COLOR_LIGHT = '#f5f3ee'
THEME_COLOR_DARK  = '#1c1916'

# ListenBrainz username for the home page "listening to" widget. Leave blank
# until Apple Music is scrobbling there — the widget silently no-ops without it.
LISTENBRAINZ_USER = 'Wpickup'

# Public source repo — the footer links BUILD_SHA to its commit page here.
REPO_URL = 'https://github.com/wpickup/williampickup-ssg'

# UTC, not system local time — local builds (Sydney) and CI builds
# (GitHub Actions runners) would otherwise show different times for the
# same moment. The git SHA pins this to an exact, verifiable commit. (A
# local build of an unpushed commit links to a commit GitHub doesn't have
# yet — harmless, since only CI builds are ever published.)
BUILD_STAMP = Time.now.utc.strftime("%-d %b '%y, %H:%M UTC")
BUILD_SHA   = begin
  sha = `git rev-parse --short HEAD 2>/dev/null`.strip
  sha.empty? ? nil : sha
rescue StandardError
  nil
end

SRC_DIR       = __dir__
# Defaults to repo/_out — overridable so local runs can write straight to a
# real local-server docroot (e.g. ~/Sites/williampickup.org) without CI
# (which has no such path) needing to know about it.
OUT_DIR       = File.expand_path(ENV.fetch('SSG_OUT_DIR', File.join(__dir__, '_out')))
POSTS_DIR     = File.join(__dir__, '_posts')
DRAFTS_DIR    = File.join(__dir__, '_drafts')
NOTES_DIR     = File.join(__dir__, '_notes')
PHOTOS_DIR    = File.join(__dir__, '_photos')
BOOKS_DIR     = File.join(__dir__, '_books')
JOURNEYS_DIR  = File.join(__dir__, '_journeys')
PAGES_DIR     = File.join(__dir__, '_pages')
DATA_DIR      = File.join(__dir__, '_data')
TEMPLATES_DIR = File.join(__dir__, '_templates')
PARTIALS_DIR  = File.join(__dir__, '_partials')
DRAFTS        = ARGV.include?('--drafts')
STATIC_DIRS   = %w[css javascript fonts assets].map { |d| File.join(SRC_DIR, d) }

TOPIC_LABELS = {
  'books-ideas'        => 'Books and Ideas',
  'learning-making'    => 'Learning and Making',
  'places-experiences' => 'Places and Experiences',
  'simple-living'      => 'Simple Living',
  'health-wellbeing'   => 'Health and Wellbeing',
  'systems-thinking'   => 'Systems Thinking',
}.freeze

# ── Helpers ───────────────────────────────────────────────────────────────────

# A fenced code block — ``` (GFM style) or ~~~ (Kramdown's native style),
# with an optional language after the opening fence. The closing fence must
# use the same character and be at least as long as the opening one.
FENCED_CODE_RE = /^(`{3,}|~{3,})[ \t]*([\w+#.-]*)[^\n]*\n(.*?)^\1[`~]*[ \t]*$/m
INLINE_CODE_RE = /`[^`\n]+`/

def md_to_html(text)
  return '' if text.nil? || text.empty?

  # Set code aside before the ~~/== substitutions below, which would
  # otherwise rewrite code contents — and turn a ~~~ fence into <del> tags.
  # Fences are normalised to Kramdown's ~~~ syntax (it doesn't recognise
  # ``` fences), made one tilde longer than any tilde run in the code itself.
  protected_code = []
  guard = ->(code) { protected_code << code; "\u0000#{protected_code.length - 1}\u0000" }
  text = text.gsub(FENCED_CODE_RE) do
    lang, code = $2, $3
    fence = '~' * [3, (code.scan(/~+/).map(&:length).max || 0) + 1].max
    guard.call("#{fence}#{" #{lang}" unless lang.empty?}\n#{code}#{fence}")
  end
  text = text.gsub(INLINE_CODE_RE) { |code| guard.call(code) }

  text = text.gsub(/~~(.+?)~~/m, '<del>\1</del>')
  text = text.gsub(/==(.+?)==/m, '<mark>\1</mark>')
  text = text.gsub(/\u0000(\d+)\u0000/) { protected_code[$1.to_i] }

  # syntax_highlighter: nil — leave <code class="language-x"> for Prism to
  # highlight in the browser, even if Rouge happens to be installed.
  html = Kramdown::Document.new(text, input: :kramdown, smart_quotes: 'lsquo,rsquo,ldquo,rdquo',
                                      hard_wrap: false, syntax_highlighter: nil).to_html
  apply_smallcaps(html)
end

# True when rendered HTML contains a language-tagged code block, so pages
# can load Prism only where it's needed.
def has_code_blocks?(html) = html.to_s.include?('<code class="language-')

# Wraps runs of 2+ uppercase letters (acronyms, initialisms, all-caps titles
# like "ROUGH TYPE") in a span so they can be rendered as small caps instead
# of full-height capitals, which draw the eye more than the surrounding text.
# Operates only on text nodes — skips tag attributes (untouched, since we
# only match text between '>' and '<') and <pre>/<code> contents (protected
# via placeholder swap, since code should show acronyms verbatim).
def apply_smallcaps(html)
  protected_blocks = []
  guarded = html.gsub(%r{<(pre|code)[^>]*>.*?</\1>}m) do |match|
    protected_blocks << match
    "\u0000#{protected_blocks.length - 1}\u0000"
  end

  wrapped = guarded.gsub(/>([^<]+)</) do
    text = $1.gsub(/\b[A-Z]{2,}\b/) { |acronym| %(<span class="acr">#{acronym}</span>) }
    ">#{text}<"
  end

  wrapped.gsub(/\u0000(\d+)\u0000/) { protected_blocks[$1.to_i] }
end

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

module Dateable
  private

  def coerce_date(val)
    return val if val.is_a?(Date)

    Date.parse(val.to_s)
  rescue ArgumentError
    nil
  end
end

# ── Models ────────────────────────────────────────────────────────────────────

class Post  
  include Dateable
  
  attr_reader :slug, :title, :date, :description, :lede,
              :categories, :tags, :topics,
              :image_url, :image_focal_point, :use_featured_image,
              :layout, :has_sidenotes, :featured,
              :series, :draft,
              :content_md, :content_html, :path

  def initialize(path, force_draft: false)
    @path        = path
    fm, @content_md = parse_frontmatter(path)

    @slug               = fm['slug']  || File.basename(path, '.md')
    @title              = fm['title'] || @slug
    @date               = coerce_date(fm['date'])
    @description        = fm['description']
    @lede               = fm['lede']
    @categories         = Array(fm['categories']).reject(&:empty?)
    @tags               = Array(fm['tags']).reject(&:empty?)
    @topics             = Array(fm['topics']).reject(&:empty?)
    @image_url          = fm['image_url']
    @image_focal_point  = fm['image_focal_point']
    @use_featured_image = fm['use_featured_image'] == true
    @layout             = fm['layout'] || 'standard'
    @has_sidenotes      = fm['has_sidenotes'] == true
    @featured           = fm['featured'] == true
    @series             = fm['series']
    @draft              = fm['draft'] == true || force_draft
    @content_html       = md_to_html(@content_md)
  end

  def type          = 'post'
  def url_path      = "#{draft ? 'drafts' : 'posts'}/#{slug}.html"
  def url           = "#{SITE_URL}/#{url_path}"
  def primary_topic = topics.first
  def topic_label(t = primary_topic) = TOPIC_LABELS[t] || t.to_s.gsub('-', ' ').split.map(&:capitalize).join(' ')
  def date_display  = date&.strftime('%-d %B %Y') || ''
  def date_iso      = date&.iso8601 || ''
  def year          = date&.year
  def reading_time
    words = content_html.gsub(/<[^>]+>/, '').split.length
    "#{[(words / 200.0).ceil, 1].max} min read"
  end

  def css_classes
    classes = ['h-entry']
    classes << "cat--#{primary_topic}" if primary_topic
    classes << 'has-sidenotes'         if has_sidenotes
    classes << "layout--#{layout}"    if layout && layout != 'standard'
    classes.join(' ')
  end

end

class Note
  include Dateable
  
  attr_reader :slug, :title, :date, :draft, :content_html, :path

  def initialize(path)
    @path = path
    fm, body = parse_frontmatter(path)

    @slug         = fm['slug']  || File.basename(path, '.md')
    @title        = fm['title']
    @date         = coerce_date(fm['date'])
    @draft        = fm['draft'] == true
    @content_html = md_to_html(body)
  end

  def type         = 'note'
  def url_path     = "#{draft ? 'drafts' : 'notes'}/#{slug}.html"
  def url          = "#{SITE_URL}/#{url_path}"
  def date_display = date&.strftime('%-d %B %Y') || ''
  def date_iso     = date&.iso8601 || ''
  def year         = date&.year

end

class Photo
  include Dateable
  
  attr_reader :slug, :title, :date, :image_url, :image_alt, :image_size,
              :image_width, :image_height, :image_sources, :responsive_image,
              :focal_point, :location, :camera, :caption, :series,
              :featured, :tags, :content_html, :path

  def initialize(path)
    @path = path
    fm, body = parse_frontmatter(path)

    @slug         = fm['slug']  || File.basename(path, '.md')
    @title        = fm['title'] || @slug
    @date         = coerce_date(fm['date'])
    @image_url    = fm['image_url']
    @image_alt    = fm['image_alt'] || ''
    @image_size   = fm['image_size'] || 'standard'
    @image_width  = Integer(fm['image_width'], exception: false)
    @image_height = Integer(fm['image_height'], exception: false)
    @image_sources = fm['image_sources'].is_a?(Hash) ? fm['image_sources'] : {}
    @responsive_image = fm['responsive_image']
    @focal_point  = fm['focal_point']
    @location     = fm['location']
    @camera       = fm['camera']
    @caption      = fm['caption']
    @series       = fm['series']
    @featured     = fm['featured'] == true
    @tags         = Array(fm['tags'])
    @content_html = md_to_html(body)
  end

  def use_generated_images(result)
    @image_width = result.fetch('width')
    @image_height = result.fetch('height')
    @image_sources = result.fetch('sources')
  end

  def url_path = "photos/#{slug}.html"
  def url      = "#{SITE_URL}/#{url_path}"
  def date_iso = date&.iso8601 || ''

end

class Book
  include Dateable
  
  attr_reader :slug, :title, :author, :status, :date_read,
              :isbn, :cover_url, :on_now_page, :content_html, :path

  def initialize(path)
    @path = path
    fm, body = parse_frontmatter(path)

    @slug        = fm['slug']  || File.basename(path, '.md')
    @title       = fm['title'] || @slug
    @author      = fm['author']
    @status      = fm['status'] || 'read'
    @date_read   = coerce_date(fm['date_read'])
    @isbn        = fm['isbn']
    @cover_url   = fm['cover_url']
    @on_now_page = fm['on_now_page'] == true
    @content_html = md_to_html(body)
  end

  def url_path = "reading/#{slug}.html"
  def url      = "#{SITE_URL}/#{url_path}"

  # Where update_book_covers.rb should download from — cover_url (a specific
  # image the owner supplied) wins, otherwise fall back to OpenLibrary's
  # cover-by-ISBN lookup. Not used at render time; see cover_src.
  def source_cover_url
    return cover_url if cover_url
    return nil unless isbn
    "https://covers.openlibrary.org/b/isbn/#{isbn}-M.jpg"
  end

  # The actual <img src> — always a self-hosted asset, never a hotlink to a
  # third-party CDN. Covers used to be hotlinked directly from cover_url /
  # OpenLibrary, which was unreliable (OpenLibrary's cover service is prone
  # to slow/failed loads, and there's no local fallback if a third-party
  # host is ever unreachable). update_book_covers.rb downloads once into
  # assets/books/; nil here just means that script hasn't been run for this
  # book yet, and the partial already handles a missing cover gracefully.
  def cover_src
    path = local_cover_path
    return nil unless path
    "#{SITE_URL}/assets/books/#{File.basename(path)}"
  end

  private

  def local_cover_path
    Dir[File.join(SRC_DIR, 'assets', 'books', "#{slug}.*")].first
  end

end

# A standalone, undated photo essay for a place or trip — deliberately NOT a
# Post: no date-driven sort order, no topics/categories/series, never in the
# blog feed or RSS. Modelled on how paulstamatiou.com/photos/* pages work —
# a living document that can be revisited and added to across multiple trips,
# rather than a dispatch published once. Draft status works like Note's (an
# in-place `draft: true` flag, not a folder), since a journey is something
# you'd expect to keep editing rather than "publish" once and move on from.
class Journey
  include Dateable

  attr_reader :slug, :title, :description, :lede,
              :image_url, :image_focal_point, :use_featured_image,
              :layout, :updated, :draft,
              :content_md, :content_html, :path

  def initialize(path)
    @path        = path
    fm, @content_md = parse_frontmatter(path)

    @slug               = fm['slug']  || File.basename(path, '.md')
    @title              = fm['title'] || @slug
    @description        = fm['description']
    @lede               = fm['lede']
    @image_url          = fm['image_url']
    @image_focal_point  = fm['image_focal_point']
    @use_featured_image = fm['use_featured_image'] == true
    @layout             = fm['layout'] || 'photo-essay'
    @updated            = coerce_date(fm['updated'])
    @draft              = fm['draft'] == true
    @content_html       = md_to_html(@content_md)
  end

  def type            = 'journey'
  def url_path        = "#{draft ? 'drafts' : 'journeys'}/#{slug}.html"
  def url             = "#{SITE_URL}/#{url_path}"
  def updated_display = updated&.strftime('%B %Y')
  def updated_iso     = updated&.iso8601 || ''

  def css_classes
    classes = ['journey-entry']
    classes << "layout--#{layout}" if layout && layout != 'standard'
    classes.join(' ')
  end
end

class Page
  attr_reader :slug, :title, :description, :template, :draft, :content_html, :path,
              :sidebar_blurb

  def initialize(path)
    @path = path
    fm, body = parse_frontmatter(path)

    @slug          = fm['slug']     || File.basename(path, '.md')
    @title         = fm['title']    || @slug
    @description   = fm['description']
    @template      = fm['template'] || 'page'
    @draft         = fm['draft'] == true
    @sidebar_blurb = fm['sidebar_blurb']
    @content_html  = md_to_html(body)
  end

  def url = "#{SITE_URL}/#{slug}.html"
end

# ── Renderer ──────────────────────────────────────────────────────────────────

class Renderer
  def initialize(all_posts, nav_data = {}, pages = [])
    @all_posts  = all_posts
    @nav_data   = nav_data
    @page_slugs = pages.map(&:slug)
  end

  def render(template_name, locals = {})
    @template = template_name.to_s
    # Navigation destinations are top-level pages. A static page can use a
    # template whose name differs from the page's output slug.
    @page_href = if locals[:root] == ''
      slug = locals[:page]&.slug || (@template == 'home' ? 'index' : @template)
      "#{slug}.html"
    end
    path     = File.join(TEMPLATES_DIR, "#{template_name}.html.erb")
    template = ERB.new(File.read(path), trim_mode: '-')
    b        = make_binding(locals)
    add_list_roles(template.result(b))
  end

  def partial(name, locals = {})
    locals = locals.merge(extra_css: page_stylesheets(locals[:extra_css])) if name.to_s == 'head'
    path     = File.join(PARTIALS_DIR, "_#{name}.html.erb")
    template = ERB.new(File.read(path), trim_mode: '-')
    b        = make_binding(locals)
    template.result(b)
  end

  # Safari with VoiceOver stops announcing a list as a list once its bullets are
  # removed with list-style: none, and the reset removes them from every <ul>.
  # An explicit role restores the semantics, and does no harm on lists that
  # keep their bullets. Applied to whole HTML pages only (not feeds or the
  # sitemap), after the page and its partials have been rendered.
  LIST_OPEN = /<(ul|ol)(?=[\s>])(?![^>]*\srole=)/

  def add_list_roles(html)
    return html unless html.include?('<!DOCTYPE html')

    html.gsub(LIST_OPEN, '<\1 role="list"')
  end

  # Stylesheets for the page being rendered, after site.css: the template's
  # bundles (PAGE_BUNDLES), then any passed in explicitly. Called for the head
  # partial, so templates only pass content-dependent extras.
  def page_stylesheets(extra = nil)
    base = PAGE_BUNDLES.fetch(@template) do
      warn "  no PAGE_BUNDLES entry for template '#{@template}'"
      []
    end
    (base + Array(extra)).uniq
  end

  SIDENOTE_MARKUP = /class="[^"]*\b(?:sidenote|marginnote)\b/
  CONTENT_LAYOUTS = %w[editorial feature photo-essay dispatch].freeze

  # Extra stylesheets a post or journey needs because of what it contains:
  # code blocks, sidenote markup, or a magazine layout set in front matter.
  def content_css(entry)
    html = entry.content_html.to_s
    css  = []
    css << 'code.css' if has_code_blocks?(html)
    css << 'sidenotes.css' if (entry.respond_to?(:has_sidenotes) && entry.has_sidenotes) || html.match?(SIDENOTE_MARKUP)
    layout = entry.layout.to_s
    css << "layout-#{layout}.css" if CONTENT_LAYOUTS.include?(layout)
    css
  end

  def h(str) = CGI.escapeHTML(str.to_s)

  def publit_srcset(url, fp = nil)
    return nil if url.nil? || url.empty?
    widths = [400, 700, 1050, 1400]
    style  = fp ? %( style="object-position: #{fp}") : ''
    srcset = widths.map { |w| "#{publit_width(url, w)} #{w}w" }.join(",\n                    ")
    { src: publit_width(url, 1050), srcset: srcset, style: style }
  end

  def photo_sources(photo, root)
    return if photo.nil? || photo.image_sources.empty?

    candidates = photo.image_sources.sort.map { |width, path| ["#{root}#{path}", width] }
    {
      src: candidates.last.first,
      srcset: candidates.map { |url, width| "#{url} #{width}w" }.join(', '),
      style: photo.focal_point && %( style="object-position: #{h(photo.focal_point)}"),
    }
  end

  def photo_dimensions(photo)
    return '' unless photo.image_width&.positive? && photo.image_height&.positive?

    %( width="#{photo.image_width}" height="#{photo.image_height}")
  end

  def publit_width(url, w) = url.sub(%r{(publit\.io/file/)}, "\\1w_#{w}/")
  def topic_label(id)  = TOPIC_LABELS[id] || id.to_s.gsub('-', ' ').split.map(&:capitalize).join(' ')
  def all_posts        = @all_posts
  def nav_data         = @nav_data
  def current_page?(href) = @page_href == href

  # Whether a static page is being built this run — false for a draft page
  # in a production build — so templates can avoid linking to a 404.
  def page_built?(slug) = @page_slugs.include?(slug)

  # Renders a BreadcrumbList JSON-LD <script> tag matching a page's visible
  # .breadcrumb nav. `items` is an ordered array of [name, url] pairs — pass
  # url: nil for the current page (the last item), matching how the visible
  # breadcrumb leaves its own last crumb unlinked.
  def breadcrumb_ld(items)
    entries = items.each_with_index.map do |(name, url), i|
      entry = { '@type' => 'ListItem', 'position' => i + 1, 'name' => name }
      entry['item'] = url if url
      entry
    end
    json = { '@context' => 'https://schema.org', '@type' => 'BreadcrumbList', 'itemListElement' => entries }
    %(  <script type="application/ld+json">\n  #{JSON.generate(json)}\n  </script>\n)
  end

  private

  def make_binding(locals)
    b = binding
    locals.each { |k, v| b.local_variable_set(k, v) }
    b.local_variable_set(:renderer, self)
    b
  end
end

# ── Build helpers ─────────────────────────────────────────────────────────────

def load_collection(directory, model, **options)
  Dir[File.join(directory, '*.md')].filter_map do |path|
    model.new(path, **options)
  rescue StandardError => error
    warn "Error loading #{path}: #{error}"
    nil
  end
end

def visible_entries(entries)
  DRAFTS ? entries : entries.reject(&:draft)
end

def load_posts
  posts = load_collection(POSTS_DIR, Post) +
          load_collection(DRAFTS_DIR, Post, force_draft: true)
  # Break date ties by input order so adding drafts cannot reorder published posts.
  visible_entries(posts).sort_by.with_index { |post, index| [post.date || Date.new(1970), index] }.reverse
end

def load_notes
  visible_entries(load_collection(NOTES_DIR, Note))
    .sort_by { |note| note.date || Date.new(1970) }.reverse
end

def load_photos = load_collection(PHOTOS_DIR, Photo)
def load_books  = load_collection(BOOKS_DIR, Book)
def load_pages  = visible_entries(load_collection(PAGES_DIR, Page))

def load_journeys
  visible_entries(load_collection(JOURNEYS_DIR, Journey))
    .sort_by { |journey| [journey.updated || Date.new(1970), journey.title] }.reverse
end

def load_data(name, **options)
  path = File.join(DATA_DIR, "#{name}.yml")
  return {} unless File.exist?(path)

  YAML.safe_load(File.read(path), **options) || {}
end

def write(path, content)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, content, encoding: 'utf-8')
  puts "  #{path.sub(OUT_DIR + '/', '')}"
end

def write_entries(renderer, entries, template)
  entries.each do |entry|
    html = renderer.render(template, template.to_sym => entry, root: '../')
    write(File.join(OUT_DIR, entry.url_path), html)
  end
end

# ── Build ─────────────────────────────────────────────────────────────────────

# ── CSS bundles ─────────────────────────────────────────────────────────────
# CSS source lives in css/src/ as small fragments (NN-name.css). Each bundle
# below is the concatenation of its fragments, in the order listed, written to
# <out>/css/<bundle>. A fragment may appear in more than one bundle. The
# fragments themselves are not published.
#
# site.css is the core and loads on every page. The others are added per page
# type (PAGE_BUNDLES) or per piece of content (Renderer#content_css).
CSS_BUNDLES = {
  'site.css'               => %w[00-tokens 01-reset-base 01a-utilities 01b-compositions
                                 02-header-nav 03-page-scaffold 08-motion 15-page-hero
                                 16a-filter-btn 18-site-footer 19-breadcrumb 23-theme-light
                                 24-theme-toggle 37-page-crosslinks 43-draft-banner
                                 45-version-stamp],
  'cards.css'              => %w[04-post-card],
  'blog.css'               => %w[09-tag-filter 16-filter-bar],
  'prose.css'              => %w[11b-prose 13-quotebacks],
  'article.css'            => %w[10-post-header 11-post-body 12-post-media
                                 14-post-footer-nav 44-editorial-markup],
  'webmentions.css'        => %w[29-webmentions],
  'code.css'               => %w[28-prism],
  'sidenotes.css'          => %w[33-sidenotes],
  'layout-editorial.css'   => %w[38-layout-editorial],
  'layout-feature.css'     => %w[39-layout-feature],
  'layout-photo-essay.css' => %w[40-layout-photo-essay],
  'layout-dispatch.css'    => %w[41-layout-dispatch],
  'notes.css'              => %w[05-notes-list-text 07-note-single 35-notes-listing],
  'home.css'               => %w[21-gallery-items 34-home-masthead 36-home-posts-sidebar
                                 47-location-ticker 48-listening-to],
  'gallery.css'            => %w[21-gallery-items 21a-gallery-cards 21b-gallery-image-page],
  'reading.css'            => %w[26-now-page 27-books 32-book-archive],
  'bio.css'                => %w[25-bio-page 42-bio-photo],
  'pages.css'              => %w[06-error-404 17-archive-content 20-archive-lists
                                 22-search 46-colophon-pages]
}.freeze

# Stylesheets each template loads after site.css, in order. Content-dependent
# ones (code, sidenotes, layouts) are added by Renderer#content_css.
PAGE_BUNDLES = {
  'home'               => %w[cards.css home.css],
  'blog'               => %w[cards.css blog.css],
  'taxonomy'           => %w[cards.css],
  'series'             => %w[cards.css],
  'journeys'           => %w[cards.css],
  'post'               => %w[prose.css article.css webmentions.css],
  'journey'            => %w[prose.css article.css],
  'note'               => %w[prose.css notes.css],
  'notes'              => %w[prose.css notes.css],
  'gallery'            => %w[gallery.css],
  'gallery_highlights' => %w[gallery.css],
  'photo'              => %w[gallery.css],
  'reading'            => %w[reading.css],
  'now'                => %w[reading.css],
  'book'               => %w[reading.css],
  'bio'                => %w[prose.css bio.css],
  'page'               => %w[pages.css],
  'colophon'           => %w[pages.css],
  '404'                => %w[pages.css],
  'archive'            => %w[pages.css],
  'archive_year'       => %w[pages.css],
  'search'             => %w[pages.css],
  'blogroll'           => []              # passes its own blogroll.css
}.freeze

def bundle_css
  src_dir = File.join(SRC_DIR, 'css', 'src')
  out_css = File.join(OUT_DIR, 'css')
  FileUtils.rm_rf(File.join(out_css, 'src'))
  FileUtils.mkdir_p(out_css)

  used = []
  CSS_BUNDLES.each do |bundle, fragments|
    text = fragments.map do |name|
      path = File.join(src_dir, "#{name}.css")
      abort "CSS bundle #{bundle}: missing fragment css/src/#{name}.css" unless File.exist?(path)
      used << name
      File.read(path, encoding: 'utf-8')
    end.join
    File.write(File.join(out_css, bundle), text)
  end

  fragments = Dir.children(src_dir).grep(/\.css\z/).map { |f| f.delete_suffix('.css') }
  unassigned = fragments - used
  warn "  CSS fragments in no bundle: #{unassigned.sort.join(', ')}" unless unassigned.empty?
  puts "  css/ <- #{CSS_BUNDLES.length} bundles from #{fragments.length} fragments"
end

def prepare_responsive_images(photos)
  configured = photos.select { |photo| !photo.responsive_image.nil? }
  return {} if configured.empty?

  generator = ResponsiveImages.new(root: SRC_DIR)
  configured.each_with_object({}) do |photo, files|
    result = generator.prepare(photo)
    photo.use_generated_images(result)
    files.merge!(result.fetch('files'))
  end
rescue ResponsiveImages::Error => error
  abort "#{error.message}\nResponsive image generation failed. The previous site output was preserved."
end

OUTPUT_MARKER = '.ssg-output'

def resolved_path(path)
  return File.realpath(path) if File.exist?(path) || File.symlink?(path)

  File.join(resolved_path(File.dirname(path)), File.basename(path))
end

def prepare_output_directory
  abort "Refusing to build into a symlink: #{OUT_DIR}" if File.symlink?(OUT_DIR)

  output = resolved_path(OUT_DIR)
  source = File.realpath(SRC_DIR)
  protected_dirs = [
    POSTS_DIR, DRAFTS_DIR, NOTES_DIR, PHOTOS_DIR, BOOKS_DIR, JOURNEYS_DIR,
    PAGES_DIR, DATA_DIR, TEMPLATES_DIR, PARTIALS_DIR, *STATIC_DIRS,
    *%w[.git .github .nova .responsive-image-cache worker tools].map { |dir| File.join(source, dir) },
  ].map { |dir| resolved_path(dir) }

  if source == output || source.start_with?(File.join(output, '')) ||
      protected_dirs.any? { |dir| output == dir || output.start_with?(dir + File::SEPARATOR) }
    abort "Refusing to build into a source directory or ancestor: #{OUT_DIR}"
  end

  if File.exist?(output)
    abort "Output path is not a directory: #{OUT_DIR}" unless File.directory?(output)
    unless Dir.empty?(output)
      marker = File.join(output, OUTPUT_MARKER)
      robots = File.join(output, 'robots.txt')
      # Recognise a generated preview from before the marker was introduced.
      previous_build = File.file?(robots) &&
        File.foreach(robots).any? { |line| line.chomp == "Sitemap: #{SITE_URL}/sitemap.xml" } &&
        File.file?(File.join(output, 'sitemap.xml')) && File.file?(File.join(output, 'index.html'))
      unless (File.file?(marker) && File.read(marker).chomp == SITE_URL) || previous_build
        abort "Refusing to clear a directory without an existing site build: #{OUT_DIR}"
      end
    end
    FileUtils.rm_r(output)
  end

  FileUtils.mkdir_p(output)
  File.write(File.join(output, OUTPUT_MARKER), SITE_URL + "\n")
rescue SystemCallError => error
  abort "Cannot prepare output directory #{OUT_DIR}: #{error.message}"
end

def build
  puts "Building site → #{OUT_DIR}"
  photos = load_photos
  generated_images = prepare_responsive_images(photos)
  prepare_output_directory

  posts    = load_posts
  notes    = load_notes
  books    = load_books
  journeys = load_journeys
  pages    = load_pages
  now_data      = load_data('now', permitted_classes: [Date])
  blogroll_data = load_data('blogroll')
  nav_data      = load_data('nav')
  series_data   = load_data('series')

  puts "Loaded: #{posts.length} posts, #{notes.length} notes, #{photos.length} photos, #{books.length} books, #{journeys.length} journeys, #{pages.length} pages"

  r = Renderer.new(posts, nav_data, pages)

  # ── Posts ──────────────────────────────────────────────────────────────────
  puts "\nPosts:"
  published_posts, draft_posts = posts.partition { |p| !p.draft }
  published_posts.each_with_index do |post, i|
    html = r.render('post', post: post,
                    prev_post: published_posts[i + 1], next_post: i > 0 ? published_posts[i - 1] : nil,
                    root: '../')
    write(File.join(OUT_DIR, 'posts', "#{post.slug}.html"), html)
  end
  if DRAFTS
    draft_posts.each do |post|
      html = r.render('post', post: post, prev_post: nil, next_post: nil, root: '../')
      write(File.join(OUT_DIR, 'drafts', "#{post.slug}.html"), html)
    end
  end

  # ── Notes ──────────────────────────────────────────────────────────────────
  puts "\nNotes:"
  write_entries(r, notes.partition { |entry| !entry.draft }.flatten(1), 'note')

  # ── Photos ─────────────────────────────────────────────────────────────────
  puts "\nPhotos:"
  write_entries(r, photos, 'photo')

  # ── Books ──────────────────────────────────────────────────────────────────
  puts "\nBooks:"
  write_entries(r, books, 'book')

  # ── Journeys ───────────────────────────────────────────────────────────────
  # Draft handling mirrors Notes, not Posts: draft-ness is an in-place front
  # matter flag, so a draft journey still lands in drafts/, but there's no
  # "promote" step that moves the file — you just remove the flag.
  puts "\nJourneys:"
  write_entries(r, journeys.partition { |entry| !entry.draft }.flatten(1), 'journey')

  # ── Index pages ────────────────────────────────────────────────────────────
  puts "\nIndex pages:"

  write(File.join(OUT_DIR, 'blog.html'),
    r.render('blog', posts: posts, root: ''))

  # Notes listing
  write(File.join(OUT_DIR, 'notes.html'),
    r.render('notes', notes: notes, root: ''))

  # Gallery index + highlights
  highlights = photos.select { |p| p.series == 'highlights' }
  write(File.join(OUT_DIR, 'gallery.html'),
    r.render('gallery', photos: photos, highlights: highlights, root: ''))
  write(File.join(OUT_DIR, 'gallery', 'highlights.html'),
    r.render('gallery_highlights', photos: highlights, root: '../'))

  # Reading page
  reading_books  = books.select { |b| b.status == 'reading' }
  read_books     = books.select { |b| b.status == 'read' }.sort_by { |b| b.date_read || Date.new(1970) }.reverse
  write(File.join(OUT_DIR, 'reading.html'),
    r.render('reading', reading_books: reading_books, read_books: read_books, root: ''))

  # Now page
  now_books = books.select(&:on_now_page)
  write(File.join(OUT_DIR, 'now.html'),
    r.render('now', now_data: now_data, now_books: now_books, root: ''))

  # Journeys index
  write(File.join(OUT_DIR, 'journeys.html'),
    r.render('journeys', journeys: journeys, root: ''))

  # Home
  featured_posts   = posts.select(&:featured).first(6)
  hero_photo       = photos.find(&:featured)
  recent_notes     = notes.first(4)
  bio_page         = pages.find { |p| p.slug == 'bio' }
  sidebar_blogroll = (blogroll_data['entries'] || []).select { |e| e['sidebar'] }
  write(File.join(OUT_DIR, 'index.html'),
    r.render('home', posts: posts.first(6), featured_posts: featured_posts,
             recent_notes: recent_notes, bio_page: bio_page, sidebar_blogroll: sidebar_blogroll,
             now_data: now_data, now_books: now_books, hero_photo: hero_photo, root: ''))

  # Archive
  years = posts.map(&:year).compact.uniq.sort.reverse
  write(File.join(OUT_DIR, 'archive.html'),
    r.render('archive', years: years, posts: posts, root: ''))
  years.each do |year|
    write(File.join(OUT_DIR, 'archive', "#{year}.html"),
      r.render('archive_year', year: year, posts: posts.select { |p| p.year == year }, root: '../'))
  end

  # Topics
  topic_groups = Hash.new { |h, k| h[k] = [] }
  posts.each { |p| p.topics.each { |t| topic_groups[t] << p } }
  topic_groups.each do |tid, tposts|
    write(File.join(OUT_DIR, 'topics', "#{tid}.html"),
      r.render('taxonomy', label: TOPIC_LABELS[tid] || tid, description_prefix: 'about',
               path: "topics/#{tid}.html",
               posts: tposts, root: '../'))
  end

  # Categories
  cat_groups = Hash.new { |h, k| h[k] = [] }
  posts.each { |p| p.categories.each { |c| cat_groups[c] << p } }
  cat_groups.each do |cat, cposts|
    write(File.join(OUT_DIR, 'categories', "#{cat}.html"),
      r.render('taxonomy', label: cat, description_prefix: 'in',
               path: "categories/#{cat}.html", posts: cposts, root: '../'))
  end

  # Series — unlike topics/categories, grouped by an explicit slug in
  # series.yml rather than a fixed hash, and posts are ordered oldest-first
  # (a series reads as a sequence of parts, not a reverse-chron feed).
  series_groups = Hash.new { |h, k| h[k] = [] }
  posts.each { |p| series_groups[p.series] << p if p.series }
  series_groups.each do |sid, sposts|
    meta = series_data[sid] || {}
    write(File.join(OUT_DIR, 'series', "#{sid}.html"),
      r.render('series', series_id: sid,
               series_title: meta['title'] || sid.tr('-', ' ').split.map(&:capitalize).join(' '),
               series_description: meta['description'],
               posts: sposts.sort_by { |p| p.date || Date.new(1970) },
               root: '../'))
  end

  # Static pages (bio, blogroll, etc.)
  pages.each do |page|
    extras = page.template == 'blogroll' ? { blogroll_data: blogroll_data } : {}
    html = r.render(page.template, { page: page, root: '' }.merge(extras))
    write(File.join(OUT_DIR, "#{page.slug}.html"), html)
  end

  # 404
  write(File.join(OUT_DIR, '404.html'), r.render('404', root: '/'))

  # ── Feeds ──────────────────────────────────────────────────────────────────
  puts "\nfeeds:"
  feed_posts = published_posts.first(20)
  write(File.join(OUT_DIR, 'feeds', 'rss.xml'),  r.render('feed_rss',  posts: feed_posts))
  write(File.join(OUT_DIR, 'feeds', 'atom.xml'), r.render('feed_atom', posts: feed_posts))

  # ── Sitemap + robots.txt ─────────────────────────────────────────────────────
  # .reject(&:draft) here is belt-and-braces — posts/notes already exclude
  # drafts unless --drafts was passed, but a sitemap is exactly the kind of
  # file where "exclude drafts" should never depend on remembering a flag.
  write(File.join(OUT_DIR, 'sitemap.xml'),
    r.render('sitemap', posts: posts.reject(&:draft), notes: notes.reject(&:draft),
             photos: photos, books: books, journeys: journeys.reject(&:draft), years: years,
             topic_groups: topic_groups, cat_groups: cat_groups, series_groups: series_groups, pages: pages))

  write(File.join(OUT_DIR, 'robots.txt'), <<~ROBOTS)
    User-agent: *
    Disallow: /drafts/

    # Named entries for common AI crawlers, listed explicitly rather than
    # relying only on the wildcard rule above — an intentional, visible
    # stance rather than an accident of omission. All currently Allow,
    # matching the wildcard; flip any to "Disallow: /" to opt that bot out.
    User-agent: GPTBot
    Allow: /

    User-agent: ChatGPT-User
    Allow: /

    User-agent: ClaudeBot
    Allow: /

    User-agent: anthropic-ai
    Allow: /

    User-agent: Google-Extended
    Allow: /

    User-agent: PerplexityBot
    Allow: /

    User-agent: CCBot
    Allow: /

    User-agent: Bytespider
    Allow: /

    Sitemap: #{SITE_URL}/sitemap.xml
  ROBOTS

  # ── llms.txt ─────────────────────────────────────────────────────────────
  # Per llmstxt.org — a curated, high-signal index for LLMs/agents (distinct
  # from sitemap.xml, which is exhaustive and machine-oriented). Rebuilt from
  # whatever content currently exists on every build, same as the sitemap.
  puts "\nllms.txt:"
  llms_recent = posts.reject(&:draft).first(20)
  llms_lines = []
  llms_lines << "# #{SITE_TITLE}"
  llms_lines << ''
  llms_lines << "> #{SITE_DESC}"
  llms_lines << ''
  llms_lines << "Written by #{AUTHOR_NAME} (#{SITE_URL}/bio.html). Every post, note, and page is plain HTML — no paywall, login, or JavaScript required to read the text."
  llms_lines << ''
  llms_lines << '## Recent writing'
  llms_recent.each do |post|
    desc = post.description ? ": #{post.description}" : ''
    llms_lines << "- [#{post.title}](#{post.url})#{desc}"
  end
  llms_lines << ''
  llms_lines << '## Topics'
  TOPIC_LABELS.each do |tid, label|
    llms_lines << "- [#{label}](#{SITE_URL}/topics/#{tid}.html)"
  end
  llms_lines << ''
  unless journeys.reject(&:draft).empty?
    llms_lines << '## Journeys'
    journeys.reject(&:draft).each do |journey|
      desc = journey.description || journey.lede
      llms_lines << "- [#{journey.title}](#{journey.url})#{desc ? ": #{desc}" : ''}"
    end
    llms_lines << ''
  end
  llms_lines << '## More'
  llms_lines << "- [All writing](#{SITE_URL}/blog.html)"
  llms_lines << "- [Notes](#{SITE_URL}/notes.html)"
  llms_lines << "- [Photography](#{SITE_URL}/gallery.html)"
  llms_lines << "- [Reading](#{SITE_URL}/reading.html)"
  llms_lines << "- [Journeys](#{SITE_URL}/journeys.html)"
  llms_lines << "- [About](#{SITE_URL}/bio.html)"
  llms_lines << "- [Full sitemap](#{SITE_URL}/sitemap.xml)"
  llms_lines << "- [RSS feed](#{SITE_URL}/feeds/rss.xml)"
  write(File.join(OUT_DIR, 'llms.txt'), llms_lines.join("\n") + "\n")

  # ── /.well-known/ ────────────────────────────────────────────────────────
  # RFC 9116. Expires is required by the spec — set a year out and let it
  # roll forward on its own with every rebuild after that (so it never
  # silently goes stale the way a hand-set one-off date would).
  puts "\n.well-known/:"
  security_expires = ((Date.today >> 12)).strftime('%Y-%m-%dT00:00:00.000Z')
  write(File.join(OUT_DIR, '.well-known', 'security.txt'), <<~SECURITY)
    Contact: mailto:#{AUTHOR_EMAIL}
    Expires: #{security_expires}
    Preferred-Languages: en
    Canonical: #{SITE_URL}/.well-known/security.txt
  SECURITY

  # ── manifest.json ────────────────────────────────────────────────────────
  # 'minimal-ui' keeps a thin browser chrome (address bar) rather than
  # stripping it entirely — fits a blog people still want to see the URL
  # of, while still getting an app icon/splash if added to a home screen.
  puts "\nmanifest.json:"
  manifest = {
    'name'             => SITE_TITLE,
    'short_name'       => 'William Pickup',
    'description'      => SITE_DESC,
    'start_url'        => '/',
    'scope'            => '/',
    'display'          => 'minimal-ui',
    'lang'             => 'en',
    'background_color' => THEME_COLOR_LIGHT,
    'theme_color'      => THEME_COLOR_LIGHT,
    'icons' => [
      { 'src' => '/assets/favicon.svg',            'sizes' => 'any',     'type' => 'image/svg+xml', 'purpose' => 'any' },
      { 'src' => '/assets/apple-touch-icon.png',    'sizes' => '180x180', 'type' => 'image/png',     'purpose' => 'any' },
      { 'src' => '/assets/icon-maskable-512.png',   'sizes' => '512x512', 'type' => 'image/png',     'purpose' => 'maskable' },
    ],
  }
  write(File.join(OUT_DIR, 'manifest.json'), JSON.pretty_generate(manifest) + "\n")

  # ── Static assets ──────────────────────────────────────────────────────────
  puts "\nAssets:"
  STATIC_DIRS.each do |src|
    next unless Dir.exist?(src)
    dest = File.join(OUT_DIR, File.basename(src))
    FileUtils.rm_rf(dest)
    FileUtils.cp_r(src, dest)
    puts "  #{File.basename(src)}/"
  end
  generated_images.each do |path, source|
    destination = File.join(OUT_DIR, path)
    FileUtils.mkdir_p(File.dirname(destination))
    FileUtils.cp(source, destination)
  end
  bundle_css

  puts "\nDone. #{posts.length} posts · #{notes.length} notes · #{photos.length} photos · #{books.length} books · #{years.length} archive years · #{topic_groups.length} topics · #{cat_groups.length} categories"
end

# Guarded so other scripts can `require_relative 'build'` to reuse Post,
# load_posts, etc. without triggering a full site build as a side effect.
build if __FILE__ == $0
