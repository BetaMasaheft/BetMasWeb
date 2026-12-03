#!/usr/bin/env python3
"""Stratified id sample for catalog:record-label timing.

Static scan of the expanded corpus, the institutions list and the raw
Institutions TEI on disk. Writes sample.xml (ids grouped by class) and prints
population counts per class (used to extrapolate per-class ms/id to a full bake).

Usage: sample_ids.py WORKSPACE OUT.xml [PER_CLASS]
"""
import random
import re
import sys
from collections import defaultdict
from pathlib import Path

ws = Path(sys.argv[1])
out = Path(sys.argv[2])
per_class = int(sys.argv[3]) if len(sys.argv) > 3 else 50

ROOT = re.compile(r'<TEI\b[^>]*>', re.S)
ATTR = re.compile(r'\b(type|xml:id)="([^"]*)"')
REPO = re.compile(r'<repository\b[^>]*\bref="([^"]*)"')
SETTLEMENT = re.compile(r'<settlement\b([^>]*)>', re.S)
REF = re.compile(r'\bref="([^"]*)"')


def head_attrs(path):
    with open(path, encoding='utf-8', errors='replace') as fh:
        m = ROOT.search(fh.read(4096))
    return dict(ATTR.findall(m.group(0))) if m else {}


listed = set(re.findall(r'<item\s+xml:id="([^"]+)"',
                        (ws / 'BetMas/db/apps/lists/institutions.xml').read_text(encoding='utf-8')))

ins_settlement = {}
for p in (ws / 'Institutions').rglob('*.xml'):
    text = p.read_text(encoding='utf-8', errors='replace')
    attrs = head_attrs(p)
    if attrs.get('type') != 'ins':
        continue
    m = SETTLEMENT.search(text)
    if not m:
        shape = 'none'
    else:
        ref = REF.search(m.group(1))
        if not ref:
            shape = 'text'
        elif ref.group(1).startswith('wd:'):
            shape = 'wd'
        elif ref.group(1).startswith('LOC'):
            shape = 'loc'
        else:
            shape = 'other'
    ins_settlement[attrs['xml:id']] = shape

classes = defaultdict(list)
for p in (ws / 'expanded').rglob('*.xml'):
    rel = p.relative_to(ws / 'expanded').parts[0]
    if rel in ('build', 'test', 'scripts', 'config'):
        continue
    attrs = head_attrs(p)
    if 'xml:id' not in attrs or 'type' not in attrs:
        continue
    rid, rtype = attrs['xml:id'], attrs['type']
    if rtype == 'mss':
        m = REPO.search(p.read_text(encoding='utf-8', errors='replace'))
        repo = re.sub(r'^https?://betamasaheft\.eu/', '', m.group(1)).strip() if m else ''
        shape = ins_settlement.get(repo)
        if not repo:
            cls = 'mss_norepo'
        elif shape in ('wd', 'loc'):
            cls = 'mss_' + shape
        elif repo in listed:
            cls = 'mss_inlist_text'
        elif shape is not None:
            cls = 'mss_instei'
        else:
            cls = 'mss_unresolved'
    else:
        cls = rtype
    classes[cls].append(rid)

random.seed(20261203)
print('class\tpopulation\tsampled')
total = 0
with open(out, 'w', encoding='utf-8') as fh:
    fh.write('<sample>\n')
    for cls in sorted(classes):
        ids = sorted(classes[cls])
        pick = random.sample(ids, min(per_class, len(ids)))
        total += len(ids)
        print(f'{cls}\t{len(ids)}\t{len(pick)}')
        for rid in pick:
            fh.write(f'  <id class="{cls}">{rid}</id>\n')
    fh.write('</sample>\n')
print(f'total\t{total}')
