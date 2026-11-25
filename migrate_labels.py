#!/usr/bin/env python3
"""migrate_labels.py — ONE-OFF. Snap the uppercase, letter-spaced "label" rules
in css/src/*.css onto three shared steps (sm / md / lg).

For every rule that has `text-transform: uppercase` and a rem font-size
between 0.55rem and 0.81rem it rewrites:

    font-size:       Xrem  ->  var(--label-sm | --label-md | --label-lg)
    letter-spacing:  Yem   ->  var(--label-<step>-tracking)

Steps (the values themselves live in css/src/00-tokens.css):
    sm  <= 0.685rem      md  <= 0.75rem      lg  <= 0.81rem
Rules with a larger font-size (0.85rem and up) are not labels and are left
alone, as is any rule without a rem font-size. Prints every change.

Usage:
    python3 migrate_labels.py --dry     # only print what would change
    python3 migrate_labels.py           # rewrite files in css/src/
Delete this script once the result is committed.
"""
import pathlib
import re
import sys

SRC = pathlib.Path(__file__).resolve().parent / 'css' / 'src'
DRY = '--dry' in sys.argv

RULE = re.compile(r'([^{}]+)\{([^{}]*)\}')
UPPER = re.compile(r'text-transform\s*:\s*uppercase')
SIZE = re.compile(r'font-size\s*:\s*([\d.]+)rem')
TRACK = re.compile(r'letter-spacing\s*:\s*[\d.]+em')


def step_for(rem):
    if rem <= 0.685:
        return 'sm'
    if rem <= 0.75:
        return 'md'
    if rem <= 0.81:
        return 'lg'
    return None


def mask_comments(text):
    # Same length as the original so offsets line up; newlines are kept.
    return re.sub(r'/\*.*?\*/', lambda m: re.sub(r'[^\n]', ' ', m.group()), text, flags=re.S)


changed_files = 0
changed_rules = 0
skipped = []

for path in sorted(SRC.glob('*.css')):
    text = path.read_text(encoding='utf-8')
    masked = mask_comments(text)
    edits = []
    for m in RULE.finditer(masked):
        body = m.group(2)
        if not UPPER.search(body):
            continue
        selector = ' '.join(m.group(1).split())[-70:]
        size = SIZE.search(body)
        if not size:
            skipped.append((path.name, selector, 'no rem font-size'))
            continue
        step = step_for(float(size.group(1)))
        if step is None:
            skipped.append((path.name, selector, f'font-size {size.group(1)}rem is not a label'))
            continue
        new_body = SIZE.sub(f'font-size: var(--label-{step})', body, count=1)
        track = TRACK.search(new_body)
        had_track = bool(track)
        if track:
            new_body = TRACK.sub(f'letter-spacing: var(--label-{step}-tracking)', new_body, count=1)
        edits.append((m.start(2), m.end(2), new_body))
        old_t = TRACK.search(body).group(0).split(':')[1].strip() if TRACK.search(body) else '-'
        print(f'{path.name:28} {step}  {size.group(1)}rem / {old_t:7}  {selector}'
              + ('' if had_track else '   (no letter-spacing: size only)'))
    if not edits:
        continue
    for start, end, new_body in reversed(edits):
        text = text[:start] + new_body + text[end:]
    changed_files += 1
    changed_rules += len(edits)
    if not DRY:
        path.write_text(text, encoding='utf-8')

print()
print(f'{changed_rules} rules in {changed_files} files' + (' (dry run, nothing written)' if DRY else ' rewritten'))
if skipped:
    print('\nLeft alone:')
    for name, sel, why in skipped:
        print(f'  {name:28} {sel}  [{why}]')
