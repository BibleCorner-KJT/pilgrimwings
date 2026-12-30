# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""The great rivers, from Natural Earth (public domain), simplified for the map.
rivers.py ne_10m_rivers_lake_centerlines.geojson assets/rivers.json"""
import json, sys, math
SAME = {'Firat': 'Euphrates', 'Al Furat': 'Euphrates', 'Murat': 'Euphrates', 'Dicle': 'Tigris', 'Dijlah': 'Tigris', 'Shatt al Arab': 'Shatt al-Arab',
        'Donau': 'Danube', 'Amazonas': 'Amazon', 'Sénégal': 'Senegal', 'Rhein': 'Rhine', 'Huang': 'Yellow', 'Abay': 'Blue Nile', 'Dnepre': 'Dnieper', 'Albert Nile': 'Nile', 'Victoria Nile': 'Nile', 'White Nile': 'White Nile', 'Mountain Nile': 'White Nile'}
RANK = {'Jordan': 3, 'Tigris': 2, 'Euphrates': 2, 'Nile': 0, 'Litani': 6, 'Shatt al-Arab': 4, 'Thames': 5, 'Tiber': 5, 'Seine': 4}
N = '''Nile|Nilo|Nil|Nilo|Nil|النيل|Νείλος
White Nile|Nilo Blanco|Nil Blanc|Nilo Bianco|Weißer Nil|النيل الأبيض|Λευκός Νείλος
Blue Nile|Nilo Azul|Nil Bleu|Nilo Azzurro|Blauer Nil|النيل الأزرق|Γαλάζιος Νείλος
Tigris|Tigris|Tigre|Tigri|Tigris|دجلة|Τίγρης
Euphrates|Éufrates|Euphrate|Eufrate|Euphrat|الفرات|Ευφράτης
Jordan|Jordán|Jourdain|Giordano|Jordan|الأردن|Ιορδάνης
Litani|Litani|Litani|Litani|Litani|الليطاني|Λιτάνι
Danube|Danubio|Danube|Danubio|Donau|الدانوب|Δούναβης
Rhine|Rin|Rhin|Reno|Rhein|الراين|Ρήνος
Volga|Volga|Volga|Volga|Wolga|الفولغا|Βόλγας
Don|Don|Don|Don|Don|الدون|Ντον
Dnieper|Dniéper|Dniepr|Dnepr|Dnepr|الدنيبر|Δνείπερος
Dniester|Dniéster|Dniestr|Dnestr|Dnister|الدنيستر|Δνείστερος
Amazon|Amazonas|Amazone|Rio delle Amazzoni|Amazonas|الأمازون|Αμαζόνιος
Mississippi|Misisipi|Mississippi|Mississippi|Mississippi|المسيسيبي|Μισισιπής
Missouri|Misuri|Missouri|Missouri|Missouri|ميزوري|Μιζούρι
St. Lawrence|San Lorenzo|Saint-Laurent|San Lorenzo|Sankt-Lorenz-Strom|سانت لورانس|Άγιος Λαυρέντιος
Congo|Congo|Congo|Congo|Kongo|الكونغو|Κονγκό
Niger|Níger|Niger|Niger|Niger|النيجر|Νίγηρας
Zambezi|Zambeze|Zambèze|Zambesi|Sambesi|الزمبيزي|Ζαμβέζης
Ganges|Ganges|Gange|Gange|Ganges|الغانج|Γάγγης
Indus|Indo|Indus|Indo|Indus|السند|Ινδός
Brahmaputra|Brahmaputra|Brahmapoutre|Brahmaputra|Brahmaputra|براهمابوترا|Βραχμαπούτρας
Mekong|Mekong|Mékong|Mekong|Mekong|ميكونغ|Μεκόνγκ
Yangtze|Yangtsé|Yangtsé|Fiume Azzurro|Jangtsekiang|يانغتسي|Γιανγκτσέ
Yellow|Río Amarillo|Fleuve Jaune|Fiume Giallo|Gelber Fluss|النهر الأصفر|Κίτρινος Ποταμός
Seine|Sena|Seine|Senna|Seine|السين|Σηκουάνας
Loire|Loira|Loire|Loira|Loire|اللوار|Λίγηρας
Rhône|Ródano|Rhône|Rodano|Rhone|الرون|Ροδανός
Elbe|Elba|Elbe|Elba|Elbe|الإلبه|Έλβας
Oder|Óder|Oder|Oder|Oder|أودر|Όντερ
Vistula|Vístula|Vistule|Vistola|Weichsel|فيستولا|Βιστούλας
Po|Po|Pô|Po|Po|بو|Πάδος
Tiber|Tíber|Tibre|Tevere|Tiber|التيبر|Τίβερης
Ebro|Ebro|Èbre|Ebro|Ebro|إبرة|Έβρος (Ισπανία)
Tagus|Tajo|Tage|Tago|Tajo|تاجة|Τάγος
Thames|Támesis|Tamise|Tamigi|Themse|التايمز|Τάμεσης
Sava|Sava|Save|Sava|Save|سافا|Σάβος
Ob|Obi|Ob|Ob|Ob|أوب|Ομπ
Yenisey|Yeniséi|Ienisseï|Enisej|Jenissei|ينيسي|Γενισέι
Lena|Lena|Léna|Lena|Lena|لينا|Λένας
Amur|Amur|Amour|Amur|Amur|آمور|Αμούρ
Ural|Ural|Oural|Ural|Ural|الأورال|Ουράλης
Orinoco|Orinoco|Orénoque|Orinoco|Orinoco|أورينوكو|Ορινόκος
Paraná|Paraná|Paraná|Paraná|Paraná|بارانا|Παρανά
Colorado|Colorado|Colorado|Colorado|Colorado|كولورادو|Κολοράντο
Rio Grande|Río Bravo|Rio Grande|Rio Grande|Rio Grande|ريو غراندي|Ρίο Γκράντε
Senegal|Senegal|Sénégal|Senegal|Senegal|السنغال|Σενεγάλης
Orange|Orange|Orange|Orange|Oranje|أورانج|Οράγγης
Murray|Murray|Murray|Murray|Murray|موراي|Μάρεϊ'''
names = {}
for l in N.split('\n'):
    k, *v = l.split('|'); assert len(v) == 6, l; names[k] = v
def dp(p, t):
    if len(p) < 3: return p
    (x0, y0), (x1, y1) = p[0], p[-1]; d = math.hypot(x1-x0, y1-y0); m, at = 0, 0
    for i in range(1, len(p)-1):
        x, y = p[i]; e = abs((x1-x0)*(y0-y)-(x0-x)*(y1-y0))/d if d else math.hypot(x-x0, y-y0)
        if e > m: m, at = e, i
    return dp(p[:at+1], t)[:-1]+dp(p[at:], t) if m > t else [p[0], p[-1]]
sys.setrecursionlimit(10000)
out = {}
for f in json.load(open(sys.argv[1]))['features']:
    q = f['properties']; n = (q.get('name_en') or q.get('name') or '').replace(' River', ''); n = SAME.get(q.get('name'), SAME.get(n, n)); r = int(RANK.get(n, q['scalerank']))
    if r > 7 or not f['geometry']: continue
    g = f['geometry']; ls = g['coordinates'] if g['type'] == 'MultiLineString' else [g['coordinates']]
    e = out.setdefault((n, r), [])
    for l in ls:
        s = dp([(p[0], p[1]) for p in l], .008 if r < 4 else .012)
        if len(s) > 1: e.append([round(v*1000) for x in s for v in x])
json.dump({'langs': ['es', 'fr', 'it', 'de', 'ar', 'el'], 'names': names, 'rivers': [[n, r, l] for (n, r), l in sorted(out.items(), key=lambda x: x[0][1])]}, open(sys.argv[2], 'w'), ensure_ascii=False, separators=(',', ':'))
print(len(out), sum(len(l)//2 for v in out.values() for l in v), 'points;', 'unused names', [k for k in names if not any(k == n for n, _ in out)])
