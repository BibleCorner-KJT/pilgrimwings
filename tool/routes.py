#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Packs the public list of flight routes (Virtual Radar Server's standing data) into assets/routes.bin.

routes.py <folder of a fresh copy of github.com/vradarserver/standing-data>
The old list stays when the new one is more than a tenth smaller.
"""
import collections, csv, datetime, glob, json, pathlib, re, struct, sys

A = pathlib.Path(__file__).resolve().parent.parent / 'assets'
known = {a[0] for a in json.loads((A / 'airports.json').read_text())}
idx, codes, pool, flat, by = {}, [], {}, [], collections.defaultdict(dict)


def ix(c):
    if c not in idx:
        idx[c] = len(codes)
        codes.append(c)
    return idx[c]


for f in sorted(glob.glob(sys.argv[1] + '/routes/schema-01/**/*.csv', recursive=True)):
    for r in csv.DictReader(open(f, encoding='utf-8-sig')):
        cs = r['Callsign'].strip()
        st = [s for s in r['AirportCodes'].split('-') if s in known]
        # The same airport twice in a row is a slip in the list, not a flight.
        st = [s for i, s in enumerate(st) if i == 0 or s != st[i - 1]]
        if not re.fullmatch('[A-Z]{3}[A-Z0-9]{1,5}', cs) or len(st) < 2:
            continue
        k = tuple(st)
        if k not in pool:
            pool[k] = len(flat)
            v = [ix(s) for s in st]
            v[-1] |= 0x8000
            flat += v
        by[cs[:3]][cs[3:].ljust(5)] = pool[k]
assert len(codes) < 0x8000 and len(flat) < 1 << 24
b = bytearray(struct.pack('<III', len(codes), len(flat), len(by)))
for c in codes:
    b += c.ljust(4).encode()
b += struct.pack(f'<{len(flat)}H', *flat)
n = 0
for p in sorted(by):
    b += p.encode() + b' ' + struct.pack('<II', n, len(by[p]))
    n += len(by[p])
for p in sorted(by):
    for s in sorted(by[p]):
        b += s.encode() + by[p][s].to_bytes(3, 'little')
out = A / 'routes.bin'
if len(b) < .9 * out.stat().st_size:
    sys.exit(f'Only {n} flights came in: the old list stays.')
out.write_bytes(b)
(A / 'routes.json').write_text(json.dumps({'date': str(datetime.date.today()), 'flights': n, 'routes': len(pool)}))
print(n, 'flights,', len(pool), 'routes')
