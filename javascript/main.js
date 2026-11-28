/* ─────────────────────────────────────────────
   main.js
   ───────────────────────────────────────────── */

(function () {
  'use strict';

  /* ── Theme toggle ────────────────────────────────────────────────────
     Reads localStorage on load; falls back to prefers-color-scheme.
     Applies data-theme to <html>. Sun icon = dark mode, moon = light.
  ──────────────────────────────────────────────────────────────────── */
  (function initTheme() {
    let stored;
    try { stored = localStorage.getItem('theme'); } catch {}
    const prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches;
    const theme = stored || (prefersDark ? 'dark' : 'light');
    document.documentElement.setAttribute('data-theme', theme);
  })();

  const themeBtn = document.querySelector('.theme-toggle');
  if (themeBtn) {
    themeBtn.addEventListener('click', () => {
      const current = document.documentElement.getAttribute('data-theme');
      const next = current === 'dark' ? 'light' : 'dark';
      document.documentElement.setAttribute('data-theme', next);
      try { localStorage.setItem('theme', next); } catch {}
    });
  }

  /* ── Promote markdown blockquotes to Quotebacks ──────────────────────
     Convention: blockquote whose last paragraph starts with — and
     contains a link:
       > Quote text here.
       >
       > — Author Name, [Article Title](https://example.com)
     The link provides the cite URL and title; text before the first
     comma is treated as the author.
  ──────────────────────────────────────────────────────────────────── */
  document.querySelectorAll('.prose blockquote:not(.quoteback)').forEach(bq => {
    const paras = [...bq.querySelectorAll(':scope > p')];
    if (!paras.length) return;

    const attribution = paras[paras.length - 1];
    if (!/^[—–]/.test(attribution.textContent.trim())) return;

    const link = attribution.querySelector('a');
    if (!link) return;

    const cite      = link.href;
    const dataTitle = link.textContent.trim();
    const raw       = attribution.textContent.trim().replace(/^[—–]\s*/, '');
    const author    = raw.split(/,\s*/)[0].trim();

    const footer = document.createElement('footer');
    footer.innerHTML = `${author}<cite> <a href="${cite}">${dataTitle}</a></cite>`;

    attribution.remove();
    bq.appendChild(footer);
    bq.classList.add('quoteback');
    bq.setAttribute('cite', cite);
    bq.setAttribute('data-title', dataTitle);
    bq.setAttribute('data-author', author);
  });

  /* ── Scroll: add border to header when page scrolls ── */
  const header = document.querySelector('.site-header');
  if (header) {
    const onScroll = () => header.classList.toggle('scrolled', window.scrollY > 20);
    window.addEventListener('scroll', onScroll, { passive: true });
    onScroll();
  }

  /* ── Mobile nav toggle ── */
  const toggle = document.querySelector('.nav-toggle');
  const nav    = document.querySelector('.main-nav');
  if (header && toggle && nav) {
    const mobile = window.matchMedia('(max-width: 640px)');
    const setMenuOpen = open => {
      toggle.setAttribute('aria-expanded', String(open));
      nav.classList.toggle('open', open);
    };

    toggle.addEventListener('click', () => {
      const open = toggle.getAttribute('aria-expanded') !== 'true';
      setMenuOpen(open);
      if (open) nav.querySelector('a')?.focus();
    });
    header.addEventListener('keydown', event => {
      if (event.key !== 'Escape' || toggle.getAttribute('aria-expanded') !== 'true') return;
      setMenuOpen(false);
      toggle.focus();
    });
    header.addEventListener('focusout', event => {
      if (event.relatedTarget && !header.contains(event.relatedTarget)) setMenuOpen(false);
    });
    nav.addEventListener('click', event => {
      if (event.target.closest('a')) setMenuOpen(false);
    });
    mobile.addEventListener('change', () => setMenuOpen(false));
    header.classList.add('nav-enhanced');
  }

  /* ── Mark current page nav link ── */
  const path = window.location.pathname.split('/').pop() || 'index.html';
  document.querySelectorAll('.main-nav a').forEach(link => {
    const href = link.getAttribute('href');
    if (href === path || (path === '' && href === 'index.html')) {
      link.setAttribute('aria-current', 'page');
    }
  });

  /* ── Scroll-reveal: fade + rise elements into view ─────────────────
     Elements matching the selector start invisible (.will-animate).
     When they enter the viewport the observer adds .animate-in which
     triggers a CSS keyframe — fadeUp by default, or slideInLeft /
     slideInRight / fadeIn if the element also carries a `reveal--*`
     modifier class (see site.css). Siblings within a shared parent
     get a staggered delay so grouped items arrive in sequence.
     Respects prefers-reduced-motion via CSS — no JS branch needed.

     `.reveal` is the author-facing hook: add `class="reveal reveal--left"`
     (or --right, --fade, --up) to any element in post content — a
     figure, a div, a paragraph — to opt it into this same system.
  ──────────────────────────────────────────────────────────────────── */
  const REVEAL_SELECTOR = [
    '.home-masthead__name',
    '.home-hero',
    '.now-strip__item',
    '.post-card',
    '.gallery-item',
    '.now-section',
    '.page-hero',
    '.bio-layout > *',
    '.work-item',
    '.reveal',
  ].join(', ');

  const revealItems = document.querySelectorAll(REVEAL_SELECTOR);

  if ('IntersectionObserver' in window && revealItems.length) {
    // Mark all targets invisible before observation begins
    revealItems.forEach(el => el.classList.add('will-animate'));

    // Compute stagger delay: index among siblings that share the same selector
    revealItems.forEach(el => {
      const siblings = el.parentElement
        ? [...el.parentElement.querySelectorAll(REVEAL_SELECTOR)]
        : [];
      const idx = siblings.indexOf(el);
      if (idx > 0) el.style.animationDelay = (idx * 0.07) + 's';
    });

    const io = new IntersectionObserver((entries) => {
      entries.forEach(entry => {
        if (entry.isIntersecting) {
          entry.target.classList.remove('will-animate');
          entry.target.classList.add('animate-in');
          io.unobserve(entry.target);
        }
      });
    }, { threshold: 0.06, rootMargin: '0px 0px -40px 0px' });

    revealItems.forEach(el => io.observe(el));
  }

  /* ── Writing filters ── */
  const filterBtns = [...document.querySelectorAll('.blog-filters .filter-btn')];
  if (filterBtns.length) {
    const items = [...document.querySelectorAll('.blog-list .post-card')];
    const status = document.getElementById('post-filter-status');
    const notice = document.getElementById('tagFilterNotice');

    function applyFilter(button, tag) {
      filterBtns.forEach(btn => btn.setAttribute('aria-pressed', String(btn === button)));
      let count = 0;
      items.forEach(item => {
        const values = tag
          ? (item.dataset.tags || '').split(/[;\n]/).map(value => value.trim())
          : (item.dataset.category || '').split(';');
        item.hidden = tag ? !values.includes(tag)
          : button.dataset.filter !== 'all' && !values.includes(button.dataset.filter);
        if (!item.hidden) count++;
      });

      const result = count === 1 ? '1 post' : count + ' posts';
      notice.hidden = !tag;
      if (tag) {
        document.getElementById('tagFilterLabel').textContent = tag;
        document.getElementById('tagFilterCount').textContent = result;
      }
      status.textContent = tag ? result + ' tagged ' + tag : result + ' shown';
    }

    filterBtns.forEach(button => {
      button.addEventListener('click', () => {
        if (location.hash) history.replaceState(null, '', location.pathname + location.search);
        applyFilter(button);
      });
    });

    document.querySelector('.tag-filter-clear').addEventListener('click', () => {
      filterBtns[0].click();
      filterBtns[0].focus();
    });

    document.querySelectorAll('[data-filter-link]').forEach(link => {
      link.addEventListener('click', event => {
        const button = filterBtns.find(btn => btn.dataset.filter === link.dataset.filterLink);
        if (!button) return;
        event.preventDefault();
        button.click();
        button.focus();
      });
    });

    function applyHashFilter() {
      let tag = location.hash.slice(1);
      try { tag = decodeURIComponent(tag); } catch {}
      applyFilter(tag ? null : filterBtns[0], tag);
    }

    window.addEventListener('hashchange', applyHashFilter);
    if (location.hash) applyHashFilter();
  }

  /* ── Webmentions ───────────────────────────────────────────────────
     Fetches from webmention.io and renders replies, likes, and
     mentions. The target URL is read from data-url on the section
     so it works on local preview and live site alike.
  ──────────────────────────────────────────────────────────────────── */
  (function initWebmentions() {
    const section = document.getElementById('webmentions');
    if (!section) return;
    const targetUrl = section.dataset.url;
    if (!targetUrl) return;

    function element(tag, className, text) {
      const node = document.createElement(tag);
      if (className) node.className = className;
      if (text !== undefined) node.textContent = text;
      return node;
    }

    function httpUrl(value) {
      if (typeof value !== 'string') return null;
      try {
        const url = new URL(value);
        return ['https:', 'http:'].includes(url.protocol) && !url.username && !url.password ? url : null;
      } catch {
        return null;
      }
    }

    function linkOrText(url, className, text) {
      const node = element(url ? 'a' : 'span', className, text);
      if (url) node.href = url.href;
      return node;
    }

    function avatar(url, name, size) {
      const image = element('img', 'webmention__avatar');
      image.src = url.href;
      image.alt = name;
      image.width = size;
      image.height = size;
      image.loading = 'lazy';
      return image;
    }

    function list(tag, className, items, renderItem) {
      const node = element(tag, className);
      node.setAttribute('role', 'list');
      node.append(...items.map(renderItem));
      return node;
    }

    const BLOCKED_DOMAINS = []; // add hostnames here if spam ever shows up

    function sourceOf(mention) {
      return httpUrl(mention['wm-source']) || httpUrl(mention.url);
    }

    function isLikelySpam(mention) {
      if (!mention || typeof mention !== 'object') return true;
      const source = sourceOf(mention);
      if (!source || BLOCKED_DOMAINS.includes(source.hostname)) return true;

      const author = mention.author || {};
      const text = typeof mention.content?.text === 'string' ? mention.content.text.trim() : '';
      const hasIdentity = !!(author.name || httpUrl(author.photo));
      const hasText = text.length >= 2;
      return !hasText && (mention['wm-property'] === 'in-reply-to' || !hasIdentity);
    }

    function reply(mention) {
      const author = mention.author || {};
      const name = author.name || 'Someone';
      const photo = httpUrl(author.photo);
      const source = httpUrl(mention.url) || sourceOf(mention);
      const authorNode = linkOrText(httpUrl(author.url) || source, 'webmention__author');
      if (photo) authorNode.append(avatar(photo, '', 36));
      authorNode.append(element('span', null, name));

      const meta = element('div', 'webmention__meta');
      meta.append(authorNode);
      if (mention.published) {
        const date = new Date(mention.published);
        if (!Number.isNaN(date.getTime())) {
          const time = element('time', 'webmention__date', date.toLocaleDateString('en-AU', {
            year: 'numeric', month: 'long', day: 'numeric',
          }));
          time.dateTime = date.toISOString();
          meta.append(time);
        }
      }

      const item = element('li', 'webmention webmention--reply');
      item.append(meta, element('p', 'webmention__text', mention.content.text));
      item.append(linkOrText(source, 'webmention__source', 'source ↗'));
      return item;
    }

    function reaction(mention) {
      const author = mention.author || {};
      const name = author.name || 'Someone';
      const photo = httpUrl(author.photo);
      const link = linkOrText(httpUrl(author.url) || sourceOf(mention));
      const verb = { 'repost-of': 'reposted', 'bookmark-of': 'bookmarked' }[mention['wm-property']] || 'liked';
      link.title = name + ' ' + verb + ' this';
      link.setAttribute('aria-label', link.title);
      if (photo) {
        link.append(avatar(photo, name, 32));
      } else {
        link.append(element('span', 'webmention__avatar-placeholder', String(name)[0].toUpperCase()));
      }
      const item = element('li');
      item.append(link);
      return item;
    }

    function mentionItem(mention) {
      const source = sourceOf(mention);
      const item = element('li');
      item.append(linkOrText(source, null, mention.author?.name || source.hostname), ' mentioned this');
      return item;
    }

    fetch('https://webmention.io/api/mentions.jf2?per-page=50&target=' + encodeURIComponent(targetUrl))
      .then(response => {
        if (!response.ok) throw new Error('Webmentions unavailable');
        return response.json();
      })
      .then(data => {
        if (!Array.isArray(data?.children)) return;
        const all = data.children.filter(mention => !isLikelySpam(mention));
        if (!all.length) return;

        const replies = all.filter(mention => mention['wm-property'] === 'in-reply-to');
        const reactions = all.filter(mention => ['like-of', 'repost-of', 'bookmark-of'].includes(mention['wm-property']));
        const mentions = all.filter(mention => mention['wm-property'] === 'mention-of');

        const heading = element('p', 'webmentions__heading text-label text-label--sm', 'Webmentions ');
        heading.append(element('span', 'webmentions__count', String(all.length)));
        const content = [heading];
        if (replies.length) content.push(list('ol', 'webmentions__replies', replies, reply));
        if (reactions.length) {
          const group = element('div', 'webmentions__reactions');
          const count = reactions.length + (reactions.length === 1 ? ' reaction' : ' reactions');
          group.append(
            element('p', 'webmentions__reactions-label text-label text-label--sm', count),
            list('ul', 'webmentions__avatars', reactions, reaction),
          );
          content.push(group);
        }
        if (mentions.length) content.push(list('ul', 'webmentions__mentions', mentions, mentionItem));

        section.replaceChildren(...content);
        section.hidden = false;
      })
      .catch(() => {});
  })();

  /* ── Location ticker ────────────────────────────────────────────────
     Home page only. Fetches current temperature from Open-Meteo (free,
     no key, CORS-friendly) and shows coordinates + temp + local time.
     Hidden element revealed on success; silent failure on any error.
  ──────────────────────────────────────────────────────────────────── */
  (function initLocationTicker() {
    const el = document.getElementById('location-ticker');
    if (!el) return;

    const LAT  = -33.767;
    const LON  = 151.283;
    const TZ   = 'Australia/Sydney';

    function toDMS(deg, posDir, negDir) {
      const d   = Math.floor(Math.abs(deg));
      const mf  = (Math.abs(deg) - d) * 60;
      const m   = Math.floor(mf);
      const dir = deg >= 0 ? posDir : negDir;
      return d + '°' + (m < 10 ? '0' : '') + m + '′' + dir;
    }

    function localTime() {
      return new Date().toLocaleTimeString('en-AU', {
        timeZone: TZ, hour: 'numeric', minute: '2-digit', hour12: true
      }).replace(/\s?[AP]M/, m => m.trim().toLowerCase());
    }

    const url = 'https://api.open-meteo.com/v1/forecast'
      + '?latitude=' + LAT + '&longitude=' + LON
      + '&current=temperature_2m&timezone=' + encodeURIComponent(TZ);

    fetch(url)
      .then(r => r.json())
      .then(data => {
        const temp = Math.round(data.current.temperature_2m);
        const lat  = toDMS(LAT, 'N', 'S');
        const lon  = toDMS(LON, 'E', 'W');
        const text = lat + ' ' + lon + ' · ' + temp + '°C · ' + localTime();
        const sep  = '             ';
        const track = document.createElement('span');
        track.className = 'location-ticker__track';
        track.textContent = text + sep + text + sep;
        el.textContent = '';
        el.appendChild(track);
        el.hidden = false;
        requestAnimationFrame(() => el.classList.add('is-loaded'));
      })
      .catch(() => {});
  })();

  /* ── Listening to ────────────────────────────────────────────────────
     Home page only. Polls ListenBrainz's playing-now endpoint (free,
     no key, CORS-friendly) and shows track + artist when something is
     actively playing. No-ops entirely if data-user is blank (not yet
     configured) or the API has nothing playing. Silent failure on any
     error, matching the location ticker's pattern.
  ──────────────────────────────────────────────────────────────────── */
  (function initListeningTo() {
    const el = document.getElementById('listening-to');
    if (!el) return;
    const user = el.dataset.user;
    if (!user) return;

    function esc(str) {
      return String(str)
        .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
    }

    function render() {
      const url = 'https://api.listenbrainz.org/1/user/' + encodeURIComponent(user) + '/playing-now';
      fetch(url)
        .then(r => r.json())
        .then(data => {
          const listens = data.payload && data.payload.listens;
          if (!listens || !listens.length) return;
          const meta   = listens[0].track_metadata || {};
          const track  = meta.track_name;
          const artist = meta.artist_name;
          if (!track || !artist) return;
          el.innerHTML = 'Listening to <strong>' + esc(track) + '</strong> by ' + esc(artist);
          el.hidden = false;
          requestAnimationFrame(() => el.classList.add('is-loaded'));
        })
        .catch(() => {});
    }

    render();
    // Re-check periodically in case a track starts after page load —
    // no need to be aggressive, this is a passive status line not a player.
    setInterval(render, 60000);
  })();

})();