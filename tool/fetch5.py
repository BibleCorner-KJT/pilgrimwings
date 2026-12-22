import json,time,urllib.request,urllib.parse,os,gzip
os.makedirs('out',exist_ok=True);log=[]
def say(*a):
    s=' '.join(map(str,a));print(s,flush=True);log.append(s);open('out/log.txt','w').write('\n'.join(log))
UA={'User-Agent':'SafeTravels/0.3 (+https://knowingjesus.today)'}
q='[out:json][timeout:240][maxsize:536870912];(way["aeroway"="terminal"];relation["aeroway"="terminal"];);out tags geom qt;'
E=['https://overpass-api.de/api/interpreter','https://overpass.private.coffee/api/interpreter','https://overpass.kumi.systems/api/interpreter']
for i in range(9):
    t=time.time()
    try:
        b=urllib.request.urlopen(urllib.request.Request(E[i%3],data=urllib.parse.urlencode({'data':q}).encode(),headers=UA),timeout=300).read()
        try:e=json.loads(b);n=len(e['elements']);say(E[i%3],n,e.get('remark'),round(time.time()-t))
        except Exception:say(E[i%3],'not data',b[:300]);n=0
        if n>3000:
            o=[]
            for x in e['elements']:
                T=x.get('tags',{});nm=T.get('name:en') or T.get('name') or ('Terminal '+T['ref'] if T.get('ref') else '')
                if x['type']=='way':G=[x.get('geometry',[])]
                else:G=[m['geometry'] for m in x.get('members',[]) if m.get('role')=='outer' and m.get('geometry')]
                for j,g in enumerate(G):
                    g=[[round(p['lat'],5),round(p['lon'],5)] for p in g if p]
                    if len(g)>3:o.append([nm if j==0 else '',g])
            gzip.open('out/terminals.json.gz','wt').write(json.dumps(o,separators=(',',':'),ensure_ascii=False));say('terminals',len(o));break
    except Exception as x:say(E[i%3],repr(x)[:150],round(time.time()-t))
    time.sleep(30)
