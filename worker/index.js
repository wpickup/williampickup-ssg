// wp-feed-proxy — Cloudflare Worker
//
// Fetches an RSS/Atom feed server-side and returns just the latest entry
// (title, url, date) as JSON. Exists because most blogs' RSS feeds don't
// send CORS headers, so the blogroll page's client-side enrichment
// (javascript/blogroll.js) can't fetch them directly from the browser.
//
// Deployed at https://wp-feed-proxy.williampickup.workers.dev/

import feedRoutes from './feed-routes.js';

const CACHE_TTL = 2 * 60 * 60; // 2 hours
const MAX_FEED_BYTES = 2 * 1024 * 1024;
const FEED_TIMEOUT_MS = 10_000;
const MAX_REDIRECTS = 5;
const REDIRECT_STATUSES = [301, 302, 303, 307, 308];
const ALLOWED_ORIGIN = 'https://williampickup.org';
const USER_AGENT = 'WilliampickupFeedbot/1.0 (+https://williampickup.org)';
const allowedFeeds = new Map(Object.entries(feedRoutes).map(([feed, redirects]) => [
  new URL(feed).href, new Set(redirects.map(url => new URL(url).href)),
]));

export default {
  async fetch(request, env, ctx) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders(request) });
    }
    if (request.method !== 'GET') {
      return jsonResponse({ error: 'method_not_allowed' }, 405, request);
    }

    const { searchParams } = new URL(request.url);
    const feedUrl = searchParams.get('url');
    if (!feedUrl) {
      return jsonResponse({ error: 'missing_url' }, 400, request);
    }

    const url = webUrl(feedUrl);
    if (!url) return jsonResponse({ error: 'invalid_url' }, 400, request);
    const redirects = allowedFeeds.get(url.href);
    if (!redirects) return jsonResponse({ error: 'feed_not_allowed' }, 403, request);

    const cache = caches.default;
    const cacheKey = new Request(`https://feedproxy.internal/v2/${encodeURIComponent(url.href)}`);
    const cached = await cache.match(cacheKey);
    if (cached) {
      const body = await cached.json();
      return jsonResponse(body, 200, request);
    }

    let result;
    try {
      const { xml, finalUrl } = await fetchFeed(url, redirects);
      result = parseFeed(xml);
      if (result) result.url = webUrl(result.url, finalUrl)?.href ?? null;
    } catch {
      return jsonResponse({ error: 'fetch_failed' }, 502, request);
    }
    if (!result) return jsonResponse({ error: 'parse_failed' }, 422, request);

    const cacheValue = new Response(JSON.stringify(result), {
      headers: {
        'Content-Type': 'application/json',
        'Cache-Control': `public, max-age=${CACHE_TTL}`,
      },
    });
    ctx.waitUntil(cache.put(cacheKey, cacheValue));

    return jsonResponse(result, 200, request);
  },
};

function webUrl(value, base) {
  try {
    const url = new URL(value, base);
    if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password) return null;
    return url;
  } catch {
    return null;
  }
}

async function fetchFeed(start, redirects) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), FEED_TIMEOUT_MS);
  let url = start;
  let hops = 0;
  try {
    while (true) {
      const response = await fetch(url.href, {
        redirect: 'manual',
        signal: controller.signal,
        headers: {
          'User-Agent': USER_AGENT,
          'Accept': 'application/rss+xml, application/atom+xml, application/xml, text/xml, */*',
        },
        cf: { cacheTtl: CACHE_TTL, cacheEverything: false },
      });
      if (response.ok) return { xml: await readFeed(response), finalUrl: url };

      await response.body?.cancel();
      const location = response.headers.get('Location');
      const next = location && webUrl(location, url);
      if (!REDIRECT_STATUSES.includes(response.status) || !next ||
          !redirects.has(next.href) || hops >= MAX_REDIRECTS) {
        throw new Error('Upstream response rejected');
      }
      url = next;
      hops++;
    }
  } finally {
    clearTimeout(timeout);
  }
}

async function readFeed(response) {
  if (Number(response.headers.get('Content-Length')) > MAX_FEED_BYTES) {
    await response.body?.cancel();
    throw new Error('Feed too large');
  }
  if (!response.body) return '';

  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let bytes = 0;
  let text = '';
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) return text + decoder.decode();
      bytes += value.byteLength;
      if (bytes > MAX_FEED_BYTES) {
        await reader.cancel();
        throw new Error('Feed too large');
      }
      text += decoder.decode(value, { stream: true });
    }
  } finally {
    reader.releaseLock();
  }
}

function parseFeed(xml) {
  const isAtom = /<feed[^>]+xmlns/.test(xml) || xml.includes('<entry>') || xml.includes('<entry ');
  return isAtom ? parseAtom(xml) : parseRss(xml);
}

function text(xml, tag) {
  const re = new RegExp(
    `<${tag}[^>]*><!\\[CDATA\\[([\\s\\S]*?)\\]\\]><\\/${tag}>|<${tag}[^>]*>([\\s\\S]*?)<\\/${tag}>`,
    'i'
  );
  const m = xml.match(re);
  if (!m) return null;
  return decode((m[1] ?? m[2] ?? '').trim());
}

function linkHref(xml) {
  const alt = xml.match(/<link[^>]+rel=["']alternate["'][^>]+href=["']([^"']+)["']/i)?.[1];
  if (alt) return decode(alt.trim());
  const any = xml.match(/<link[^>]+href=["']([^"']+)["']/i)?.[1];
  return any ? decode(any.trim()) : null;
}

function parseRss(xml) {
  const m = xml.match(/<item[\s>]([\s\S]*?)<\/item>/i);
  if (!m) return null;
  const item = m[1];
  const title = text(item, 'title');
  const link = text(item, 'link') ?? linkHref(item);
  const date = text(item, 'pubDate') ?? text(item, 'dc:date') ?? text(item, 'published');
  if (!title || !link) return null;
  return { title, url: link, date: date ?? null };
}

function parseAtom(xml) {
  const m = xml.match(/<entry[\s>]([\s\S]*?)<\/entry>/i);
  if (!m) return null;
  const entry = m[1];
  const title = text(entry, 'title');
  const link = linkHref(entry) ?? text(entry, 'link');
  const date = text(entry, 'updated') ?? text(entry, 'published');
  if (!title || !link) return null;
  return { title, url: link, date: date ?? null };
}

function decode(str) {
  return str
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&#(\d+);/g, (_, n) => String.fromCharCode(Number(n)))
    .replace(/&#x([0-9a-f]+);/gi, (_, h) => String.fromCharCode(parseInt(h, 16)));
}

function corsHeaders(request) {
  const origin = request.headers.get('Origin') ?? '';
  const allowed = origin === ALLOWED_ORIGIN || origin.startsWith('http://localhost');
  return {
    'Access-Control-Allow-Origin': allowed ? origin : ALLOWED_ORIGIN,
    'Access-Control-Allow-Methods': 'GET, OPTIONS',
    'Access-Control-Max-Age': '86400',
    'Vary': 'Origin',
  };
}

function jsonResponse(body, status, request) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json',
      'Cache-Control': status === 200 ? `public, max-age=${CACHE_TTL}` : 'no-store',
      ...corsHeaders(request),
    },
  });
}
