import urllib.request,urllib.parse,urllib.error,time,os,gzip,json,math,re,sys
csv=None;os.makedirs('out',exist_ok=True)
log=[]
def say(*a):
    s=' '.join(map(str,a));print(s,flush=True);log.append(s);open('out/log.txt','w').write('\n'.join(log))
UA={'User-Agent':'SafeTravels/0.3 (+https://knowingjesus.today)','Accept':'text/tab-separated-values','Content-Type':'application/x-www-form-urlencoded'}
E=['https://qlever.dev/api/osm-planet','https://qlever.cs.uni-freiburg.de/api/osm-planet']
P='''PREFIX geo: <http://www.opengis.net/ont/geosparql#>
PREFIX osmkey: <https://www.openstreetmap.org/wiki/Key:>
SELECT ?wkt ?ref ?name ?en WHERE { ?x osmkey:aeroway "%s" . ?x geo:hasGeometry/geo:asWKT ?wkt . OPTIONAL { ?x osmkey:ref ?ref } OPTIONAL { ?x osmkey:name ?name } OPTIONAL { ?x osmkey:name:en ?en } }'''
D={}
for k in ('terminal','gate','apron','taxiway'):
    for e in E+E:
        t=time.time()
        try:
            q=P%k
            if 'freiburg' in e:pass
            r=urllib.request.urlopen(urllib.request.Request(e,data=urllib.parse.urlencode({'query':q.replace('osmkey:name:en','<https://www.openstreetmap.org/wiki/Key:name:en>'),'action':'tsv_export'}).encode(),headers=UA),timeout=400)
            b=r.read().decode('utf8','replace');say(k,e[8:30],r.status,len(b),round(time.time()-t),'s',b[:300].replace('\n',' | '));
            if b.count('\n')>500:D[k]=b.split('\n')[1:];break
        except urllib.error.HTTPError as x:say(k,e[8:30],x.code,x.read()[:400])
        except Exception as x:say(k,e[8:30],repr(x)[:200])
        time.sleep(5)
ap=[a for a in json.load(open('assets/airports.json')) if a[8]>=2]
g={}
for a in ap:g.setdefault((int(a[5]//.5),int(a[6]//.5)),[]).append(a)
def near(la,lo):
    b=None;m=.055
    for i in(-1,0,1):
        for j in(-1,0,1):
            for a in g.get((int(la//.5)+i,int(lo//.5)+j),()):
                d=math.hypot(a[5]-la,(a[6]-lo)*math.cos(math.radians(la)))
                if d<m:m=d;b=a[0]
    return b
cl=lambda s:re.sub(r'\\"','"',re.sub(r'^"|"(@\w+|\^\^.*)?$','',s.strip()))
res={};n={}
for k,rows in D.items():
    for l in rows:
        f=l.split('\t')
        if len(f)<2:continue
        w=cl(f[0]);ref,name,en=[cl(x) for x in (f[1:]+['','',''])[:3]]
        rings=[[(float(y),float(x)) for x,y in re.findall(r'(-?[\d.]+(?:e-?\d+)?) (-?[\d.]+(?:e-?\d+)?)',s)] for s in re.findall(r'\(([^()]+)\)',w)]
        rings=[r for r in rings if r]
        if not rings:continue
        c=near(*rings[0][0])
        if not c:continue
        if w.startswith(('POLYGON','MULTIPOLYGON')):
            rings=[max(rings,key=len)] if w.startswith('POLYGON') else [re_ for re_ in rings]
        o=res.setdefault(c,[])
        t={'terminal':'t','gate':'g','apron':'a','taxiway':'x'}[k]
        nm=ref if t in'gx' else (en or name or (('Terminal '+ref) if ref and t=='t' else ''))
        if t=='g':
            if not ref:continue
            r=rings[0];o.append(['g',ref[:6],[[round(sum(p[0] for p in r)/len(r),5),round(sum(p[1] for p in r)/len(r),5)]]])
        else:
            if t=='t' and len(rings[0])<4:continue
            for i,r in enumerate(rings):o.append([t,nm if i==0 else '',[[round(a,5),round(b,5)] for a,b in r]])
        n[k]=n.get(k,0)+1
say('placed',n,'airports',len(res))
gzip.open('out/airports.json.gz','wt').write(json.dumps(res,separators=(',',':'),ensure_ascii=False))
