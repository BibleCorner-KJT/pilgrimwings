# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Counts the planes in the air: asks adsb.lol and adsb.fi for one round piece of the world after the other, slowly,
as each allows, and counts every plane once. Pieces without any airport nearby are left out."""
import json, math, sys, threading, time, urllib.request

R = 463.0  # km, the largest circle the network answers for


def places():
    """Latitude and longitude of every airport in the app, wherever they stand in the record."""
    out = []
    for a in json.load(open('assets/airports.json')):
        out.append((float(a[5]), float(a[6])))
    return out


def km(a, b):
    p, q = math.radians(a[0]), math.radians(b[0])
    h = math.sin((q - p) / 2) ** 2 + math.cos(p) * math.cos(q) * math.sin(math.radians(b[1] - a[1]) / 2) ** 2
    return 12742 * math.asin(math.sqrt(h))


ports = places()
row = R * 1.5 / 111.2
cells = []
for j in range(-60, 61):
    lat = j * row
    if abs(lat) > 72:
        continue
    n = math.ceil(360 * 111.2 * math.cos(math.radians(lat)) / (R * 1.73))
    for i in range(n):
        c = (lat, (-180 + (i + (.5 if j % 2 else 0)) * 360 / n + 540) % 360 - 180)
        near = sum(1 for p in ports if abs(p[0] - c[0]) < 4.5 and km(p, c) < R)
        if near >= 2:
            cells.append(c)
# Two networks take turns, each at its own calm pace. A piece that fails goes back in the queue for the other one.
NETS = {'lol': 'https://api.adsb.lol/v2/lat/{:.3f}/lon/{:.3f}/dist/250',
        'fi': 'https://opendata.adsb.fi/api/v3/lat/{:.3f}/lon/{:.3f}/dist/250'}
seen, tries, errors, good = set(), {}, {}, {}
lock, start = threading.Lock(), time.time()
todo = list(cells)


def work(net):
    gap = 5.0 if net == 'lol' else 1.2
    while time.time() - start < 1500:
        with lock:
            c = next((x for x in todo if tries.get(x, (0, ''))[1] != net), todo[0] if todo else None)
            if c is None:
                return
            todo.remove(c)
        t = time.time()
        try:
            q = urllib.request.Request(NETS[net].format(*c), headers={'User-Agent': 'SafeTravels count (+https://knowingjesus.today)'})
            j = json.load(urllib.request.urlopen(q, timeout=20))
            with lock:
                good[net] = good.get(net, 0) + 1
                for a in j.get('ac') or j.get('aircraft') or []:
                    if a.get('alt_baro') != 'ground' and (a.get('seen_pos') or 0) < 90:
                        seen.add(a['hex'])
        except Exception as e:
            code = f"{net} {getattr(e, 'code', type(e).__name__)}"
            with lock:
                errors[code] = errors.get(code, 0) + 1
                n = tries.get(c, (0, ''))[0] + 1
                tries[c] = (n, net)
                if n < 6:
                    todo.append(c)
            if code.endswith('429'):
                time.sleep(20 if net == 'lol' else 2)
        time.sleep(max(0, gap - (time.time() - t)))
    print(net, 'pace', round(gap, 1))


ts = [threading.Thread(target=work, args=(n,)) for n in NETS]
[t.start() for t in ts]
[t.join() for t in ts]
failed = len(cells) - sum(good.values())
print(good, errors, round(time.time() - start), 's')
print(len(cells), 'pieces,', failed, 'failed,', len(seen), 'planes')
if failed > len(cells) * .1 or len(seen) < 1000:
    sys.exit('Not a good count: the old number stays.')
old = json.load(open(sys.argv[1]))
day = old.get('day') or [0] * 12
h = time.gmtime().tm_hour // 2
# The same time of day, smoothed over some days.
day[h] = len(seen) if not day[h] else round(day[h] * .6 + len(seen) * .4)
json.dump({'planes': len(seen), 'at': int(time.time()), 'day': day, 'source': 'adsb.lol contributors (ODbL) and adsb.fi'}, open(sys.argv[2], 'w'))
