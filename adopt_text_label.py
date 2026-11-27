#!/usr/bin/env python3
"""adopt_text_label.py — ONE-OFF. Move label styling from component rules onto
the .text-label utility in the markup.

For each rule in css/src that sets the three label declarations
(font-size: var(--label-X), letter-spacing: var(--label-X-tracking),
text-transform: uppercase) and whose selectors are all plain classes
(.foo, .foo, ...), it
  * adds  text-label  (plus  text-label--sm / --lg  for the small and large
    steps) to every  class="..."  that contains the class, in _templates,
    _partials and javascript, and
  * deletes the three declarations from the rule.

A rule is left alone (and reported) unless EVERY use of its classes can be
converted safely, i.e. when a class:
  * is not in any template, partial or script (nothing to add the class to),
  * also appears in build.rb, _data, markdown content or extract.rb (generated
    elsewhere, so the markup can't be edited here),
  * appears in a script or ERB code other than as  class="..."  or as a
    .selector  (for example classList.add('x')),
  * or is in a selector that isn't a plain class (descendant selectors such as
    ".main-nav a", pseudo-elements, markdown elements).

Usage:
    python3 adopt_text_label.py --dry     # print every change, write nothing
    python3 adopt_text_label.py           # apply
Delete this script once the result is committed.
"""
import pathlib
import re
import sys
from collections import defaultdict

ROOT = pathlib.Path(__file__).resolve().parent
DRY = '--dry' in sys.argv

CSS_FILES = sorted((ROOT / 'css' / 'src').glob('*.css'))
MARKUP_FILES = (sorted((ROOT / '_templates').glob('*.erb'))
                + sorted((ROOT / '_partials').glob('*.erb'))
                + sorted((ROOT / 'javascript').glob('*.js')))
OTHER_FILES = ([ROOT / 'build.rb', ROOT / 'extract.rb', ROOT / 'taxonomy.rb']
               + sorted((ROOT / '_data').rglob('*.y*ml'))
               + [p for d in ('_posts', '_drafts', '_journeys', '_notes', '_pages', '_books', '_photos')
                  for p in sorted((ROOT / d).rglob('*.md'))])

ERB = re.compile(r'<%.*?%>', re.S)
CLASS_ATTR = re.compile(r'''(class\s*=\s*)(["'])(.*?)\2''', re.S)
SIMPLE = re.compile(r'\.([A-Za-z_][\w-]*)')
RULE = re.compile(r'([^{}]+)\{([^{}]*)\}')
FONT = re.compile(r'font-size\s*:\s*var\(--label-(sm|md|lg)\)\s*;')
TRACK = re.compile(r'letter-spacing\s*:\s*var\(--label-(sm|md|lg)-tracking\)\s*;')
UPPER = re.compile(r'text-transform\s*:\s*uppercase\s*;')
STRIP = re.compile(r'(?m)^[ \t]*(?:font-size: var\(--label-(?:sm|md|lg)\)|'
                   r'letter-spacing: var\(--label-(?:sm|md|lg)-tracking\)|'
                   r'text-transform: uppercase);[ \t]*\n?')


def mask_comments(text):
    return re.sub(r'/\*.*?\*/', lambda m: re.sub(r'[^\n]', ' ', m.group()), text, flags=re.S)


def token_re(cls):
    return re.compile(r'(?<![\w-])' + re.escape(cls) + r'(?![\w-])')


# ── 1. candidate rules ────────────────────────────────────────────────────────
candidates = []          # (css path, body span, classes, step)
skipped = []             # (where, selector, reason)
for path in CSS_FILES:
    text = path.read_text(encoding='utf-8')
    masked = mask_comments(text)
    for m in RULE.finditer(masked):
        body = m.group(2)
        f, t, u = FONT.search(body), TRACK.search(body), UPPER.search(body)
        if not (f and u):
            continue
        sel = ' '.join(m.group(1).split())
        parts = [p.strip() for p in sel.split(',')]
        if any(p.startswith('.text-label') for p in parts):
            continue                                       # the utility itself
        if not all(re.fullmatch(r'\.[A-Za-z_][\w-]*', p) for p in parts):
            skipped.append((path.stem, sel, 'not a plain class selector'))
            continue
        if t and t.group(1) != f.group(1):
            skipped.append((path.stem, sel, 'size and tracking steps differ'))
            continue
        candidates.append((path, (m.start(2), m.end(2)), [p[1:] for p in parts], f.group(1)))

# ── 2. where each class is used ───────────────────────────────────────────────
file_text = {p: p.read_text(encoding='utf-8') for p in MARKUP_FILES}
other_text = {p: p.read_text(encoding='utf-8', errors='replace') for p in OTHER_FILES if p.exists()}


def analyse(cls):
    """Return (n_attr, reason_unsafe or None)."""
    rx = token_re(cls)
    n_attr = 0
    for p, text in file_text.items():
        erb_spans = [(m.start(), m.end()) for m in ERB.finditer(text)]
        attr_spans = [(m.start(3), m.end(3)) for m in CLASS_ATTR.finditer(text)]
        for m in rx.finditer(text):
            pos = m.start()
            in_erb = any(a <= pos < b for a, b in erb_spans)
            in_attr = any(a <= pos < b for a, b in attr_spans)
            if in_attr and not in_erb:
                n_attr += 1
            elif pos > 0 and text[pos - 1] == '.':
                continue                                   # a .selector in script
            else:
                return n_attr, f'used outside class="..." in {p.name}'
    for p, text in other_text.items():
        if rx.search(text):
            return n_attr, f'also appears in {p.name}'
    if n_attr == 0:
        return n_attr, 'not found in any template, partial or script'
    return n_attr, None


safe = {}
for _p, _span, classes, _step in candidates:
    for c in classes:
        if c not in safe:
            safe[c] = analyse(c)

convert = []             # (css path, span, classes, step)
for path, span, classes, step in candidates:
    bad = [(c, safe[c][1]) for c in classes if safe[c][1]]
    if bad:
        skipped.append((path.stem, ', '.join('.' + c for c in classes), bad[0][1]))
    else:
        convert.append((path, span, classes, step))

# a class that appears in more than one converted rule with different steps is unsafe
steps = defaultdict(set)
for _p, _s, classes, step in convert:
    for c in classes:
        steps[c].add(step)
conflict = {c for c, s in steps.items() if len(s) > 1}
if conflict:
    convert = [r for r in convert if not (set(r[2]) & conflict)]
    for c in sorted(conflict):
        skipped.append(('(several)', '.' + c, 'different steps in different rules'))

class_step = {}
for _p, _s, classes, step in convert:
    for c in classes:
        class_step[c] = step

# ── 3. edit the markup ────────────────────────────────────────────────────────
USE = {'sm': ' text-label text-label--sm', 'md': ' text-label', 'lg': ' text-label text-label--lg'}
markup_edits = defaultdict(int)
new_text = {}
for p, text in file_text.items():
    erb_spans = [(m.start(), m.end()) for m in ERB.finditer(text)]
    out, last, changed = [], 0, 0
    for m in CLASS_ATTR.finditer(text):
        val_start, val = m.start(3), m.group(3)
        if 'text-label' in val:
            continue
        hits = []
        for c, step in class_step.items():
            for tm in token_re(c).finditer(val):
                pos = val_start + tm.start()
                if not any(a <= pos < b for a, b in erb_spans):
                    hits.append((tm.end(), step, c))
                    break
        if not hits:
            continue
        hits.sort()
        end, step, _c = hits[0]
        if len({h[1] for h in hits}) > 1:
            print(f'  note: {p.name}: {[h[2] for h in hits]} on one element use different steps; used {step}')
        out.append(text[last:val_start + end])
        out.append(USE[step])
        last = val_start + end
        changed += 1
    if changed:
        out.append(text[last:])
        new_text[p] = ''.join(out)
        markup_edits[p.name] = changed

# ── 4. edit the CSS ───────────────────────────────────────────────────────────
css_new = {}
by_file = defaultdict(list)
for path, span, classes, step in convert:
    by_file[path].append((span, classes, step))
for path, rules in by_file.items():
    text = path.read_text(encoding='utf-8')
    for (a, b), classes, step in sorted(rules, reverse=True):
        body = STRIP.sub('', text[a:b])
        text = text[:a] + body + text[b:]
    css_new[path] = text

# ── 5. report and write ───────────────────────────────────────────────────────
print('Converted rules:')
for path, _span, classes, step in convert:
    print(f'  {path.stem:24} {step}  ' + ', '.join('.' + c for c in classes))
print(f'\nMarkup elements updated ({sum(markup_edits.values())}):')
for name, n in sorted(markup_edits.items()):
    print(f'  {name:32} {n}')
print('\nLeft alone:')
for where, sel, why in skipped:
    print(f'  {where:24} {sel[:60]:60} [{why}]')

if not DRY:
    for p, t in new_text.items():
        p.write_text(t, encoding='utf-8')
    for p, t in css_new.items():
        p.write_text(t, encoding='utf-8')
    print(f'\nWrote {len(new_text)} markup files and {len(css_new)} css files.')
else:
    print('\n(dry run, nothing written)')
