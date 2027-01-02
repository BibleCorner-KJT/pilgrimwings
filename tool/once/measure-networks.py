import http.client,ssl,time,gzip,json
UA='PilgrimWings/0.15 (+https://github.com/BibleCorner-KJT/pilgrimwings)'
C={}
def ask(host,path,gz=True):
    t=time.time()
    c=C.get(host) or http.client.HTTPSConnection(host,timeout=15); C[host]=c
    try:
        h={'User-Agent':UA,'Accept':'application/json'}
        if gz:h['Accept-Encoding']='gzip'
        c.request('GET',path,headers=h); r=c.getresponse(); t1=time.time(); b=r.read(); t2=time.time()
        raw=gzip.decompress(b) if r.getheader('content-encoding')=='gzip' else b
        n=-1;age=0
        try:
            j=json.loads(raw); a=j.get('ac') or j.get('aircraft') or []; n=len(a)
        except Exception: pass
        keep={k.lower():v for k,v in r.getheaders() if any(x in k.lower() for x in('rate','retry','cache','encoding','cf-'))}
        global LAST; LAST=raw
        print(f'{host} {path[:18]}..{path[-20:]} {r.status} first {t1-t:.2f}s all {t2-t:.2f}s wire {len(b)} raw {len(raw)} planes {n} {keep}',flush=True)
        if r.status!=200: print('   ',raw[:200])
        return n
    except Exception as e:
        print(host,path,'ERR',e,f'{time.time()-t:.2f}',flush=True); C.pop(host,None); return -1

hexes=[]
for la,lo in [(51,0),(51,8),(45,3),(40,-75),(34,-84)]:
    ask('opendata.adsb.fi',f'/api/v3/lat/{la}/lon/{lo}/dist/250'); time.sleep(1.3)
    j=json.loads(LAST); hexes+=[a['hex'] for a in (j.get('ac') or j.get('aircraft')) if a['hex'][0]!='~']
hexes=list(dict.fromkeys(hexes)); print('known',len(hexes)); time.sleep(20)
for kind,ver in [('icao','v2'),('hex','v2')]:
    for n in (100,400,800):
        r=ask('opendata.adsb.fi',f'/api/{ver}/{kind}/'+','.join(hexes[:n])); print('ASKED',kind,n,'GOT',r); time.sleep(1.3)
r=ask('api.adsb.lol','/v2/hex/'+','.join(hexes[:800])); print('lol',r)
