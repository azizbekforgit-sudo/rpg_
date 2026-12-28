#!/usr/bin/env python3
"""Расчёт по числам карты, игра не нужна: у каждой единой школы (assets/blocks/schools.json) пусто внутри, свободны главный вход,
двор и запасные выходы, земля вровень с нижней ступенью, от дороги до крыльца можно дойти. python tools/port/schools_check.py"""
import collections,json,math,pathlib,sys
import numpy as np,shapely,cv2
from scipy.spatial import cKDTree
ROOT=pathlib.Path(__file__).resolve().parents[2]
sys.path[:0]=[str(ROOT/'tools/port'),str(ROOT/'tools/port/streets_lib')]
import load,pickle,schools
from raster import outline,City
for _s in(sys.stdout,sys.stderr):_s.reconfigure(encoding='utf-8',errors='replace')
STEP,TALL,R=.36,1.8,.31                             # герой: ступенька, рост с запасом, радиус
C=.2;W=700                                          # клетка и сторона окна 140 м
def main():
    D=json.load(open(ROOT/'assets/blocks/schools.json',encoding='utf-8'));P,cl=load.visible();hid=cKDTree(np.array(D['parts']))
    P=P[hid.query(P[:,[3,7,11]],distance_upper_bound=.06)[0]>.06];city=City(P,cl)
    B=np.concatenate([schools.solids(ROOT/'assets'/k,None) for k in('map','districts')])
    B=B[hid.query(B[:,[3,7,11]],distance_upper_bound=.06)[0]>.06]
    # твёрдое, чьей видимой детали на карте уже нет, снято вместе со старым районом: помечаем, а не выбрасываем
    seen=cKDTree(P[:,[3,7,11]]).query(B[:,[3,7,11]],distance_upper_bound=.06)[0]<.06
    poly,_=outline(B);h=np.abs(B[:,4:7]).sum(1)/2;top=B[:,7]+h;low=B[:,7]-h;T=cKDTree(B[:,[3,11]]);wide=np.abs(poly-B[:,None,[3,11]]).max((1,2))
    big=np.flatnonzero(wide>40)
    gone={i for s in D['schools'] for i in s['old']};gone_ids=gone
    H=[x for x in json.load(open(ROOT/'docs/plan16/houses.json',encoding='utf-8')) if x['id'] not in gone_ids]
    town=pickle.load(open(ROOT/'tools/port/streets_lib/cache/street.pkl','rb'));bad=0
    for s in D['schools']:
        x,z,yaw,y=s['x'],s['z'],s['yaw'],s['y'];L=schools.LEN[s['kind']]/2;w=schools.WIDTH/2;c=L-1.95
        rect=lambda *a:schools.rect(x,z,yaw,*a)
        k=np.array(T.query_ball_point((x,z),110),int);k=np.union1d(k,big[(np.abs(B[big][:,[3,11]]-(x,z)).max(1)<wide[big]+100)])
        g=shapely.make_valid(shapely.polygons(poly[k]));tops=top[k]-y;lows=low[k]-y
        out=[]
        def busy(name,area,y0,y1):
            m=shapely.area(shapely.intersection(g,area))>.02
            m&=(tops>y0)&(lows<y1)
            for i in k[m]:out.append(f"{name}: коробка ({B[i,3]:.1f}, {B[i,7]:.1f}, {B[i,11]:.1f}), низ {low[i]-y:.2f}, верх {top[i]-y:.2f}, {'видна' if seen[i] else 'НЕ ВИДНА'}")
        busy('внутри здания',rect(-L,L,-w,w),.95,12)
        if s['gym']:busy('в спортзале',shapely.union(rect(L-24,L,-w-15,-w-3),rect(L-3.6,L,-w-3,-w)),.95,8)
        busy('главный вход',rect(-1.6,1.6,w,w+16),STEP,2.2);busy('двор',rect(-1.2,1.2,-w-5,-w),STEP,2.8);busy('левый выход',rect(-c-1,-c+1,-w-4,-w),STEP,2.8)
        if not s['gym']:busy('правый выход',rect(c-1,c+1,-w-4,-w),STEP,2.8)
        # земля у подножия ступеней: выше .36 герой не зайдёт, ниже повиснет ступень
        co,si=math.cos(yaw),math.sin(yaw);world=lambda a,b:(x+a*co+b*si,z-a*si+b*co)
        spots=dict(крыльцо=(0,w+4.6),двор=(0,-w-3.2),левый=(-c,-w-3.2))
        if not s['gym']:spots['правый']=(c,-w-3.2)
        land={n:float(city.at(*[np.array([v]) for v in world(*p)])[3][0])-y for n,p in spots.items()}
        for n,v in land.items():
            if v<-.36 or v>.2:out.append(f'земля у места «{n}» {v:+.2f} м от нуля школы')
        # дойти от дороги до крыльца
        org=np.array([x-W*C/2,z-W*C/2]);block=np.zeros((W,W),np.uint8)
        def fill(im,q,v=1):
            for r in(getattr(q,'geoms',None) or [q]):
                if r.geom_type=='Polygon' and not r.is_empty:cv2.fillPoly(im,[np.round((np.array(r.exterior.coords)[:,:2]-org)/C).astype(np.int32)],v)
        for i,q in zip(k,g):
            if top[i]-y>STEP+.14 and low[i]-y<TALL:fill(block,q)
        for q in H:
            if abs(q['x']-x)<120 and abs(q['z']-z)<120:fill(block,schools.rect(q['x'],q['z'],q['yaw'],-q['length']/2,q['length']/2,-q['width']/2,q['width']/2))
        for o in D['schools']:
            if abs(o['x']-x)>140 or abs(o['z']-z)>140:continue
            r=lambda *a:schools.rect(o['x'],o['z'],o['yaw'],*a);l=schools.LEN[o['kind']]/2
            fill(block,r(-l,l,-w,w))
            if o['gym']:fill(block,r(l-24,l,-w-15,-w-3))
            if o['front']==2:
                f=w+12
                for a in((3,l,f-.05,f+.05),(-l,-3,f-.05,f+.05),(-l,-l+.1,w,f),(l-.1,l,w,f)):fill(block,r(*a))
        rad=int(math.ceil(R/C));block=cv2.dilate(block,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(2*rad+1,2*rad+1)))
        road=np.zeros((W,W),np.uint8);b=shapely.box(*org,*(org+W*C));fill(road,town['road'].intersection(b));fill(road,town['walk'].intersection(b));fill(road,shapely.LineString([(0,0),(0,0)]).buffer(0))
        n,lab=cv2.connectedComponents((block==0).astype(np.uint8),connectivity=4)
        def at(a,b):
            p=np.round((np.array(world(a,b))-org)/C).astype(int);return lab[p[1],p[0]]
        way=''
        for name,p in dict(крыльцо=(0,w+5),двор=(0,-w-4)).items():
            l=at(*p);ok=l>0 and bool(((lab==l)&(road>0)).any());edge=l>0 and bool((np.concatenate([lab[0],lab[-1],lab[:,0],lab[:,-1]])==l).any())
            way+=f' {name} от дороги: {"да" if ok else "НЕТ"}'
            if not ok and not edge:out.append(f'{name}: от дороги не дойти')
            elif name=='крыльцо':
                # самый короткий путь до дороги (или до края окна) против прямой
                p0=np.round((np.array(world(*p))-org)/C).astype(int);goal=(road>0)|(~np.pad(np.ones((W-2,W-2),bool),1) if not ok else False)
                dist=np.full((W,W),-1,np.int32);dist[p0[1],p0[0]]=0;q_=collections.deque([(int(p0[1]),int(p0[0]))]);end=None
                while q_:
                    a_,b_=q_.popleft()
                    if goal[a_,b_]:end=(a_,b_);break
                    for e,f_ in((1,0),(-1,0),(0,1),(0,-1),(1,1),(1,-1),(-1,1),(-1,-1)):
                        i_,j_=a_+e,b_+f_
                        if 0<=i_<W and 0<=j_<W and dist[i_,j_]<0 and lab[i_,j_]==l:dist[i_,j_]=dist[a_,b_]+1;q_.append((i_,j_))
                yy,xx=np.nonzero(goal);line=np.hypot(yy-p0[1],xx-p0[0]).min()*C;way+=f' путь {dist[end]*C:.0f} м, по прямой {line:.0f} м;'
                if dist[end]*C>line*1.8+8:out.append(f'крыльцо: обход {dist[end]*C:.0f} м вместо {line:.0f} м')
        bad+=bool(out);print(('ПЛОХО ' if out else 'ok    ')+s['id'],s['kind'],{n:round(v,2) for n,v in land.items()},way)
        for t in out[:14]:print('     ',t)
        if len(out)>14:print('      и ещё',len(out)-14)
    print('ШКОЛ',len(D['schools']),'с замечаниями',bad);return bad
if __name__=='__main__':raise SystemExit(1 if main() else 0)
