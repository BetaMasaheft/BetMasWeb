#!/usr/bin/env python3
"""Summarize record-label-timing.xq runs and diff labels between variants.

Usage:
  summarize.py times RUN.out...             per-class ms/id for each run
  summarize.py mean PRIMES RUN.out...       mean/median ms/id after dropping PRIMES runs
  summarize.py labels RUN.out               dump "class<TAB>id<TAB>label" lines
"""
import re
import statistics
import sys
import xml.etree.ElementTree as ET


def run(path):
    text = open(path, encoding='utf-8').read()
    m = re.search(r'<run>.*?</run>', text, re.S)
    if not m:
        sys.exit(f'no <run> in {path}')
    return ET.fromstring(m.group(0))


def per_class(root):
    return {c.get('name'): (float(c.get('ms')), int(c.get('n'))) for c in root.findall('class')}


cmd, *args = sys.argv[1:]
if cmd == 'times':
    for p in args:
        pc = per_class(run(p))
        print(p, ' '.join(f'{k}={v[0] / v[1]:.2f}' for k, v in pc.items()))
elif cmd == 'mean':
    primes, paths = int(args[0]), args[1:]
    runs = [per_class(run(p)) for p in paths[primes:]]
    roots = [run(p) for p in paths[primes:]]
    print('class\tn\tmean_ms_per_id\tmedian_id_ms\tp90_id_ms\truns')
    for k in runs[0]:
        vals = [r[k][0] / r[k][1] for r in runs]
        ids = sorted(float(l.get('ms', 'nan')) for root in roots
                     for c in root.findall('class') if c.get('name') == k for l in c.findall('l'))
        p90 = ids[int(0.9 * (len(ids) - 1))]
        print(f'{k}\t{runs[0][k][1]}\t{statistics.mean(vals):.2f}\t{statistics.median(ids):.1f}\t{p90:.1f}\t{len(vals)}')
    tot = [sum(v[0] for v in r.values()) / sum(v[1] for v in r.values()) for r in runs]
    print(f'ALL\t{sum(v[1] for v in runs[0].values())}\t{statistics.mean(tot):.2f}\t\t\t{len(tot)}')
elif cmd == 'labels':
    for c in run(args[0]).findall('class'):
        for l in c.findall('l'):
            print(f"{c.get('name')}\t{l.get('id')}\t{l.text or ''}")
