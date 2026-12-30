#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""The Orthodox church directory of Knowing Jesus Today, cut into squares of 5
degrees for the app. The data comes from OpenStreetMap (ODbL). Mail addresses
and names of persons are left out.

    churches.py <churches.json> <assets/church>
"""
import collections, gzip, json, math, os, sys

src, out = sys.argv[1:3]
JUR = ['other', 'greek', 'antiochian', 'oca', 'russian', 'serbian', 'romanian', 'bulgarian', 'ukrainian', 'carpatho', 'georgian', 'albanian',
       'jerusalem', 'alexandria', 'constantinople', 'cyprus', 'polish', 'czech', 'rus-africa']
cells = collections.defaultdict(list)
for r in json.load(open(src)):
    name = '' if r[1] == 'Orthodox church' else str(r[1]).strip()
    en = str(r[14] or '').strip()
    row = [round(r[9], 5), round(r[10], 5), r[2], JUR.index(r[3]) if r[3] in JUR else 0, name, r[8], str(r[4] or ''), str(r[5] or ''),
           str(r[13] or ''), str(r[11] or ''), str(r[12] or ''), '' if en == name else en]
    while row[-1] == '':
        row.pop()
    cells[f'{math.floor(r[9] / 5)}_{math.floor(r[10] / 5)}'].append(row)
os.makedirs(out, exist_ok=True)
for f in os.listdir(out):
    os.remove(os.path.join(out, f))
n = 0
for k, l in cells.items():
    b = gzip.compress(json.dumps(sorted(l, key=lambda r: r[:2]), ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0)
    open(os.path.join(out, k + '.gz'), 'wb').write(b)
    n += len(b)
json.dump(sorted(cells), open(os.path.join(out, 'index.json'), 'w'), separators=(',', ':'))
print(len(cells), 'squares', n, 'bytes; largest', max(map(len, cells.values())))
