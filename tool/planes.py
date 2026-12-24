"""Counts the planes in the air: asks adsb.lol for one round piece of the world after the other, one question a
second, and counts every plane once. Pieces without any airport nearby are left out."""
import json, math, sys, time, urllib.request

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
seen, failed = set(), 0
for lat, lon in cells:
    t = time.time()
    try:
        u = f'https://api.adsb.lol/v2/lat/{lat:.3f}/lon/{lon:.3f}/dist/250'
        q = urllib.request.Request(u, headers={'User-Agent': 'SafeTravels count (+https://knowingjesus.today)'})
        for a in json.load(urllib.request.urlopen(q, timeout=20)).get('ac') or []:
            if a.get('alt_baro') != 'ground' and a.get('seen_pos', 0) < 90:
                seen.add(a['hex'])
    except Exception:
        failed += 1
    time.sleep(max(0, 1.05 - (time.time() - t)))
print(len(cells), 'pieces,', failed, 'failed,', len(seen), 'planes')
if failed > len(cells) * .1 or len(seen) < 1000:
    sys.exit('Not a good count: the old number stays.')
old = json.load(open(sys.argv[1]))
day = old.get('day') or [0] * 12
h = time.gmtime().tm_hour // 2
# The same time of day, smoothed over some days.
day[h] = len(seen) if not day[h] else round(day[h] * .6 + len(seen) * .4)
json.dump({'planes': len(seen), 'at': int(time.time()), 'day': day, 'source': 'adsb.lol contributors, ODbL'}, open(sys.argv[2], 'w'))
