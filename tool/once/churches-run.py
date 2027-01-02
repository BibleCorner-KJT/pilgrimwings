import urllib.request,json,time,collections
B='https://knowingjesus.today/wp-content/uploads/kjt-cache/churches/'
def g(u):
    for k in range(4):
        try:
            b=urllib.request.urlopen(urllib.request.Request(u,headers={'User-Agent':'KJT-PilgrimWings data build'}),timeout=60).read()
            if b[:1] not in (b'{',b'['):
                print('NOT JSON',len(b),b[:500]); raise ValueError('not json')
            return b
        except Exception as e: err=e; time.sleep(5)
    print('FAIL',u,err); return None
ix=json.loads(g(B+'index.json')); print({k:(v if not isinstance(v,(list,dict)) else type(v).__name__+str(len(v))) for k,v in ix.items()}); print(ix['cells'][:3])
out=[]; miss=0
for c in ix['cells']:
    b=g(B+'c_'+c[0]+'.json?v=%s'%(c[4] if len(c)>4 else 0))
    if b is None: 
        miss+=1; print('miss',c[0])
        if miss>3: break
        continue
    j=json.loads(b); rows=j if isinstance(j,list) else j.get('c') or []
    out+=rows; time.sleep(.15)
print(len(out),'missing cells',miss); print(collections.Counter(str(r[8]) for r in out).most_common(12)); print(collections.Counter(str(r[3]) for r in out)); print(collections.Counter(r[2] for r in out))
print(sum(bool(r[11]) for r in out),'web',sum(bool(r[13]) for r in out),'times',sum(bool(r[12]) for r in out),'phone')
json.dump([list(r)[:14]+[r[14] if len(r)>14 else ''] + [r[17] if len(r)>17 else 0] for r in out],open('/tmp/o/churches.json','w'),ensure_ascii=False,separators=(',',':'))
