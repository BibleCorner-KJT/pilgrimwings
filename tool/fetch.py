import json,time,urllib.request,urllib.parse,os,gzip
os.makedirs('out',exist_ok=True)
UA={'User-Agent':'SafeTravels/0.3 (+https://knowingjesus.today)'}
def get(u,data=None,t=90):
    try:
        with urllib.request.urlopen(urllib.request.Request(u,data=data,headers=UA),timeout=t) as r:return r.status,r.read()
    except urllib.error.HTTPError as e:return e.code,e.read()[:200]
    except Exception as e:return 0,str(e).encode()
log=[]
# Can one airline be asked for by a list of flights?
s,b=get('https://api.adsb.lol/v2/lat/45.5/lon/-74/dist/250');ac=json.loads(b).get('ac',[]) if s==200 else []
cs=[a['flight'].strip() for a in ac if a.get('flight','').strip()][:12]
time.sleep(2)
for u in ('https://api.adsb.lol/v2/callsign/'+','.join(cs),'https://opendata.adsb.fi/api/v2/callsign/'+','.join(cs),'https://opendata.adsb.fi/api/v2/mil','https://api.adsb.lol/v2/mil','https://api.adsb.lol/v2/sqk/7700','https://opendata.adsb.fi/api/v2/sqk/7700','https://api.adsb.lol/v2/type/A388'):
    s,b=get(u);time.sleep(2)
    try:n=len(json.loads(b).get('ac') or [])
    except Exception:n=b[:120].decode(errors='replace')
    log.append(f'{s} {n} of {len(cs)} {u[:80]}')
open('out/log.txt','w').write('\n'.join(log))
res={};E=['https://overpass-api.de/api/interpreter','https://overpass.kumi.systems/api/interpreter']
for i,(k,la,lo) in enumerate(json.load(open('tool/airport_list.json'))):
    d=.045;w=d/max(.3,__import__('math').cos(la*3.14159/180));bb=f'{la-d},{lo-w},{la+d},{lo+w}'
    q=f'[out:json][timeout:60];(way["aeroway"~"^(runway|taxiway|apron|terminal)$"]({bb});relation["aeroway"="terminal"]({bb});node["aeroway"="gate"]["ref"]({bb}););out geom qt;'
    for t in range(4):
        s,b=get(E[t%2],urllib.parse.urlencode({'data':q}).encode())
        if s==200:
            try:e=json.loads(b)['elements'];break
            except Exception:pass
        time.sleep(8*(t+1))
    else:
        log.append(f'missed {k} {s}');continue
    o=[]
    P=lambda g:[[round(p['lat'],5),round(p['lon'],5)] for p in g if p]
    for x in e:
        T=x.get('tags',{});a=T.get('aeroway');n=T.get('name:en') or T.get('name') or T.get('ref') or ''
        if x['type']=='node':o.append(['g',T['ref'][:6],[[round(x['lat'],5),round(x['lon'],5)]]])
        elif x['type']=='way':o.append([a[0] if a!='taxiway' else 'x',(T.get('ref') or n) if a in('taxiway','runway') else n,P(x.get('geometry',[]))])
        else:
            for m in x.get('members',[]):
                if m.get('role')=='outer' and m.get('geometry'):o.append(['t',n,P(m['geometry'])]);n=''
    res[k]=o;time.sleep(1.5)
    if i%20==0:print(i,len(res),flush=True)
gzip.open('out/airports.json.gz','wt').write(json.dumps(res,separators=(',',':')))
log.append(f'airports {len(res)}');open('out/log.txt','w').write('\n'.join(log));print('\n'.join(log))
