import json,urllib.request,os,concurrent.futures as c
T='metal_plate metal_plate_02 dark_rock_02'.split()
M=[]
H={'User-Agent':'generic-client'}
def get(u,p):
    if os.path.exists(p): return
    os.makedirs(os.path.dirname(p),exist_ok=True)
    d=urllib.request.urlopen(urllib.request.Request(u,headers=H),timeout=60).read(); open(p,'wb').write(d)
def one(k):
    try:
        f=json.load(urllib.request.urlopen(urllib.request.Request('https://api.polyhaven.com/files/'+k,headers=H),timeout=40)); n=0
        if k in T:
            for a,b in(('Diffuse','d'),('nor_gl','n'),('arm','a')):
                get(f[a]['1k']['jpg']['url'],f'ph/t/{k}_{b}.jpg')
        else:
            g=f['gltf']['1k']['gltf']; get(g['url'],f'ph/m/{k}/{k}.gltf')
            for r,v in g['include'].items():
                assert '..' not in r and not r.startswith('/'); get(v['url'],f'ph/m/{k}/{r}'); n+=v['size']
        return k,'ok',n//1024
    except Exception as e: return k,'FAIL',repr(e)[:90]
with c.ThreadPoolExecutor(6) as ex:
    for r in ex.map(one,T+M): print(*r)
