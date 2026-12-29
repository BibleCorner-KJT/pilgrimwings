#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Metro and city train lines for assets/metro, from OpenStreetMap (ODbL).

One question to the Overpass service for each city: the lines, the stations in
their order, and every train that stops at the airport. A city whose new data
is much smaller than what is there keeps the old file.
"""
import collections, datetime, json, math, pathlib, re, sys, time, urllib.parse, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'assets/metro'
UA = {'User-Agent': 'PilgrimWings (+https://knowingjesus.today)'}
SERVERS = ['https://overpass.private.coffee/api/interpreter', 'https://overpass-api.de/api/interpreter']
# Name, country, middle, half the size in km, airports, and buses that go to an airport without trains.
CITIES = [c.split('|') for c in '''Montreal|CA|45.53|-73.65|22|YUL|747
Toronto|CA|43.70|-79.42|28|YYZ YTZ|
Vancouver|CA|49.24|-123.00|26|YVR|
Ottawa|CA|45.38|-75.68|20|YOW|
Calgary|CA|51.05|-114.07|20|YYC|300
Edmonton|CA|53.50|-113.50|22|YEG|747
London|GB|51.50|-0.12|34|LHR LGW LCY STN LTN|
Glasgow|GB|55.86|-4.27|12|GLA|500
Newcastle|GB|54.98|-1.60|18|NCL|
Manchester|GB|53.47|-2.25|18|MAN|
Dublin|IE|53.33|-6.27|18|DUB|
Paris|FR|48.86|2.35|32|CDG ORY|
Lyon|FR|45.75|4.87|18|LYS|
Marseille|FR|43.30|5.40|18|MRS|
Toulouse|FR|43.60|1.43|14|TLS|
Lille|FR|50.64|3.08|14|LIL|
Madrid|ES|40.42|-3.69|24|MAD|
Barcelona|ES|41.40|2.14|20|BCN|
Valencia|ES|39.47|-0.40|20|VLC|
Bilbao|ES|43.30|-2.95|18|BIO|A3247
Seville|ES|37.37|-5.97|14|SVQ|EA
Malaga|ES|36.70|-4.47|16|AGP|
Lisbon|PT|38.75|-9.17|18|LIS|
Porto|PT|41.17|-8.62|18|OPO|
Rome|IT|41.88|12.45|26|FCO CIA|
Milan|IT|45.48|9.17|26|MXP LIN BGY|
Naples|IT|40.86|14.25|18|NAP|
Turin|IT|45.07|7.65|14|TRN|
Catania|IT|37.51|15.08|10|CTA|
Berlin|DE|52.51|13.40|28|BER|
Hamburg|DE|53.57|10.02|24|HAM|
Munich|DE|48.15|11.60|28|MUC|
Frankfurt|DE|50.11|8.65|24|FRA|
Cologne|DE|50.90|7.02|22|CGN DUS|
Nuremberg|DE|49.45|11.07|12|NUE|
Stuttgart|DE|48.76|9.18|20|STR|
Vienna|AT|48.20|16.38|22|VIE|
Zurich|CH|47.39|8.54|16|ZRH|
Geneva|CH|46.20|6.13|14|GVA|
Brussels|BE|50.85|4.36|16|BRU|
Amsterdam|NL|52.35|4.88|18|AMS|
Rotterdam|NL|51.92|4.45|20|RTM|33
Copenhagen|DK|55.67|12.50|22|CPH|
Stockholm|SE|59.33|18.02|26|ARN BMA|
Oslo|NO|59.92|10.77|18|OSL|
Helsinki|FI|60.21|24.92|22|HEL|
Warsaw|PL|52.23|21.00|18|WAW|
Prague|CZ|50.08|14.43|16|PRG|59
Budapest|HU|47.49|19.08|16|BUD|100E
Bucharest|RO|44.44|26.09|16|OTP|
Sofia|BG|42.68|23.33|14|SOF|
Belgrade|RS|44.80|20.45|16|BEG|A1
Athens|GR|37.98|23.75|24|ATH|
Thessaloniki|GR|40.62|22.95|10|SKG|01X
Istanbul|TR|41.03|28.95|36|IST SAW|
Ankara|TR|39.93|32.80|22|ESB|442
Izmir|TR|38.42|27.14|30|ADB|
Moscow|RU|55.75|37.62|32|SVO DME VKO|
Saint Petersburg|RU|59.94|30.32|18|LED|39
Tbilisi|GE|41.73|44.78|14|TBS|337
Yerevan|AM|40.18|44.50|10|EVN|201
Baku|AZ|40.41|49.87|16|GYD|H1
Tokyo|JP|35.69|139.73|30|HND NRT|
Osaka|JP|34.68|135.48|30|KIX ITM UKB|
Kyoto|JP|35.00|135.76|12|KIX|
Nagoya|JP|35.15|136.92|20|NGO|
Sapporo|JP|43.06|141.35|14|CTS|
Fukuoka|JP|33.59|130.40|14|FUK|
Sendai|JP|38.26|140.88|14|SDJ|
Seoul|KR|37.53|126.95|36|ICN GMP|
Busan|KR|35.17|129.03|22|PUS|
Daegu|KR|35.87|128.60|18|TAE|
Beijing|CN|39.92|116.39|38|PEK PKX|
Shanghai|CN|31.20|121.47|38|PVG SHA|
Guangzhou|CN|23.12|113.30|36|CAN|
Shenzhen|CN|22.60|114.03|32|SZX|
Hong Kong|HK|22.35|114.12|26|HKG|
Macau|MO|22.16|113.56|6|MFM|
Chengdu|CN|30.64|104.07|36|CTU TFU|
Chongqing|CN|29.56|106.53|32|CKG|
Wuhan|CN|30.58|114.30|32|WUH|
Xi'an|CN|34.27|108.95|32|XIY|
Hangzhou|CN|30.27|120.17|36|HGH|
Nanjing|CN|32.03|118.78|36|NKG|
Tianjin|CN|39.10|117.25|32|TSN|
Taipei|TW|25.05|121.47|26|TPE TSA|
Kaohsiung|TW|22.66|120.32|18|KHH|
Taichung|TW|24.15|120.66|10|RMQ|
Singapore|SG|1.34|103.84|22|SIN|
Kuala Lumpur|MY|3.12|101.67|26|KUL SZB|
Bangkok|TH|13.78|100.55|28|BKK DMK|
Manila|PH|14.60|121.02|18|MNL|
Jakarta|ID|-6.22|106.83|24|CGK HLP|
Hanoi|VN|21.02|105.80|14|HAN|86
Ho Chi Minh City|VN|10.80|106.72|14|SGN|109
Doha|QA|25.32|51.50|24|DOH|
Dubai|AE|25.17|55.27|34|DXB DWC|
Quito|EC|-0.20|-78.50|18|UIO|'''.split('\n')]
airports = {a[1]: a for a in json.load(open(ROOT / 'assets/airports.json')) if a[1]}


def ask(q):
    for go in range(6):
        try:
            r = urllib.request.Request(SERVERS[(go + 1) % 2], headers=UA, data=urllib.parse.urlencode({'data': q}).encode())
            j = json.loads(urllib.request.urlopen(r, timeout=240).read())
            if j.get('elements') and 'remark' not in j:
                return j['elements']
            print('  ', str(j.get('remark'))[:100], flush=True)
        except Exception as x:
            print('  ', repr(x)[:100], flush=True)
        time.sleep(12 + 15 * go)
    return None


def km(a, b):
    c = math.cos(math.radians(a[0]))
    return math.hypot((a[0] - b[0]) * 111.2, (a[1] - b[1]) * 111.2 * c)


def bare(s):
    s = re.sub(r'\(.*?\)', '', s.lower())
    s = re.sub(r'\b(metro|station|subway|métro|estación|u-bahn|s-bahn|bahnhof|gare|stop)\b', '', s)
    return re.sub(r'[\W_]+', '', s) or re.sub(r'\s+', '', s)


NAMED = {'red': '#d8222a', 'blue': '#1f5fc4', 'green': '#1f9a4a', 'yellow': '#f2c500', 'orange': '#f08300', 'purple': '#7a2f8f', 'brown': '#7b4a24',
         'black': '#222222', 'white': '#dddddd', 'grey': '#888888', 'gray': '#888888', 'cyan': '#00a9ce', 'lime': '#8fc31f', 'violet': '#7a2f8f'}
latin = lambda s: bool(s) and all(ord(ch) < 0x250 or 0x1e00 <= ord(ch) < 0x2070 for ch in s)


def city(name, cc, la, lo, half, ports, bus):
    la, lo, half = float(la), float(lo), float(half)
    dy, dx = half / 111.2, half / 111.2 / math.cos(math.radians(la))
    box = f'{la - dy:.3f},{lo - dx:.3f},{la + dy:.3f},{lo + dx:.3f}'
    ports = [p for p in ports.split() if p in airports]
    by = ''.join(f'node(around:2200,{airports[p][5]},{airports[p][6]})["railway"~"^(station|halt|stop|tram_stop)$"];'
                 f'node(around:2200,{airports[p][5]},{airports[p][6]})["public_transport"="stop_position"]["bus"!="yes"];' for p in ports)
    q = (f'[out:json][timeout:200][maxsize:700000000];'
         f'(rel({box})["type"="route"]["route"~"^(subway|light_rail|monorail)$"];'
         f'rel({box})["type"="route"]["route"="train"]["service"="commuter"];'
         f'rel({box})["type"="route"]["route"="train"]["ref"~"^(S ?[0-9]+|RER ?[A-E]|C-?[0-9]+)"];'
         f'rel({box})["type"="route"]["route"="train"]["network"~"RER|S-Bahn|MTR|Yamanote|Overground|Elizabeth"];'
         + (f'rel({box})["type"="route"]["route"~"^(bus|trolleybus)$"]["ref"="{bus}"];' if bus else '') +
         f')->.a;({by})->.p;rel(bn.p)["type"="route"]["route"~"^(train|subway|light_rail|monorail|tram)$"]->.b;'
         f'(.a;.b;)->.r;.r out body;node(r.r);out body qt;way(r.r:"platform");out center tags qt;'
         f'nwr({box})["railway"~"^(station|halt)$"];out center tags qt;')
    e = ask(q)
    if not e:
        return None
    nodes, rels, halts = {}, {}, []
    for x in e:
        if x['type'] == 'relation' and 'members' in x and x.get('tags', {}).get('type') == 'route':
            rels[x['id']] = x
            continue
        p = x.get('center') or x
        if 'lat' not in p:
            continue
        t = x.get('tags', {})
        nodes[x['type'][0], x['id']] = (p['lat'], p['lon'], t)
        if t.get('railway') in ('station', 'halt') and t.get('name'):
            halts.append((p['lat'], p['lon'], t))
    grid = collections.defaultdict(list)
    for h in halts:
        grid[int(h[0] * 100), int(h[1] * 100)].append(h)

    def halt(p):
        l = [h for i in (-1, 0, 1) for j in (-1, 0, 1) for h in grid.get((int(p[0] * 100) + i, int(p[1] * 100) + j), ())]
        l = sorted((km(p, h), i) for i, h in enumerate(l)) and min(l, key=lambda h: km(p, h))
        return l if l and km(p, l) < .35 else None

    stations, where = [], collections.defaultdict(list)

    def station(p):
        t = p[2]
        h = halt(p)
        n = t.get('name') or (h and h[2]['name'])
        if not n:
            return None
        en = t.get('name:en') or (h and (h[2].get('name:en') or h[2].get('int_name'))) or ''
        if h and (bare(h[2]['name']) == bare(n) or bare(en or '-') == bare(h[2].get('name:en') or '')):
            n, en = h[2]['name'], h[2].get('name:en') or en
        n, en = (re.sub(r',? *(Platforms?|Plataforma|Quai|Voie|Gleis|Binario|platform) *[0-9A-Z]{1,3}( *[-&,/] *[0-9A-Z]{1,3})*$', '', v).strip() for v in (n, en))
        k = bare(en if en and not latin(n) else n)
        for i in where[k]:
            if km(stations[i][2], p) < .7:
                return i
        stations.append([n, en if en and en != n else '', (p[0], p[1])])
        where[k].append(len(stations) - 1)
        return len(stations) - 1

    lines = collections.defaultdict(list)
    for r in rels.values():
        t = r['tags']
        if t.get('state') in ('proposed', 'construction', 'abandoned') or t.get('disused') == 'yes':
            continue
        stops = [m for m in r['members'] if m['role'].startswith('stop') and m['type'] == 'node']
        plats = [m for m in r['members'] if m['role'].startswith('platform')]
        if len(stops) < max(2, len(plats) * .6):
            stops = plats or [m for m in r['members'] if m['type'] == 'node']
        seq = []
        for m in stops:
            p = nodes.get((m['type'][0], m['ref']))
            i = station(p) if p else None
            if i is not None and (not seq or seq[-1] != i):
                seq.append(i)
        # Long distance trains: only the part within reach of the city.
        near = [i for i in seq if km((la, lo), stations[i][2]) < half * 1.45 or any(km((airports[p][5], airports[p][6]), stations[i][2]) < 4 for p in ports)]
        if len(near) < 2 or (t['route'] == 'train' and len(seq) - len(near) > 30):
            continue
        ref = t.get('ref') or ''
        nm = re.sub(r'\s*[:(（].*$| +to +[A-ZÀ-Þ].*$|\s*(→|=>|->|⇒|–>|⇄|=&gt;).*$', '', t.get('name:en') or t.get('name') or '').strip()
        mode = {'subway': 'm', 'light_rail': 'l', 'monorail': 'l', 'tram': 'r', 'train': 't'}.get(t['route'], 'b')
        far = re.match(r'^(TGV|IC|ICE|EC|RJX?|VIA|AVE|TER|OUIGO|FR|FA|NJ|EN|Eurostar)\b|^[0-9][0-9;:A-Z ]{2,}$', ref) or re.search(r'TGV|Eurostar|VIA Rail|Intercit|Shinkansen|AVE\b|Thalys|Frecc|Nightjet|Italo', nm)
        if t['route'] == 'train' and far:
            continue
        # Through trains with four numbers, and names that say no more than "train".
        if ';' in ref or re.search(r'^[<=>]|[Пп]ригородн|kspresi|[Bb]ölgesel|convencional|^Regional$', ref or nm):
            continue
        lines[mode, (nm if mode == 't' and nm else ref) or nm, t.get('network', '')[:20] if mode in 'tb' else ''].append((near, nm, t.get('colour') or '', len(near), ref))
    out = []
    for (mode, ref, net), v in lines.items():
        v.sort(key=lambda x: -x[3])
        have, paths = set(), []
        for seq, *_ in v[:60]:
            pairs = {frozenset(p) for p in zip(seq, seq[1:])}
            # A short branch counts too when it leads to new stations, often to the airport.
            if (len(pairs - have) >= max(1, .12 * len(pairs)) or set(seq) - {i for p in paths for i in p}) and len(paths) < 9:
                paths.append(seq)
                have |= pairs
        colour = next((x[2] for x in v if re.fullmatch(r'#?[0-9a-fA-F]{6}|#[0-9a-fA-F]{3}|[a-zA-Z]+', x[2])), '')
        names = [x[1] for x in v if x[1]]
        refs = {x[4] for x in v if x[4]}
        if mode == 't':
            ref = refs.pop() if len(refs) == 1 else ref
        colour = NAMED.get(colour.lower(), colour if colour.startswith('#') or not re.fullmatch(r'[0-9a-fA-F]{6}', colour) else '#' + colour)
        out.append({'r': ref[:24], 'n': (min(names, key=len) if names else '')[:46], 'c': colour.lower() if colour.startswith('#') else '', 'm': mode, 'p': paths})
    # Airport buses that the map lacks, looked up by hand (name, then stops on the way).
    for r, sts in {'Montreal': [('747', [('Berri-UQAM', 45.5153, -73.5610), ('Lionel-Groulx', 45.4829, -73.5796), ('Aéroport Montréal-Trudeau', 45.4577, -73.7497)])]}.get(name, []):
        if not any(l['r'] == r for l in out):
            seq = [min((i for i in range(len(stations)) if km(stations[i][2], (y, x)) < .5), key=lambda i: km(stations[i][2], (y, x)), default=None) for _, y, x in sts]
            for k, (n, y, x) in enumerate(sts):
                if seq[k] is None:
                    stations.append([n, '', (y, x)])
                    seq[k] = len(stations) - 1
            out.append({'r': r, 'n': f'Bus {r}', 'c': '', 'm': 'b', 'p': [seq]})
    # Trains only where they matter: at the airport or with many stops in the city.
    port = [i for i, s in enumerate(stations) if any(km((airports[p][5], airports[p][6]), s[2]) < 2.6 for p in ports)]
    out = [l for l in out if l['m'] != 't' or any(i in port for p in l['p'] for i in p) or max(map(len, l['p'])) >= 6]
    out.sort(key=lambda l: ('mltrb'.index(l['m']), len(l['r']), l['r']))
    trains = sorted((l for l in out if l['m'] == 't'), key=lambda l: (not any(i in port for p in l['p'] for i in p), -max(map(len, l['p']))))
    out = [l for l in out if l['m'] != 't'][:60] + trains[:26]
    used = sorted({i for l in out for p in l['p'] for i in p})
    new = {i: k for k, i in enumerate(used)}
    return {'n': name, 'c': cc, 'at': [la, lo], 'a': ports, 'd': datetime.date.today().isoformat(),
            's': [[stations[i][0], stations[i][1], round(stations[i][2][0], 5), round(stations[i][2][1], 5)] for i in used],
            'l': [{**l, 'p': [[new[i] for i in p] for p in l['p']]} for l in out]}


def main():
    OUT.mkdir(exist_ok=True)
    only = sys.argv[1].split(',') if len(sys.argv) > 1 else None
    fresh = 0
    for c in CITIES:
        if only and c[0] not in only:
            continue
        slug = re.sub(r'[^a-z]+', '-', c[0].lower()).strip('-')
        f = OUT / f'{slug}.json'
        j = city(*c)
        if not j or not j['l']:
            print('MISSING', c[0], flush=True)
            continue
        if f.exists() and len(json.load(open(f))['s']) * .8 > len(j['s']):
            print('SMALLER, kept', c[0], len(j['s']), flush=True)
            continue
        f.write_text(json.dumps(j, ensure_ascii=False, separators=(',', ':')) + '\n')
        fresh += 1
        print(c[0], len(j['l']), 'lines', len(j['s']), 'stations', flush=True)
        time.sleep(4)
    index = []
    for f in sorted(OUT.glob('*.json')):
        if f.stem in ('index', 'rail'):
            continue
        j = json.load(open(f))
        lines, count, more, buses = j['l'], len(j['s']), OUT / 'more' / f.name, 0
        n = len(lines)
        if more.exists():
            m, buses = json.load(open(more)), 1
            keep = [l for l in lines if l['m'] != 'b' and not (m.get('whole') and l['m'] == 't')]
            trains = [l for l in m['l'] if l['m'] != 'b']
            n = len(keep) + len(trains)
            count = len({i for l in keep for p in l['p'] for i in p}) + len({i for l in trains for p in l['p'] for i in p})
        index.append([j['n'], j['c'], *j['at'], j['a'], f.stem, n, count, buses])
    (OUT / 'index.json').write_text(json.dumps(sorted(index), ensure_ascii=False, separators=(',', ':')) + '\n')
    print(fresh, 'cities refreshed')


if __name__ == '__main__':
    main()
