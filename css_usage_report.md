# CSS usage report (rule level)

583 rules, 86,633 bytes of rule text; 24 page templates; 14,749 bytes are live on every page.

## Rule bytes live per template

| template | live bytes | % of all |
|---|---:|---:|
| post | 37,342 | 43% |
| journey | 28,724 | 33% |
| home | 26,714 | 31% |
| blog | 22,782 | 26% |
| gallery | 20,210 | 23% |
| series | 19,857 | 23% |
| category | 19,632 | 23% |
| topic | 19,632 | 23% |
| notes | 19,115 | 22% |
| journeys | 19,064 | 22% |
| reading | 18,614 | 21% |
| note | 18,247 | 21% |
| bio | 18,038 | 21% |
| book | 17,502 | 20% |
| now | 17,452 | 20% |
| colophon | 17,190 | 20% |
| photo | 17,162 | 20% |
| gallery_highlights | 17,159 | 20% |
| page | 16,605 | 19% |
| blogroll | 16,480 | 19% |
| archive | 16,446 | 19% |
| archive_year | 16,434 | 19% |
| 404 | 15,655 | 18% |
| search | 15,414 | 18% |

## Per fragment: which page sets its rules are live on

(one line per distinct page set; "ALL" = every template; "NONE" = no template)

### 00-tokens  (4,813 bytes)
- **ALL** - 3,158 B, 1 rules, e.g. `:root`

### 01-reset-base  (1,585 bytes)
- **ALL** - 1,404 B, 12 rules, e.g. `*, *::before, *::after; html; html`
- **22 pages, all except: journey, post** - 149 B, 1 rules, e.g. `.container`

### 01a-utilities  (1,086 bytes)
- **NONE** - 1,085 B, 3 rules, e.g. `.text-label; .text-label--sm; .text-label--lg`

### 01b-compositions  (1,014 bytes)
- **blog, category, gallery, home, journeys, reading, series, topic** - 1,013 B, 1 rules, e.g. `.grid`

### 02-header-nav  (2,581 bytes)
- **ALL** - 2,548 B, 19 rules, e.g. `.site-header; .site-header.scrolled; .header-inner`

### 03-page-scaffold  (868 bytes)
- **ALL** - 866 B, 9 rules, e.g. `.page-body; .skip-link; .skip-link:focus`

### 04-post-card  (2,478 bytes)
- **blog, category, home, journeys, series, topic** - 1,695 B, 12 rules, e.g. `.post-card; .post-card a; .post-card__image`
- **blog, category, journeys, series, topic** - 615 B, 2 rules, e.g. `.blog-list .post-card; .blog-list`
- **blog, category, gallery, home, journeys, series, topic** - 102 B, 1 rules, e.g. `.post-card__body, .gallery-card__info`
- **blog, category, home, series, topic** - 64 B, 1 rules, e.g. `.post-card__cat`

### 05-notes-list-text  (582 bytes)
- **notes** - 581 B, 5 rules, e.g. `.notes-list__title; .notes-list__title a; .notes-list__title a:hover`

### 06-error-404  (759 bytes)
- **404** - 757 B, 6 rules, e.g. `.error-page; .error-page__code; .error-page__title`

### 07-note-single  (1,180 bytes)
- **note** - 1,178 B, 8 rules, e.g. `.note-single; .note-single__back; .note-single__back:hover`

### 08-motion  (2,061 bytes)
- **ALL** - 1,185 B, 13 rules, e.g. `from; to; from`
- **NONE** - 645 B, 6 rules, e.g. `.animate-in.reveal--fade; .animate-in.reveal--up; .animate-in.reveal--slower`
- **post** - 60 B, 1 rules, e.g. `.animate-in.reveal--right`

### 09-tag-filter  (504 bytes)
- **blog** - 501 B, 3 rules, e.g. `.tag-filter-notice; .tag-filter-clear; .tag-filter-clear:hover`

### 10-post-header  (2,361 bytes)
- **journey, post** - 1,473 B, 8 rules, e.g. `.post-page; .post-header; .post-header__meta`
- **post** - 886 B, 5 rules, e.g. `.post-header__cat; .post-header__date-cats, .post-header__topics; .post-header__date-cats a`

### 11-post-body  (2,849 bytes)
- **journey, post** - 1,431 B, 13 rules, e.g. `.post-body; .post-body > * + *; .post-body p:first-child::first-letter`
- **journey, note, notes, post** - 539 B, 3 rules, e.g. `.prose blockquote; .prose blockquote p; .prose blockquote cite`
- **bio, journey, note, notes, post** - 453 B, 1 rules, e.g. `.prose a[href^="http"]:not([href*="williampickup`
- **ALL** - 424 B, 1 rules, e.g. `.acr`

### 12-post-media  (1,977 bytes)
- **journey, post** - 1,390 B, 14 rules, e.g. `.post-body figure; .post-body figure img; .post-body figure.figure--wide`
- **post** - 463 B, 4 rules, e.g. `.post-body figure.figure--small; .post-body figure.figure--half; .post-body figure.figure--float-left`
- **NONE** - 91 B, 1 rules, e.g. `.post-body figure.figure--float-right`

### 13-quotebacks  (730 bytes)
- **journey, note, notes, post** - 728 B, 5 rules, e.g. `.prose blockquote.quoteback; .prose blockquote.quoteback p; .prose blockquote.quoteback footer`

### 14-post-footer-nav  (2,864 bytes)
- **post** - 1,728 B, 13 rules, e.g. `.post-tags; .post-nav; .post-nav__item, .photo-nav__item`
- **journey, post** - 704 B, 5 rules, e.g. `.post-footer; .post-back; .post-back::before`
- **NONE** - 382 B, 2 rules, e.g. `.post-tag; .post-tag:hover`

### 15-page-hero  (1,136 bytes)
- **17 pages, all except: 404, book, home, journey, note, photo, post** - 516 B, 3 rules, e.g. `.page-hero; .page-hero__title; .page-hero__title em`
- **blogroll, colophon, journeys, page, series** - 225 B, 1 rules, e.g. `.page-hero__lede`
- **10 pages, all except: 404, book, category, gallery_highlights, home, journey, journeys, note, page, photo, post, search, series, topic** - 201 B, 1 rules, e.g. `.page-hero__eyebrow`
- **category, gallery_highlights, series, topic** - 192 B, 1 rules, e.g. `.page-hero__meta`

### 16-filter-bar  (2,908 bytes)
- **blog** - 2,002 B, 16 rules, e.g. `.blog-filters; .blog-filters; .writing-paths`
- **blog, blogroll** - 640 B, 4 rules, e.g. `.filter-btn; .filter-btn::after; .filter-btn:hover, .filter-btn.active`
- **blog, gallery, notes, reading** - 202 B, 2 rules, e.g. `.page-hero__intro; .page-hero__intro`

### 17-archive-content  (193 bytes)
- **archive, archive_year** - 191 B, 1 rules, e.g. `.archive-content`

### 18-site-footer  (1,165 bytes)
- **ALL** - 1,131 B, 9 rules, e.g. `.site-footer; .footer-nav; .footer-nav__group`

### 19-breadcrumb  (538 bytes)
- **category, gallery_highlights, journey, photo, series, topic** - 537 B, 5 rules, e.g. `.breadcrumb; .breadcrumb a; .breadcrumb a:hover`

### 20-archive-lists  (1,170 bytes)
- **archive** - 540 B, 4 rules, e.g. `.archive-year-item; .archive-year-link; .archive-year-link:hover`
- **archive_year** - 528 B, 4 rules, e.g. `.archive-row; .archive-row__date; .archive-row__title`
- **archive, archive_year** - 100 B, 1 rules, e.g. `.archive-years, .archive-list`

### 21-gallery  (7,722 bytes)
- **gallery** - 2,760 B, 22 rules, e.g. `.gallery-cards; .gallery-card; .gallery-card__cover, .book-card__cover`
- **NONE** - 1,764 B, 12 rules, e.g. `.gallery-item--tall; .gallery-card__meta; .gallery-page-header`
- **photo** - 1,727 B, 13 rules, e.g. `.gallery-image-page; .gallery-image-page__figure; .gallery-image-page__info`
- **gallery_highlights, home** - 513 B, 4 rules, e.g. `.gallery-item; .gallery-item .image-wrap; .gallery-item:hover img`
- **home** - 391 B, 3 rules, e.g. `.gallery-item--wide; .gallery-item--wide .image-wrap; .gallery-item--wide img`
- **gallery_highlights** - 318 B, 1 rules, e.g. `.gallery-grid`
- **gallery, gallery_highlights, home** - 185 B, 1 rules, e.g. `.gallery-item img, .gallery-card__cover img`

### 22-search  (1,959 bytes)
- **NONE** - 1,434 B, 11 rules, e.g. `.search-page; .pagefind-ui__search-input; .pagefind-ui__search-input::placeholder`
- **ALL** - 523 B, 1 rules, e.g. `#search`

### 23-theme-light  (2,438 bytes)
- **ALL** - 1,873 B, 3 rules, e.g. `:root:not([data-theme="dark"]); html[data-theme="light"]; html[data-theme="dark"]`

### 24-theme-toggle  (1,090 bytes)
- **ALL** - 1,046 B, 9 rules, e.g. `.theme-toggle; .theme-toggle:hover; .theme-toggle svg`

### 25-bio-page  (2,304 bytes)
- **bio** - 1,526 B, 10 rules, e.g. `.bio-body; .bio-text; .bio-body`
- **NONE** - 499 B, 5 rules, e.g. `.bio-text.sidenotes-container; .bio-text .footnotes; .bio-text .footnotes hr`
- **bio, book** - 172 B, 1 rules, e.g. `.bio-text p, .book-entry-page__note p`

### 26-now-page  (2,368 bytes)
- **now** - 963 B, 8 rules, e.g. `.now-body; .now-updated; .now-section`
- **now, reading** - 874 B, 8 rules, e.g. `.book-entry; .book-entry__cover; .book-entry__cover img`
- **NONE** - 529 B, 4 rules, e.g. `.book-entry__note; .book-entry__note p; .book-entry__note p:last-child`

### 27-books  (2,282 bytes)
- **book** - 2,280 B, 19 rules, e.g. `.book-page; .book-entry-page; .book-entry-page__header`

### 28-prism  (1,432 bytes)
- **journey, post** - 1,388 B, 5 rules, e.g. `.post-body pre, .post-body code, .post-body pre[; .post-body :not(pre) > code; .post-body pre[class*="language-"]`

### 29-webmentions  (3,214 bytes)
- **NONE** - 3,096 B, 23 rules, e.g. `.webmentions__heading; .webmentions__count; .webmentions__replies`
- **post** - 116 B, 1 rules, e.g. `.webmentions`

### 32-book-archive  (1,671 bytes)
- **NONE** - 879 B, 7 rules, e.g. `.book-index; .book-card__date-read; .book-card`
- **reading** - 577 B, 4 rules, e.g. `.book-archive; .book-archive__section; .book-archive__year`
- **book** - 152 B, 3 rules, e.g. `.book-entry-page__header; .book-entry-page__header; .book-cover`

### 33-sidenotes  (4,057 bytes)
- **post** - 2,580 B, 17 rules, e.g. `.sidenote; .sidenote-toggle; .sidenote-checkbox`
- **NONE** - 677 B, 4 rules, e.g. `.newthought; .epigraph; .epigraph p`
- **journey, post** - 124 B, 2 rules, e.g. `.has-sidenotes .post-page; .has-sidenotes .post-page .post-body`

### 34-home-masthead  (2,232 bytes)
- **home** - 2,230 B, 13 rules, e.g. `.page-home .site-title; .home-masthead; .home-masthead h1`

### 35-notes-listing  (1,029 bytes)
- **notes** - 997 B, 7 rules, e.g. `.notes-list; .notes-list__item; .notes-list__item:first-child`

### 36-home-posts-sidebar  (4,774 bytes)
- **home** - 4,687 B, 40 rules, e.g. `.home-posts; .home-posts__header; .home-posts__label`

### 37-page-crosslinks  (335 bytes)
- **blog, gallery, reading** - 333 B, 3 rules, e.g. `.page-crosslink; .page-crosslink a; .page-crosslink a:hover`

### 38-layout-editorial  (4,790 bytes)
- **post** - 3,438 B, 19 rules, e.g. `.layout--editorial; .layout--editorial .post-header__title; .layout--editorial .post-body > p:first-of-type:`
- **NONE** - 1,033 B, 7 rules, e.g. `.layout--editorial .post-body figure.figure--flo; .layout--editorial .post-body .col--full; .layout--editorial .post-body .col--wide`

### 39-layout-feature  (606 bytes)
- **NONE** - 331 B, 2 rules, e.g. `.layout--feature .feature-hero; .layout--feature .feature-hero img`
- **post** - 274 B, 2 rules, e.g. `.layout--feature .post-header; .layout--feature .post-header__title`

### 40-layout-photo-essay  (3,558 bytes)
- **journey, post** - 2,710 B, 19 rules, e.g. `.layout--photo-essay; .layout--photo-essay .post-header__title; .layout--photo-essay .post-header__lede`
- **journey** - 816 B, 8 rules, e.g. `.layout--photo-essay .post-body .photo-text; .layout--photo-essay .post-body .photo-text__bod; .layout--photo-essay .post-body .photo-text__bod`

### 41-layout-dispatch  (430 bytes)
- **post** - 426 B, 3 rules, e.g. `.layout--dispatch; .layout--dispatch .post-header; .layout--dispatch .post-header__date, .layout--d`

### 42-bio-photo  (275 bytes)
- **bio** - 272 B, 2 rules, e.g. `.bio-photo; .bio-photo img`

### 43-draft-banner  (453 bytes)
- **journey, note, post** - 451 B, 1 rules, e.g. `.draft-banner`

### 44-editorial-markup  (1,233 bytes)
- **journey, post** - 1,231 B, 5 rules, e.g. `.post-body mark; .post-body del; .prose .pullquote`

### 45-version-stamp  (516 bytes)
- **ALL** - 514 B, 2 rules, e.g. `.footer-version; .footer-version:hover`

### 46-colophon-pages  (1,352 bytes)
- **colophon, page** - 966 B, 6 rules, e.g. `.colophon-body, .page-prose; .colophon-body h2, .page-prose h2; .colophon-body p, .page-prose p, .colophon-body `
- **colophon** - 384 B, 3 rules, e.g. `.colophon-meta; .colophon-meta a; .colophon-meta a:hover`

### 47-location-ticker  (824 bytes)
- **home** - 456 B, 1 rules, e.g. `.location-ticker`
- **NONE** - 216 B, 3 rules, e.g. `.location-ticker.is-loaded; .location-ticker__track; .location-ticker__track`
- **ALL** - 77 B, 2 rules, e.g. `from; to`

### 48-listening-to  (523 bytes)
- **home** - 480 B, 2 rules, e.g. `.listening-to; .listening-to strong`
- **NONE** - 42 B, 1 rules, e.g. `.listening-to.is-loaded`

## Markdown content scanned

| directory | files | layouts | has_sidenotes |
|---|---:|---|---:|
| _posts | 119 | draft: 1, standard: 1 | 2 |
| _drafts | 9 | dispatch: 1, editorial: 1, feature: 1, photo-essay: 5 | 1 |
| _journeys | 1 | photo-essay: 1 | 0 |
| _notes | 2 | - | 0 |
| _pages | 4 | - | 0 |
| _books | 4 | - | 0 |
| _photos | 8 | - | 0 |

## Class sources

- named in templates: 190
- dynamic (JS/build.rb only, or cat--*): 14
- found in markdown only: 26
- named nowhere (dead candidates): 68

### Found in markdown only (class: files using it)

- `col--margin-right`: 1 file(s), e.g. the-slow-work-of-repair.md
- `figure--float-left`: 1 file(s), e.g. ceramics-destinations-in-kyoto.md
- `figure--full`: 2 file(s), e.g. melbourne-to-the-coast.md, the-slow-work-of-repair.md
- `figure--half`: 4 file(s), e.g. nullarbor-part-1.md, nullarbor-part-3.md
- `figure--portrait`: 5 file(s), e.g. melbourne-to-the-coast.md, nullarbor-part-1.md
- `figure--small`: 1 file(s), e.g. ceramics-destinations-in-kyoto.md
- `figure--video`: 12 file(s), e.g. a-potters-potter.md, inhabit-movie.md
- `figure--wide`: 6 file(s), e.g. melbourne-to-the-coast.md, nullarbor-part-1.md
- `layout--dispatch`: 1 file(s), e.g. reading-derek-jarman-in-june.md
- `layout--editorial`: 1 file(s), e.g. the-slow-work-of-repair.md
- `layout--feature`: 1 file(s), e.g. hammersmith-evening.md
- `layout--photo-essay`: 6 file(s), e.g. melbourne-to-the-coast.md, nullarbor-part-1.md
- `marginnote`: 1 file(s), e.g. connections.md
- `part-label`: 5 file(s), e.g. melbourne-to-the-coast.md, nullarbor-part-1.md
- `photo-pair`: 4 file(s), e.g. melbourne-to-the-coast.md, nullarbor-part-2.md
- `photo-text`: 1 file(s), e.g. melbourne-to-the-coast.md
- `photo-text--left`: 1 file(s), e.g. melbourne-to-the-coast.md
- `photo-text--right`: 1 file(s), e.g. melbourne-to-the-coast.md
- `photo-text__body`: 1 file(s), e.g. melbourne-to-the-coast.md
- `pullquote`: 5 file(s), e.g. melbourne-to-the-coast.md, nullarbor-part-1.md
- `reveal--right`: 3 file(s), e.g. nullarbor-part-1.md, nullarbor-part-3.md
- `sidenote`: 2 file(s), e.g. a-lucky-find.md, ceramics-destinations-in-tokyo.md
- `sidenote-checkbox`: 2 file(s), e.g. a-lucky-find.md, ceramics-destinations-in-tokyo.md
- `sidenote-content`: 2 file(s), e.g. a-lucky-find.md, ceramics-destinations-in-tokyo.md
- `sidenote-numbered`: 2 file(s), e.g. a-lucky-find.md, ceramics-destinations-in-tokyo.md
- `sidenote-toggle`: 2 file(s), e.g. a-lucky-find.md, ceramics-destinations-in-tokyo.md

### Dead candidates: in CSS, named nowhere

- 01a-utilities: `text-label`, `text-label--lg`, `text-label--sm`
- 08-motion: `reveal--fade`, `reveal--fast`, `reveal--faster`, `reveal--slow`, `reveal--slower`, `reveal--up`
- 12-post-media: `figure--float-right`
- 14-post-footer-nav: `figure--float-right`, `photo-nav__item`, `photo-nav__item--next`, `photo-nav__item--prev`, `photo-nav__label`, `post-tag`
- 21-gallery: `book-card__cover`, `gallery-card__meta`, `gallery-image-page__meta`, `gallery-item--tall`, `gallery-page-header`, `gallery-page-header__desc`, `gallery-page-header__meta`, `gallery-page-header__title`, `photo-nav`, `photo-nav__item`, `photo-nav__title`
- 22-search: `pagefind-ui__button`, `pagefind-ui__result`, `pagefind-ui__result-excerpt`, `pagefind-ui__result-link`, `pagefind-ui__result-title`, `pagefind-ui__search-input`, `search-page`
- 25-bio-page: `footnotes`
- 26-now-page: `book-card__info`, `book-card__title`, `book-entry__note`, `now-footer-note`
- 29-webmentions: `webmention--reply`, `webmention__author`, `webmention__avatar`, `webmention__avatar-placeholder`, `webmention__date`, `webmention__meta`, `webmention__source`, `webmention__text`, `webmentions__avatars`, `webmentions__count`, `webmentions__heading`, `webmentions__mentions`, `webmentions__reactions`, `webmentions__reactions-label`, `webmentions__replies`
- 32-book-archive: `book-card`, `book-card__author`, `book-card__cover`, `book-card__date-read`, `book-card__title`, `book-index`
- 33-sidenotes: `epigraph`, `newthought`
- 38-layout-editorial: `col--full`, `col--left`, `col--margin-left`, `col--narrow`, `col--right`, `col--wide`, `figure--float-right`
- 39-layout-feature: `feature-hero`
- 41-layout-dispatch: `post-header__date`
- 47-location-ticker: `is-loaded`, `location-ticker__track`
- 48-listening-to: `is-loaded`

### Dynamic classes

`acr`, `animate-in`, `cat--books-ideas`, `cat--health-wellbeing`, `cat--learning-making`, `cat--places-experiences`, `cat--simple-living`, `cat--systems-thinking`, `has-sidenotes`, `open`, `quoteback`, `reveal--left`, `scrolled`, `will-animate`

