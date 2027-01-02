import json,time,urllib.request,urllib.parse,os,gzip
os.makedirs('out',exist_ok=True)
UA={'User-Agent':'SafeTravels/0.3 (+https://knowingjesus.today)'}
def get(u,data=None,t=40):
    try:
        with urllib.request.urlopen(urllib.request.Request(u,data=data,headers=UA),timeout=t) as r:return r.status,r.read()
    except urllib.error.HTTPError as e:return e.code,e.read()[:200]
    except Exception as e:return 0,str(e).encode()
log=[]
res={};E=['https://overpass-api.de/api/interpreter','https://overpass.private.coffee/api/interpreter','https://overpass.kumi.systems/api/interpreter'];T0=time.time()
for i,(k,la,lo) in enumerate(json.load(open('tool/airport_list.json'))[::-1]):
    if time.time()-T0>25*60:log.append('time up');break
    d=.045;w=d/max(.3,__import__('math').cos(la*3.14159/180));bb=f'{la-d},{lo-w},{la+d},{lo+w}'
    q=f'[out:json][timeout:60];(way["aeroway"~"^(runway|taxiway|apron|terminal)$"]({bb});relation["aeroway"="terminal"]({bb});node["aeroway"="gate"]["ref"]({bb}););out geom qt;'
    for t in range(4):
        t1=time.time();s,b=get(E[(i+t)%3],urllib.parse.urlencode({'data':q}).encode())
        if s==200:
            try:e=json.loads(b)['elements'];break
            except Exception:pass
        log.append(f'{k} {E[(i+t)%3][8:30]} {s} {time.time()-t1:.0f}s');time.sleep(3)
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
    open('out/log.txt','w').write('\n'.join(log+[str(len(res))]));gzip.open('out/airports.json.gz','wt').write(json.dumps(res,separators=(',',':')))
gzip.open('out/airports.json.gz','wt').write(json.dumps(res,separators=(',',':')))
log.append(f'airports {len(res)}');open('out/log.txt','w').write('\n'.join(log));print('\n'.join(log))
