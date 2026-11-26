#!/usr/bin/env python3
"""css_usage.py (v3) — READ-ONLY. Rule-level analysis of which CSS each page
template can actually use. Writes css_usage_report.md; changes nothing else.

Usage:  python3 tools/css_usage.py     (run from the repo root; writes css_usage_report.md)

A rule is "live" on a page when at least one selector in its list has every
class it requires available on that page. A class is available on a page if:
  * the page's template (or a partial it renders) names it, OR
  * it is "dynamic": referenced from JS or build.rb but named in no template
    (state classes such as .open/.scrolled, JS-built markup)  -> every page, OR
  * it is written in markdown content (raw HTML class="...", kramdown
    {: .class} lists, or implied by front matter: layout / has_sidenotes)
    -> the templates that render that content directory.
Classes named nowhere at all (templates, JS, build.rb or markdown) are listed
as dead-code candidates.
Classes inside :not()/:is()/:where()/:has() and attribute selectors are ignored.
This over-counts rather than under-counts.
"""
import pathlib
import re
from collections import defaultdict

ROOT = pathlib.Path(__file__).resolve().parent.parent      # repo root (this file is in tools/)
SRC = ROOT / 'css' / 'src'
TEMPLATES = ROOT / '_templates'
PARTIALS = ROOT / '_partials'
JS_DIR = ROOT / 'javascript'
OUT = ROOT / 'css_usage_report.md'
SKIP_TEMPLATES = {'feed_atom', 'feed_rss', 'sitemap'}

# content directory -> templates that render its markdown
CONTENT_DIRS = {
    '_posts':    ['post'],
    '_drafts':   ['post'],
    '_journeys': ['journey'],
    '_notes':    ['note', 'notes'],
    '_pages':    ['page', 'bio', 'colophon', 'now'],
    '_books':    ['book', 'reading'],
    '_photos':   ['photo', 'gallery_highlights'],
}
DYNAMIC_PREFIXES = ('cat--',)     # generated per post from its topics

WORD = re.compile(r'[A-Za-z_][\w-]*')


def mask_comments(text):
    return re.sub(r'/\*.*?\*/', lambda m: re.sub(r'[^\n]', ' ', m.group()), text, flags=re.S)


# ── 1. rules per fragment ─────────────────────────────────────────────────────
def required_classes(selector):
    s = re.sub(r'\[[^\]]*\]', '', selector)
    for _ in range(3):                                       # strip :not(...) etc.
        s = re.sub(r':(?:not|is|where|has|matches)\([^()]*\)', '', s)
    return frozenset(re.findall(r'\.([A-Za-z_][\w-]*)', s))


rules = []          # dicts: frag, selectors(list of frozenset), text, size
for f in sorted(SRC.glob('*.css')):
    raw = f.read_text(encoding='utf-8')
    masked = mask_comments(raw)
    for m in re.finditer(r'([^{}]+)\{([^{}]*)\}', masked):
        prelude = m.group(1).strip()
        if prelude.startswith('@') or not prelude:
            continue
        sels = [x.strip() for x in prelude.split(',') if x.strip()]
        rules.append({
            'frag': f.stem,
            'sel_text': ' '.join(prelude.split()),
            'sels': [required_classes(x) for x in sels],
            'size': len(raw[m.start():m.end()].encode('utf-8')),
        })
frag_total = defaultdict(int)
for f in SRC.glob('*.css'):
    frag_total[f.stem] = len(f.read_bytes())
css_classes = set()
for r in rules:
    for s in r['sels']:
        css_classes |= s

# ── 2. templates ──────────────────────────────────────────────────────────────
ERB = re.compile(r'<%.*?%>', re.S)
CLASS_ATTR = re.compile(r'''class\s*=\s*(?:"([^"]*)"|'([^']*)')''', re.S)
STRING = re.compile(r'''"([^"\\]*)"|'([^'\\]*)\'''')
PARTIAL = re.compile(r'''partial\(\s*['"](\w+)['"]''')


def tokens_of(text):
    found = set()
    for m in CLASS_ATTR.finditer(text):
        val = m.group(1) if m.group(1) is not None else m.group(2)
        found.update(WORD.findall(ERB.sub(' ', val)))
        for erb in ERB.findall(val):
            for s in STRING.finditer(erb):
                found.update(WORD.findall(s.group(1) or s.group(2) or ''))
    for erb in ERB.findall(text):
        for s in STRING.finditer(erb):
            found.update(WORD.findall(s.group(1) or s.group(2) or ''))
    return found


def partial_text(name):
    p = PARTIALS / f'_{name}.html.erb'
    return p.read_text(encoding='utf-8') if p.exists() else ''


def resolve(text, seen=None):
    seen = set() if seen is None else seen
    toks = tokens_of(text)
    for name in PARTIAL.findall(text):
        if name in seen:
            continue
        seen.add(name)
        toks |= resolve(partial_text(name), seen)
    return toks


page_tokens = {}
for tpl in sorted(TEMPLATES.glob('*.html.erb')):
    name = tpl.name[:-len('.html.erb')]
    if name in SKIP_TEMPLATES:
        continue
    toks = resolve(tpl.read_text(encoding='utf-8'))
    page_tokens[name] = {t for t in toks if t in css_classes}
pages = sorted(page_tokens)
in_templates = set().union(*page_tokens.values())

# ── 2b. markdown content ──────────────────────────────────────────────────────
IAL = re.compile(r'\{:\s*([^}]*)\}')
HTML_CLASS = re.compile(r'''class\s*=\s*(?:"([^"]*)"|'([^']*)')''')
FM = re.compile(r'\A---\s*\n(.*?)\n---\s*\n', re.S)

md_classes = defaultdict(lambda: defaultdict(list))   # dir -> class -> [files]
md_stats = {}
for d in CONTENT_DIRS:
    base = ROOT / d
    files = sorted(base.rglob('*.md')) if base.exists() else []
    layouts, sidenotes = defaultdict(int), 0
    for f in files:
        text = f.read_text(encoding='utf-8', errors='replace')
        m = FM.match(text)
        front, body = (m.group(1), text[m.end():]) if m else ('', text)
        lm = re.search(r'^layout:\s*[\'"]?([\w-]+)', front, re.M)
        if lm:
            layouts[lm.group(1)] += 1
            md_classes[d]['layout--' + lm.group(1)].append(f.name)
        if re.search(r'^has_sidenotes:\s*true', front, re.M):
            sidenotes += 1
            md_classes[d]['has-sidenotes'].append(f.name)
        found = set()
        for hm in HTML_CLASS.finditer(body):
            found.update(WORD.findall(hm.group(1) if hm.group(1) is not None else hm.group(2)))
        for im in IAL.finditer(body):
            found.update(re.findall(r'\.([A-Za-z_][\w-]*)', im.group(1)))
        for c in found:
            md_classes[d][c].append(f.name)
    md_stats[d] = (len(files), dict(layouts), sidenotes)

md_pages = defaultdict(set)      # class -> templates that can show it via markdown
for d, cmap in md_classes.items():
    for c in cmap:
        md_pages[c].update(CONTENT_DIRS[d])

# ── 3. JS / build.rb ──────────────────────────────────────────────────────────
dynamic_src = defaultdict(set)      # class -> where referenced
for js in sorted(JS_DIR.glob('*.js')):
    for s in re.finditer(r'''(["'`])(.*?)\1''', js.read_text(encoding='utf-8'), re.S):
        for tok in WORD.findall(s.group(2)):
            if tok in css_classes:
                dynamic_src[tok].add(js.name)
if (ROOT / 'build.rb').exists():
    for s in re.finditer(r'''(["'])(.*?)\1''', (ROOT / 'build.rb').read_text(encoding='utf-8')):
        for tok in WORD.findall(s.group(2)):
            if tok in css_classes:
                dynamic_src[tok].add('build.rb')

dynamic = {c for c in dynamic_src if c not in in_templates}
dynamic |= {c for c in css_classes if c.startswith(DYNAMIC_PREFIXES)}
in_markdown = {c for c in css_classes if c in md_pages}
dead = css_classes - in_templates - dynamic - in_markdown


def available(cls, page):
    if cls in page_tokens[page]:
        return True
    if cls in dynamic:
        return True
    if cls in md_pages:
        return page in md_pages[cls]
    return False


def live(rule, page):
    return any(all(available(c, page) for c in s) for s in rule['sels'])


# ── 4. signatures ─────────────────────────────────────────────────────────────
for r in rules:
    r['pages'] = frozenset(p for p in pages if live(r, p))

n = len(pages)
page_bytes = {p: sum(r['size'] for r in rules if p in r['pages']) for p in pages}
global_bytes = sum(r['size'] for r in rules if len(r['pages']) == n)
total_rules = sum(r['size'] for r in rules)

L = ['# CSS usage report (rule level)', '',
     f'{len(rules)} rules, {total_rules:,} bytes of rule text; {n} page templates; '
     f'{global_bytes:,} bytes are live on every page.', '',
     '## Rule bytes live per template', '', '| template | live bytes | % of all |', '|---|---:|---:|']
for p in sorted(pages, key=lambda x: -page_bytes[x]):
    L.append(f'| {p} | {page_bytes[p]:,} | {100 * page_bytes[p] / total_rules:.0f}% |')

L += ['', '## Per fragment: which page sets its rules are live on', '',
      '(one line per distinct page set; "ALL" = every template; "NONE" = no template)', '']
for f in sorted(frag_total):
    fr = [r for r in rules if r['frag'] == f]
    by_sig = defaultdict(list)
    for r in fr:
        by_sig[r['pages']].append(r)
    L.append(f'### {f}  ({frag_total[f]:,} bytes)')
    for sig, rs in sorted(by_sig.items(), key=lambda kv: -sum(x['size'] for x in kv[1])):
        size = sum(x['size'] for x in rs)
        if len(sig) == n:
            who = 'ALL'
        elif not sig:
            who = 'NONE'
        elif len(sig) > 8:
            who = f'{len(sig)} pages, all except: ' + ', '.join(p for p in pages if p not in sig)
        else:
            who = ', '.join(sorted(sig))
        ex = '; '.join(x['sel_text'][:48] for x in rs[:3])
        L.append(f'- **{who}** - {size:,} B, {len(rs)} rules, e.g. `{ex}`')
    L.append('')

L += ['## Markdown content scanned', '', '| directory | files | layouts | has_sidenotes |', '|---|---:|---|---:|']
for d, (nf, lay, sn) in md_stats.items():
    L.append(f'| {d} | {nf} | ' + (', '.join(f'{k}: {v}' for k, v in sorted(lay.items())) or '-') + f' | {sn} |')
L += ['']

L += ['## Class sources', '',
      f'- named in templates: {len(in_templates & css_classes)}',
      f'- dynamic (JS/build.rb only, or cat--*): {len(dynamic)}',
      f'- found in markdown only: {len(in_markdown - in_templates - dynamic)}',
      f'- named nowhere (dead candidates): {len(dead)}', '']
L += ['### Found in markdown only (class: files using it)', '']
for c in sorted(in_markdown - in_templates - dynamic):
    files = sorted({fn for d in md_classes for fn in md_classes[d].get(c, [])})
    L.append(f'- `{c}`: {len(files)} file(s), e.g. ' + ', '.join(files[:2]))
L += ['', '### Dead candidates: in CSS, named nowhere', '']
by_frag = defaultdict(list)
for r in rules:
    for s in r['sels']:
        for c in s:
            if c in dead and c not in by_frag[r['frag']]:
                by_frag[r['frag']].append(c)
for fr in sorted(by_frag):
    L.append(f'- {fr}: ' + ', '.join(f'`{c}`' for c in sorted(by_frag[fr])))
L += ['', '### Dynamic classes', '', ', '.join(f'`{c}`' for c in sorted(dynamic)), '']

OUT.write_text('\n'.join(L) + '\n', encoding='utf-8')
print(f'Wrote {OUT.name}: {len(rules)} rules x {n} templates')
