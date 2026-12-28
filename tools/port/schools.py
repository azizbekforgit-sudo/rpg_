#!/usr/bin/env python3
"""Одна школа на месте всех старых (docs/fix/PLAN.md, задача 13): пишет assets/blocks/schools.json. Карту и places.json не меняет.
Старые корпуса (тип S) и то, что стоит под новой школой, прячет игра: blocks.gd (old) и hide.gd (parts, signs).
Зовёт blocks.py в конце сборки, отдельно запускается за полминуты.
  python tools/port/schools.py [--dry]"""
import collections,json,math,pathlib,struct,sys
import numpy as np,shapely
from scipy.spatial import cKDTree
for _s in(sys.stdout,sys.stderr):_s.reconfigure(encoding='utf-8',errors='replace')
ROOT=pathlib.Path(__file__).resolve().parents[2];OUT=ROOT/'assets/blocks/schools.json'
WIDTH,LEN=15.6,{'M':70.2,'S':52.2}                 # как в scripts/world/school_std.gd
GYM,PASSAGE,FENCE=(24.,12.),3.,12.
SHIFT,SIDE=20,8                                     # м: сколько можно сдвинуть вдоль улицы и поперёк
GATE,STEP=2.,.36                                    # м: половина прохода в старом заборе, высота ступеньки
GAP=2.                                              # м до чужих домов
# номер школы: из имени района, у остальных с вывески на карте (assets/*/extra.json)
NUMBER=dict(minoralar_maktab=23,vosxod_maktab=6,mikro5_maktab=1,mikro8_maktab=8,kino_maktab_13=13,mikro7_maktab_19=19,gum_maktab_blok=0,
    inst_prezident_maktabi=0,inst_prezident_maktabi_2=0,ped_maktab_2=2,vyol_maktab_10=10,vyol_maktab_5=5,buny_maktab_15=15,orzu_maktab=18,
    maktab16_maktab=16,mak4_maktab4_eski=4,mak4_maktab4_yangi=4,chinor_maktab_11=11,chinor_maktab_12=12,chinor_maktab_17=17,chinor_maktab_7=7)

def title(name):
    n=NUMBER.get(name,0)
    if n:return f"{n}-UMUMIY O'RTA TA'LIM MAKTABI"
    return 'PREZIDENT MAKTABI' if 'prezident' in name else "UMUMIY O'RTA TA'LIM MAKTABI"

def rect(x,z,yaw,x0,x1,z0,z1):
    """прямоугольник в осях школы: +X (cos, -sin), +Z (sin, cos), как Basis(UP, yaw)"""
    c,s=math.cos(yaw),math.sin(yaw)
    return shapely.Polygon([(x+a*c+b*s,z-a*s+b*c) for a,b in((x0,z0),(x1,z0),(x1,z1),(x0,z1))])

def shape(x,z,yaw,kind,gym=False,front=0):
    """что займёт школа: здание с крыльцами, спортзал, двор"""
    h=LEN[kind]/2;w=WIDTH/2;c=h-1.95
    out=[rect(x,z,yaw,-h,h,-w,w),rect(x,z,yaw,-5.3,5.3,w,w+4.3)]+[rect(x,z,yaw,q-1.4,q+1.4,-w-3.4,-w) for q in(0,-c,c)]
    if gym:out+=[rect(x,z,yaw,h-GYM[0],h+1.4,-w-PASSAGE-GYM[1],-w-PASSAGE),rect(x,z,yaw,h-3.6,h+1.4,-w-PASSAGE,-w)]
    if front==1:out.append(rect(x,z,yaw,-12,12,w,w+FENCE+1))
    if front==2:out.append(rect(x,z,yaw,-h,h,w,w+FENCE+.2))
    return shapely.union_all(out)

def solids(d,skip):
    """центры и размеры твёрдых коробок кусков карты: среди них есть невидимые"""
    out=[]
    for n in json.load(open(d/'index.json'))['chunks']:
        f=d/f'{n}.nvm'
        if not f.exists():continue
        b=f.read_bytes();g,ns=struct.unpack_from('<2I',b,4);o=12
        for _ in range(g):o+=16+struct.unpack_from('<4I',b,o)[3]*64
        a=np.frombuffer(b,'<f4',ns*16,o).reshape(-1,16).astype(float)
        if n!='big':a[:,3]+=int(n.split('_')[0])*64.;a[:,11]+=int(n.split('_')[1])*64.
        a[:,[0,4,8]]*=a[:,[12]];a[:,[1,5,9]]*=a[:,[13]];a[:,[2,6,10]]*=a[:,[14]];out.append(a)
    return np.concatenate(out)

def main(dry=False):
    sys.path.insert(0,str(ROOT/'tools/port/streets_lib'))
    import load,pickle
    from raster import outline
    P,cl=load.visible();poly,area=outline(P)
    clean=np.load(ROOT/'tools/port/streets_lib/cache/P.npy').astype(float);own=np.load(ROOT/'tools/port/streets_lib/cache/own.npy',allow_pickle=True)
    d,i=cKDTree(clean[:,[3,7,11]]).query(P[:,[3,7,11]],distance_upper_bound=.02);file_=np.array([own[k].split(':')[0] if q<1 else '?' for q,k in zip(d,i)],object)
    half=np.abs(P[:,4:7]).sum(1)/2;top,low=P[:,7]+half,P[:,7]-half;xz=P[:,[3,11]];tree=cKDTree(xz)
    size=np.sqrt(np.stack([(P[:,[k,k+4,k+8]]**2).sum(1) for k in range(3)],1))
    H=json.load(open(ROOT/'docs/plan16/houses.json',encoding='utf-8'));body=lambda h:rect(h['x'],h['z'],h['yaw'],-h['length']/2,h['length']/2,-h['width']/2,h['width']/2)
    groups=collections.OrderedDict()
    for h in H:
        if h['type']=='S':groups.setdefault(h['id'].split(':')[0],[]).append(h)
    town=pickle.load(open(ROOT/'tools/port/streets_lib/cache/street.pkl','rb'));ways=shapely.union_all([town['road'],town['walk']]);road=town['road'];shapely.prepare(ways)
    N,links,S=__import__('raster').graph();off=1 if max(max(l[0],l[1]) for l in links)>=len(N) else 0
    lines=shapely.STRtree([shapely.LineString([N[l[0]-off],N[l[1]-off]]) for l in links])
    F=json.load(open(ROOT/'assets/data/foot_graph.json'));fn=np.array([[n[0],n[2]] for n in F['nodes']])*S;feet=np.array([shapely.LineString([fn[l[0]-1],fn[l[1]-1]]) for l in F['links']]);feet_tree=shapely.STRtree(feet)
    # здания, которых нет в houses.json: места игры и работ
    other=[shapely.Point(p['x']*S,p['z']*S).buffer(14) for p in json.load(open(ROOT/'assets/data/places.json',encoding='utf-8'))]
    for f in(ROOT/'assets/work').glob('*/place.json'):
        w=json.load(open(f,encoding='utf-8'))
        for site in w.get('sites',[w]):
            for g in w.get('ground',[]):
                t=math.radians(site.get('yaw',0));other.append(shapely.Polygon([(site['x']+a*math.cos(t)+b*math.sin(t),site['z']-a*math.sin(t)+b*math.cos(t)) for a,b in zip(g[::2],g[1::2])]))
    level={r[0]:r[3] for c in json.load(open(ROOT/'assets/blocks/places.json',encoding='utf-8'))['cells'].values() for r in c}
    placed,out,left=[],[],[]
    for name,old in groups.items():
        old_poly=[body(h) for h in old];mine=shapely.union_all(old_poly);main_=max(old,key=lambda h:h['length'])
        near=np.array(tree.query_ball_point((main_['x'],main_['z']),170),int);pts=shapely.polygons(poly[near]);pts=shapely.make_valid(pts)
        around=shapely.convex_hull(mine).buffer(3)
        rest=(file_[near]==name)&shapely.intersects(pts,around)&(top[near]>1.2)      # крыльца, переходы и щиты старых корпусов
        rest&=(shapely.distance(pts,mine)<2.5)|(low[near]>2.2)|(size[near].max(1)>5)&(top[near]>2.2)
        # отдельные корпуса школы, которые стоят сами, остаются вместе со своими козырьками; переход, упёртый в старый корпус, уходит
        solid=(low[near]<1)&(top[near]>3.5)&(area[near]>150)&(area[near]<5000)&((shapely.distance(pts,mine)>.5)|(area[near]>700)&(shapely.area(shapely.intersection(pts,mine))<.1*area[near]))
        stand=None
        if solid.any():
            stand=shapely.union_all(pts[solid]);rest&=~(shapely.within(pts,stand.buffer(2))|shapely.intersects(pts,stand.buffer(.6))&(shapely.distance(pts,mine)>1.))
        wall=near[(~rest)&(top[near]>2.4)&(low[near]<4)&(np.sort(size[near],1)[:,1]>1.8)&(size[near].max(1)>2.6)&(P[near,15]>.3)&(P[near,16]!=2)&(area[near]>.05)&(area[near]<5000)]
        blocks=[body(h) for h in H if h['id'].split(':')[0]!=name and math.hypot(h['x']-main_['x'],h['z']-main_['z'])<200]+[p for p in other if p.distance(mine)<150]+placed
        hard=shapely.STRtree(blocks);stiff=shapely.STRtree(shapely.make_valid(shapely.polygons(poly[wall])))
        def free(g,gap=GAP,street=True):
            if len(hard.query(g,'dwithin',gap)):return False
            if street and ways.intersection(g).area>.5:return False
            return not len(stiff.query(g.buffer(.3),'intersects'))
        def to_road(yaw,x,z):
            q=shapely.Point(x+math.sin(yaw)*(WIDTH/2+6),z+math.cos(yaw)*(WIDTH/2+6));k=lines.nearest(q);return lines.geometries[k].distance(q)
        sides=sorted((main_['yaw'],main_['yaw']+math.pi),key=lambda y:to_road(y,main_['x'],main_['z']))
        best=None
        for kind in('M','S'):
            for yaw in sides:
                for a,b in sorted(((a,b) for a in range(-SHIFT,SHIFT+1,2) for b in range(-SIDE,SIDE+1,2)),key=lambda q:abs(q[0])+1.5*abs(q[1])):
                    x=main_['x']+a*math.cos(yaw)+b*math.sin(yaw);z=main_['z']-a*math.sin(yaw)+b*math.cos(yaw)
                    if free(shape(x,z,yaw,kind)):best=(kind,yaw,x,z,a,b);break
                if best:break
            if best:break
        if not best:left.append(name);print('НЕ ВСТАЛА',name);continue
        kind,yaw,x,z,a,b=best;gym=free(shape(x,z,yaw,kind,True))
        def paths_cut(g):return any(l.crosses(g.boundary) or l.within(g) for l in feet[feet_tree.query(g,'intersects')])
        front=0
        if free(shape(x,z,yaw,kind,gym,1),.5):
            front=1
            if free(shape(x,z,yaw,kind,gym,2),.5) and not paths_cut(rect(x,z,yaw,-LEN[kind]/2,LEN[kind]/2,WIDTH/2,WIDTH/2+FENCE)):front=2
        place=shape(x,z,yaw,kind,gym,front);solid=shape(x,z,yaw,kind,gym,0);placed.append(place)
        # старый забор школы напротив входа: проход GATE, остаток рисует SchoolStd (rails)
        co,si=math.cos(yaw),math.sin(yaw);rails=[];cut_=[];y0=level[main_['id']]
        strip=rect(x,z,yaw,-1.8,1.8,WIDTH/2+.1,WIDTH/2+30)
        flat=np.sort(size[near][:,[0,1,2]],1);cross=(flat[:,2]>14)&(flat[:,2]<90)&(top[near]>y0+STEP)&(top[near]<y0+3)&(low[near]<y0+2.2)&shapely.intersects(pts,strip)
        cross&=np.array([shapely.oriented_envelope(q).area/max(size[i].max(),.1)<.6 for i,q in zip(near,pts)])
        for i in near[cross][np.argsort(-size[near[cross]].max(1))]:
            q=poly[i]-(x,z);loc=np.stack([q[:,0]*co-q[:,1]*si,q[:,0]*si+q[:,1]*co],1);e=np.argsort(loc[:,0]);a,b_=loc[e[:2]].mean(0),loc[e[2:]].mean(0)
            if any(abs(np.interp(0,(r[0],r[2]),(r[1],r[3]))-np.interp(0,(a[0],b_[0]),(a[1],b_[1])))<.6 for r in cut_):continue
            seg=shapely.LineString([(x+v[0]*co+v[1]*si,z-v[0]*si+v[1]*co) for v in(a,b_)])
            line=(shapely.distance(shapely.points(P[near][:,[3,11]]),seg)<.35)&(top[near]<y0+3)&(top[near]>y0+.17)&(size[near].max(1)<90)
            if not (file_[near][line]==name).any():continue                 # чужой забор не трогаем
            cut_.append((a[0],a[1],b_[0],b_[1]));rest|=line
            at=lambda v:float(np.interp(v,(a[0],b_[0]),(a[1],b_[1])))
            edge=LEN[kind]/2+.5 if front==2 and at(0)<WIDTH/2+FENCE+.5 else GATE      # внутри нового двора старый забор не нужен
            for u,v in((a[0],-edge),(edge,b_[0])):
                if v-u>.5:rails.append([round(float(t),2) for t in(u,at(u),v,at(v))])
        if rails:print('  проход в старом заборе',name,rails)
        out.append(dict(id=name,rails=rails,n=NUMBER.get(name,0),title=title(name),kind=kind,gym=gym,front=front,x=round(x,3),y=level[main_['id']],z=round(z,3),yaw=round(yaw,5),old=[h['id'] for h in old],
            _rest=near[rest],_place=place,_solid=solid,_mine=mine,_stand=stand))
        print(f"{name}: {kind} зал {int(gym)} двор {front} сдвиг {best[4]},{best[5]} м, до дороги {to_road(yaw,x,z):.0f} м, снято своих деталей {int(rest.sum())}, троп через здание {sum(l.intersects(solid) for l in feet[feet_tree.query(solid,'intersects')])}")
    cut=sorted({int(i)+1 for s in out for i in feet_tree.query(s['_solid'],'intersects')} | {int(i)+1 for s in out if s['front']==2 for i in feet_tree.query(s['_place'],'intersects')})      # тропинки людей сквозь школу
    # прячем: остатки старых корпусов и всё, что выше земли на месте новой школы
    rows=[P]+[solids(ROOT/'assets'/k,None) for k in('map','districts')];parts=[P[np.concatenate([s['_rest'] for s in out])][:,[3,7,11]]]
    ghost=cKDTree(P[:,[3,7,11]])
    for R in rows:
        po,_=outline(R);h=np.abs(R[:,4:7]).sum(1)/2;t=cKDTree(R[:,[3,11]]);wide=np.abs(po-R[:,None,[3,11]]).max((1,2))
        for s in out:
            k=np.array(t.query_ball_point((s['x'],s['z']),80),int);k=k[(R[k,7]+h[k]>s['y']+.17)&((wide[k]<40)|(R is not P)&(wide[k]<90)&(R[k,7]-h[k]>s['y']+2)&shapely.within(shapely.points(R[k][:,[3,11]]),s['_solid']))];g=shapely.make_valid(shapely.polygons(po[k]))
            parts.append(R[k[shapely.intersects(g,s['_solid'].buffer(.25))|(shapely.intersects(g,s['_place'])&(R[k,7]+h[k]>.3))]][:,[3,7,11]])
            if R is not P:                          # твёрдые двойники и невидимые стены старых корпусов
                m=shapely.intersects(g,s['_mine'].buffer(.3))&shapely.within(shapely.centroid(g),s['_mine'].buffer(1.5))&(R[k,7]+h[k]>.6)
                if s['_stand'] is not None:m&=~shapely.within(g,s['_stand'].buffer(2))
                parts.append(R[k[m]][:,[3,7,11]])
                # невидимые коробки на дорожке к главному входу
                m=(ghost.query(R[k][:,[3,7,11]],distance_upper_bound=.06)[0]>.06)&shapely.intersects(g,rect(s['x'],s['z'],s['yaw'],-4,4,WIDTH/2,WIDTH/2+24))&(R[k,7]+h[k]<s['y']+4.5)&(wide[k]<10);parts.append(R[k[m]][:,[3,7,11]])
    parts=np.unique(np.round(np.concatenate(parts),3),axis=0)
    signs=[]
    for k in('map','districts'):
        for c in json.load(open(ROOT/'assets'/k/'extra.json',encoding='utf-8')).values():
            for q in c.get('signs',[]):
                p=shapely.Point(q['pos'][0],q['pos'][2])
                if any(s['_mine'].distance(p)<2.5 or s['_place'].distance(p)<.5 for s in out):signs.append(q['pos']);print('вывеска снята:',q['text'])
    print('школ',len(out),'троп закрыто',len(cut),'деталей спрятано',len(parts),'вывесок',len(signs),'не встали',left)
    if dry:return out
    data=dict(schools=[{k:v for k,v in s.items() if k[0]!='_'} for s in out],parts=parts.tolist(),signs=signs,foot=cut)
    OUT.write_text(json.dumps(data,ensure_ascii=False,separators=(',',':')),encoding='utf-8');return out

if __name__=='__main__':main('--dry' in sys.argv)
