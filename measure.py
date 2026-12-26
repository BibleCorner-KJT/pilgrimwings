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
        print(f'{host} {path[-40:]} {r.status} first {t1-t:.2f}s all {t2-t:.2f}s wire {len(b)} raw {len(raw)} planes {n} {keep}',flush=True)
        if r.status!=200: print('   ',raw[:200])
        return n
    except Exception as e:
        print(host,path,'ERR',e,f'{time.time()-t:.2f}',flush=True); C.pop(host,None); return -1
EU=[(51,0),(51,8),(45,3),(45,11),(39,-4),(39,3),(53,14),(39,23),(57,-4),(47,19),(60,10),(60,22),(41,29),(36,36)]
print('# lol burst')
for la,lo in EU: ask('api.adsb.lol',f'/v2/lat/{la}/lon/{lo}/dist/250'); time.sleep(.25)
print('# fi one a second')
t=time.time()
for la,lo in EU:
    s=time.time(); ask('opendata.adsb.fi',f'/api/v3/lat/{la}/lon/{lo}/dist/250'); time.sleep(max(0,1.1-(time.time()-s)))
print('fi all',time.time()-t)
print('# fi wider'); ask('opendata.adsb.fi','/api/v3/lat/50/lon/8/dist/400'); time.sleep(1.2)
ask('opendata.adsb.fi','/api/v3/lat/51/lon/0/dist/60'); time.sleep(1.2)
print('# lol wider / later'); time.sleep(20)
for i in range(6): ask('api.adsb.lol','/v2/lat/50/lon/8/dist/250'); time.sleep(5)
ask('api.adsb.lol','/v2/lat/50/lon/8/dist/1000')
