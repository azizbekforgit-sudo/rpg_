#!/usr/bin/env python3
"""Новые дома вместо старых: пишет assets/blocks/places.json и снимает детали старых домов из assets/map и assets/districts.
Шаг build_streets.py сразу после houses.py. Всё считается по P.npy и own.npy (чистая карта), поэтому повторный запуск даёт то же самое.
  python tools/port/blocks.py [папка проекта] [--dry]      --dry: только посчитать и напечатать, assets не меняется"""
import sys,json,math,struct,pathlib,collections,zlib,pickle
for _s in(sys.stdout,sys.stderr):_s.reconfigure(encoding='utf-8',errors='replace')
ROOT=pathlib.Path(__file__).resolve().parents[2]
ONLY=['mikro7_uylar_g5_3:909']      # часть 1: один дом-образец. Задача 8 убирает список
TYPES=('P5',)                        # для каких типов уже есть модель
CELL,AROUND,GROUND,DEFAULT=192,2.2,.25,(226,219,203)

def houses():return json.load(open(ROOT/'docs/plan16/houses.json',encoding='utf-8'))

def replaced():
    """дома, которые строятся заново: houses.py их не трогает"""
    return [h for h in houses() if h['type'] in TYPES and (ONLY is None or h['id'] in ONLY)]

def main():
    import numpy as np,shapely
    from scipy.spatial import cKDTree
    sys.path.insert(0,str(ROOT/'tools/port/streets_lib'))
    from raster import City,load,srgb
    args=[a for a in sys.argv[1:] if a!='--dry'];dry='--dry' in sys.argv;DST=pathlib.Path(args[0]) if args else ROOT
    P,cl=load();own=np.load(ROOT/'tools/port/streets_lib/cache/own.npy',allow_pickle=True)
    all_,new=houses(),replaced();ids={h['id'] for h in new}
    file_=np.array([o.split(':')[0] if ':' in o else '' for o in own],object)
    bldg=collections.defaultdict(list)
    for i,o in enumerate(own):
        a=o.split('/')
        if len(a)>2:bldg[a[0]+'/'+a[2]].append(i)
    xz=P[:,[3,11]];TP=cKDTree(xz);half=np.abs(P[:,4:7]).sum(1)/2;top,low=P[:,7]+half,P[:,7]-half
    size=np.sqrt(np.stack([(P[:,[k,k+4,k+8]]**2).sum(1) for k in range(3)],1))
    def local(h,q):
        """a вдоль дома, b наружу во двор"""
        d=q-(h['x'],h['z']);return d@(math.cos(h['yaw']),-math.sin(h['yaw'])),d@(math.sin(h['yaw']),math.cos(h['yaw']))*h['yard']
    def outside(h,q):
        a,b=local(h,q);return np.maximum(np.abs(a)-h['length']/2,np.abs(b)-h['width']/2)
    signs=[]
    for d in('map','districts'):
        f=DST/'assets'/d/'extra.json'
        if f.exists():signs+=[s for c in json.load(open(f,encoding='utf-8')).values() for s in c.get('signs',[])]
    SX=np.array([[s['pos'][0],s['pos'][2]] for s in signs]).reshape(-1,2)
    others=[h for h in all_ if h['id'] not in ids]
    gone=np.zeros(len(P),bool);mine={};shops={}
    for h in new:
        L,W=h['length']/2,h['width']/2;r=math.hypot(L+AROUND,W+AROUND)
        if '/' in h['id']:idx=np.array(bldg.get(h['id'],[]),int)
        else:
            idx=np.array(TP.query_ball_point((h['x'],h['z']),r),int);idx=idx[file_[idx]==h['id'].split(':')[0]]
            out=outside(h,xz[idx]);idx=idx[out<=AROUND];out=outside(h,xz[idx]);keep=np.zeros(len(idx),bool)
            keep|=(out>.9)&(top[idx]<1.2)&(np.maximum(size[idx,0],size[idx,2])<2.5)          # скамейки и урны во дворе
            for o in others:                                                                 # чужой дом вплотную не трогаем
                if math.hypot(o['x']-h['x'],o['z']-h['z'])<r+math.hypot(o['length'],o['width'])/2:keep|=(out>0)&(outside(o,xz[idx])<=0)
            idx=idx[~keep]
        idx=idx[top[idx]>=GROUND]
        # магазины 1-го этажа со стороны дороги: вывески и всё под ними остаются
        zones=[]
        if len(SX):
            a,b=local(h,SX)
            for j in np.flatnonzero((np.abs(a)<L+1)&(b<-(W-.8))&(b>-(W+3))):
                if signs[j]['pos'][1]<4.5:zones.append((a[j],signs[j].get('w',2)/2+1.5))
        if zones:
            a,b=local(h,xz[idx]);shop=np.zeros(len(idx),bool)
            for c,w in zones:shop|=(np.abs(a-c)<w)&(b<-(W-.3))&(top[idx]<4.6)
            idx=idx[~shop]
        gone[idx]=True;mine[h['id']]=idx;shops[h['id']]=zones
    # земля у входа: по оставшемуся полу в 1,5 м перед дворовой стеной
    ct=City(P[~gone],cl)
    street=pickle.load(open(ROOT/'tools/port/streets_lib/cache/street.pkl','rb'))['street'];shapely.prepare(street)
    cells=collections.defaultdict(list);empty=[]
    for h in new:
        u=np.array([math.cos(h['yaw']),-math.sin(h['yaw'])]);v=np.array([math.sin(h['yaw']),math.cos(h['yaw'])])*h['yard']
        t=np.arange(-h['length']/2+2,h['length']/2-1,2.)
        q=np.array([h['x'],h['z']])+u*t[:,None]+v*(h['width']/2+1.5)
        k,_,_,H,_=ct.at(q[:,0],q[:,1]);H=H[(k>0)&(H>-.5)]
        y=float(np.median(H)) if len(H) else .168
        if shapely.contains_xy(street,q[:,0],q[:,1]).mean()>.5:y=max(y,.303)
        idx=mine[h['id']];col=collections.Counter()
        for i in idx[outside(h,xz[idx])<=.3]:
            s=sorted(size[i])
            if 2*half[i]>2 and s[2]>2:col[tuple(int(round(float(c))) for c in srgb(P[i,12:15]))]+=s[2]*2*half[i]
        rgb=col.most_common(1)[0][0] if col else DEFAULT
        if not len(idx):empty.append(h['id'])
        cells['%d_%d'%(math.floor(h['x']/CELL),math.floor(h['z']/CELL))].append(
            [h['id'],h['type'],h['x'],round(y,3),h['z'],h['yaw'],h['length'],h['width'],h['floors'],h['sections'],h['yard'],*rgb,zlib.crc32(h['id'].encode())%65536])
    print('домов',len(new),'снято деталей',int(gone.sum()),'с магазинами',sum(bool(z) for z in shops.values()),'без старых деталей',len(empty),empty[:5])
    if ONLY is not None:
        for c in cells.values():
            for p in c:print(p)
    if dry:return
    # вырезать из кусков карты по середине детали
    T=cKDTree(P[gone][:,[3,7,11]]) if gone.any() else None
    kept=cKDTree(P[~gone][:,[3,7,11]])
    Y={r[0]:r[3] for c in cells.values() for r in c};B=[(h,Y[h['id']]) for h in new]
    centers=np.array([[h['x'],h['z']] for h,_ in B]).reshape(-1,2);TH=cKDTree(centers) if len(B) else None
    reach=max((math.hypot(h['length'],h['width'])/2+1 for h,_ in B),default=0)
    cut=[0,0]
    for d in('map','districts'):
        src=DST/'assets'/d;ix=json.load(open(src/'index.json'))
        for n in ix['chunks']:
            f=src/f'{n}.nvm'
            if T is None or not f.exists():continue
            org=np.zeros(3) if n=='big' else np.array([int(n.split('_')[0])*64.,0,int(n.split('_')[1])*64.])
            b=f.read_bytes();g,ns=struct.unpack_from('<2I',b,4);o=12;out=bytearray();g2=0;ch=False
            for _ in range(g):
                head=struct.unpack_from('<4I',b,o);r=np.frombuffer(b,'<f4',head[3]*16,o+16).reshape(-1,16);o+=16+head[3]*64
                q=T.query(r[:,[3,7,11]].astype(float)+org,distance_upper_bound=.01)[0]<.01
                if q.any():ch=True;cut[0]+=int(q.sum());r=r[~q]
                if len(r):out+=struct.pack('<4I',*head[:3],len(r))+r.tobytes();g2+=1
            sol=np.frombuffer(b,'<f4',ns*16,o).reshape(-1,16)
            if ns:
                c=sol[:,[3,7,11]].astype(float)+org;q=T.query(c,distance_upper_bound=.01)[0]<.01
                # невидимые стены старого дома: их нет среди видимых деталей
                hidden=(~q)&(kept.query(c,distance_upper_bound=.01)[0]>=.01)
                tall=c[:,1]+(np.abs(sol[:,4:7])*np.abs(sol[:,12:15])).sum(1)/2
                for i in np.flatnonzero(hidden):
                    for j in TH.query_ball_point(c[i,[0,2]],reach):
                        h,y=B[j]
                        if outside(h,c[i,[0,2]])<=.3 and tall[i]>y+.35:q[i]=True;break
                if q.any():ch=True;cut[1]+=int(q.sum());sol=sol[~q]
            if ch:f.write_bytes(b'NVM1'+struct.pack('<2I',g2,len(sol))+bytes(out)+sol.tobytes())
    # кондиционеры, балконы и трубы старого генератора на этих домах
    det=json.load(open(DST/'assets/map/details.json',encoding='utf-8'));R=np.frombuffer((DST/'assets/map/details.nvd').read_bytes(),'<f4').reshape(-1,8)
    spots=[]
    for h,_ in B:
        u=np.array([math.cos(h['yaw']),-math.sin(h['yaw'])])*(h['length']/2+1.8);v=np.array([math.sin(h['yaw']),math.cos(h['yaw'])])*(h['width']/2+1.8);c=np.array([h['x'],h['z']])
        spots.append(shapely.Polygon([c-u-v,c+u-v,c+u+v,c-u+v]))
    U=shapely.union_all(spots);shapely.prepare(U);chunks={};body=bytearray()
    for n,(a,k) in det['chunks'].items():
        r=R[a//32:a//32+k];r=r[~(shapely.contains_xy(U,r[:,1],r[:,3])&np.isin(r[:,0],(0,1,2,8)))];chunks[n]=[len(body),len(r)];body+=r.tobytes()
    det['chunks']=chunks;(DST/'assets/map/details.nvd').write_bytes(bytes(body));json.dump(det,open(DST/'assets/map/details.json','w',encoding='utf-8'),ensure_ascii=False,separators=(',',':'))
    (DST/'assets/blocks').mkdir(parents=True,exist_ok=True)
    json.dump({'cell':CELL,'cells':cells},open(DST/'assets/blocks/places.json','w',encoding='utf-8'),ensure_ascii=False,separators=(',',':'))
    print('вырезано из кусков',cut[0],'столкновений',cut[1])

if __name__=='__main__':main()
