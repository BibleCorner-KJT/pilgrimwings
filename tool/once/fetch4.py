import duckdb,urllib.request,re,time,os,gzip,json,math
os.makedirs('out',exist_ok=True);log=[]
def say(*a):
    s=' '.join(map(str,a));print(s,flush=True);log.append(s);open('out/log.txt','w').write('\n'.join(log))
x=urllib.request.urlopen('https://overturemaps-us-west-2.s3.amazonaws.com/?list-type=2&prefix=release/&delimiter=/').read().decode()
rel=sorted(re.findall(r'<Prefix>release/([^/<]+)/</Prefix>',x))[-1];say('release',rel)
c=duckdb.connect();c.execute("INSTALL httpfs;LOAD httpfs;INSTALL spatial;LOAD spatial;SET s3_region='us-west-2';SET enable_progress_bar=false;SET preserve_insertion_order=false")
src=f"read_parquet('s3://overturemaps-us-west-2/release/{rel}/theme=base/type=infrastructure/*',hive_partitioning=1)"
t=time.time()
cols=c.execute(f"DESCRIBE SELECT * FROM {src}").fetchall();say([(a[0],a[1][:60]) for a in cols])
c.execute(f"CREATE TABLE a AS SELECT class,names.primary AS name,names.common AS common,source_tags,ST_AsGeoJSON(geometry) AS g FROM {src} WHERE subtype='airport'")
say('read in',round(time.time()-t),'s',c.execute("SELECT class,count(*) FROM a GROUP BY 1 ORDER BY 2 DESC").fetchall())
say(c.execute("SELECT * FROM a WHERE class LIKE '%gate%' LIMIT 2").fetchall(),c.execute("SELECT class,name,source_tags FROM a WHERE class='terminal' AND name IS NOT NULL LIMIT 3").fetchall())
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
K={'terminal':'t','airport_gate':'g','gate':'g','apron':'a','taxiway':'x'};res={};n={}
for cl,name,common,tags,gj in c.execute("SELECT * FROM a").fetchall():
    k=K.get(cl)
    if not k:continue
    tags=dict(tags or {});common=dict(common or {});q=json.loads(gj);T=q['type'];C=q['coordinates']
    rings=[[C]] if T=='Point' else [C] if T=='LineString' else [C[0]] if T=='Polygon' else [p[0] for p in C] if T=='MultiPolygon' else C if T=='MultiLineString' else []
    if not rings:continue
    a=near(rings[0][0][1],rings[0][0][0])
    if not a:continue
    ref=str(tags.get('ref') or '');o=res.setdefault(a,[])
    if k=='g':
        r=rings[0];ref=ref or (name or '')
        if ref:o.append(['g',ref[:6],[[round(sum(p[1] for p in r)/len(r),5),round(sum(p[0] for p in r)/len(r),5)]]])
    else:
        if k=='t' and T not in('Polygon','MultiPolygon'):continue
        nm=ref or (name or '') if k=='x' else (common.get('en') or name or (('Terminal '+ref) if ref and k=='t' else ''))
        for i,r in enumerate(rings):o.append([k,nm if i==0 else '',[[round(p[1],5),round(p[0],5)] for p in r]])
    n[k]=n.get(k,0)+1
say('placed',n,'airports',len(res))
gzip.open('out/airports.json.gz','wt').write(json.dumps(res,separators=(',',':'),ensure_ascii=False))
