#!/usr/bin/env python3
"""Новые дома вместо старых: пишет assets/blocks/places.json и снимает детали старых домов из assets/map и assets/districts.
Высокие дома (план 21, тип U) остаются как у Умара: здесь только их строка в places.json, окна и подъезды добавляет own_houses.py.
Шаг build_streets.py сразу после houses.py. Всё считается по P.npy и own.npy (чистая карта), поэтому повторный запуск даёт то же самое.
  python tools/port/blocks.py [папка проекта] [--dry]      --dry: только посчитать и напечатать, assets не меняется"""
import sys,json,math,struct,pathlib,collections,zlib,pickle,re
for _s in(sys.stdout,sys.stderr):_s.reconfigure(encoding='utf-8',errors='replace')
ROOT=pathlib.Path(__file__).resolve().parents[2]
TYPES=('P5','K4','D8','S')           # дома, которые заменяются моделью
OWN=('G7','N')                       # план 21: дом Умара остаётся, в places.json тип U; окна и подъезды добавляет own_houses.py
SECTIONED=('P5',)                    # подъезды по секциям
BLDG=re.compile(r'/(DetailedBuildings|Buildings|Landmarks)/(Bldg_\d+|s\d+_b\d+)(/|$)')     # дома старой карты
CELL,AROUND,GROUND,DEFAULT=192,2.2,.25,(226,219,203)
SEC,SEC_MIN,SEC_MAX,WIDE=17.4,14.,21.,22.      # секция, её допустимая длина; шире WIDE это не дом-пластина (школ это не касается)
TOWER_X,TOWER_Z,TOWER_FREE=5.2,5.7,6.   # башня вдоль и поперёк дома; сколько должно быть свободно за торцом
TOWERED=('K4','D8')
LONG,LONG_MID,JOIN=60.,80.,8.      # м: башни на обоих торцах; ещё вход посередине; зазор между корпусами одного дома
STEPS=1.8                       # м: ступени на галерею выступают во двор
CLEAR_W,CLEAR_OUT,TREE_FREE=1.8,6.,1.5      # перед дверью: полоса, из которой убираем заборы, ворота, столбы; дерево не ближе TREE_FREE от неё
WAY_W,WAY_OUT,Y0=.8,3.,.08      # проход от двери, который должен быть свободен, и обычная высота двери

def houses():return json.load(open(ROOT/'docs/plan16/houses.json',encoding='utf-8'))

def sections(h):
    """число подъездов: из houses.json, а если секция выходит короче SEC_MIN или длиннее SEC_MAX, ближайшее к SEC.
    Дома длиной 21-28 м в пределы не помещаются ни с одним числом: берётся то, где растяжение меньше"""
    L,n=h['length'],h['sections']
    if h['type'] not in SECTIONED:return n                  # у них вход в башне, секций нет
    if n and SEC_MIN<=L/n<=SEC_MAX:return n
    return min(range(1,int(L/10)+2),key=lambda n:(not SEC_MIN<=L/n<=SEC_MAX,abs(math.log(L/n/SEC))))

def doors(h):
    """середины дверей вдоль дома (местная X модели), как у HouseKit и blocks_check.py"""
    if h['type']=='S':return [0.]                # у школы один вход посередине дворовой стены (SchoolKit.doors)
    if h.get('tower',0):return [x for x,_ in gallery_ways(h)]      # GalleryKit.doors
    n=h['sections'];s=h['length']/n;at=6.4*(s-2.6)/14.8+1.3-s/2-.61
    return [-h['length']/2+s*(i+.5)+(-at if i%2 else at) for i in range(n)]

def joined(new,types=TOWERED):
    """соседние корпуса на одной линии (двор в одну сторону, ширина и этажи те же, зазор до JOIN) -> одна строка на весь ряд.
    id первого корпуса по местной +X, h['ids']: все корпуса ряда"""
    ax=lambda h:((math.cos(h['yaw'])*h['yard'],-math.sin(h['yaw'])*h['yard']),(math.sin(h['yaw'])*h['yard'],math.cos(h['yaw'])*h['yard']))
    out=[h for h in new if h['type'] not in types];left=[h for h in new if h['type'] in types]
    while left:
        row=[left.pop(0)];u,v=ax(row[0]);a=row[0];pos=lambda h:(h['x']-a['x'])*u[0]+(h['z']-a['z'])*u[1]
        more=True
        while more:
            more=False
            for h in list(left):
                if h['type']!=a['type'] or h['floors']!=a['floors'] or abs(h['width']-a['width'])>.3:continue
                w=ax(h)[1]
                if w[0]*v[0]+w[1]*v[1]<.999 or abs((h['x']-a['x'])*v[0]+(h['z']-a['z'])*v[1])>.3:continue
                if any(-.5<abs(pos(h)-pos(o))-(h['length']+o['length'])/2<JOIN for o in row):row.append(h);left.remove(h);more=True
        row.sort(key=pos)
        if len(row)==1:out.append({**a,'ids':[a['id']]});continue
        x0=pos(row[0])-row[0]['length']/2;x1=pos(row[-1])+row[-1]['length']/2;m=(x0+x1)/2
        out.append({**row[0],'ids':[h['id'] for h in row],'x':round(a['x']+u[0]*m,2),'z':round(a['z']+u[1]*m,2),'length':round(x1-x0,2)})
    return out

def gallery_ways(h):
    """[(местная X, вид)] всех входов: 'door' дверь башни с земли, 'steps' ступени во двор 1,8 м (GalleryKit.doors и steps_x)"""
    t=h['tower'];L=h['length']/2
    l,r,mid=(t//10%10,t%10,t//100) if t>2 else ((abs(t),0,0) if t<0 else (0,max(t,1),0))
    a,b=-L+(TOWER_X if l==2 else 0),L-(TOWER_X if r==2 else 0);d=1.25 if h['type']=='K4' else 3.17;out=[]
    if l:out.append((a-d,'door'))
    if r:out.append((b+d,'door'))
    if mid:out.append(((a+b)/2,'steps'))
    return out

def tower_field(h,free,mid=True):
    """поле tower длинного дома; free(1 или -1): снаружи этого торца (+X, -X) можно поставить башню; mid: ступеням посередине есть место"""
    l,r=(1 if free(-1) else 2),(1 if free(1) else 2)
    return 100*(h['length']>=LONG_MID and mid)+10*l+r

def middle(h,free):
    """местная X ступеней посередине длинного дома"""
    g=dict(h,tower=100+tower_field(dict(h,length=0),free));return next(x for x,k in gallery_ways(g) if k=='steps')

def ends(h):
    """торцы (+1/-1 по местной X), снаружи которых стоит башня"""
    t=h.get('tower',0)
    if abs(t)<=2:return [t] if abs(t)==1 else []
    return [e for e,k in((-1,t//10%10),(1,t%10)) if k==1]

def files(h):
    """файлы районов, из которых собран дом: у ряда корпусов их может быть два"""
    return sorted({i.split(':')[0].split('/')[0] for i in h.get('ids',[h['id']])})

def tower_poly(h,end,far):
    """место за торцом end (+1/-1 по местной X модели) длиной far в полосе башни"""
    import shapely
    u=(math.cos(h['yaw'])*h['yard'],-math.sin(h['yaw'])*h['yard']);v=(math.sin(h['yaw'])*h['yard'],math.cos(h['yaw'])*h['yard'])
    a0,b1=h['length']/2,h['width']/2
    return shapely.Polygon([(h['x']+u[0]*end*a+v[0]*b,h['z']+u[1]*end*a+v[1]*b) for a,b in((a0,b1-TOWER_Z),(a0+far,b1-TOWER_Z),(a0+far,b1),(a0,b1))])

def school_front(h,signs):
    """X второй двери школы на стороне -Z (SchoolKit, front) или None. Нужна, когда главная вывеска висит на этой стороне,
    а не над дворовой дверью. X ровно под вывеской, не ближе 3,6 м к торцу (кабинеты SchoolKit обтекают проход сами)"""
    u=(math.cos(h['yaw'])*h['yard'],-math.sin(h['yaw'])*h['yard']);v=(math.sin(h['yaw'])*h['yard'],math.cos(h['yaw'])*h['yard'])
    L,W=h['length']/2,h['width']/2;found=[]
    for s in signs:
        dx,dz=s['pos'][0]-h['x'],s['pos'][2]-h['z'];a,b=dx*u[0]+dz*u[1],dx*v[0]+dz*v[1]
        face=s['normal'][0]*v[0]+s['normal'][2]*v[1]
        if s['w']>=3 and 'SPORT' not in s['text'] and abs(a)<L and W-.8<abs(b)<W+8 and face*b>0 and abs(face)>.9:found.append((b>0,s['w'],a))
    if not found or any(f[0] for f in found):return None
    a=max(found,key=lambda f:f[1])[2];edge=L-3.6
    return round(float(max(-edge,min(edge,a))),2) if edge>0 else None

def school_bays(h):
    """X оконных пролётов стороны -Z, где может стоять вторая дверь школы"""
    L=h['length']/2
    # кабинеты и проход как в SchoolKit.layout: 0.25 стена, 2.44 клетка, 9 м кабинет, 0.15 перегородка, 1.0 половина прохода
    xa=-(L-.25-2.44)+.2;lo,hi=xa+1.15,-xa-1.15
    if -2*xa>=9:lo=xa+9+1.3
    if -2*xa>=18.2:hi=-xa-9-1.3
    n=max(1,int(h['length']/3+.5))
    if n%2==0:n+=1 if h['length']/n>3 else -1
    bay=h['length']/n
    return [round(x,2) for x in(-L+bay*(i+.5) for i in range(n)) if lo<=x<=hi]

def front_field(h):
    """последнее поле строки places.json: X второй двери; 1000+X, когда дворовой нет; 2000, когда дверей нет (school_kit.gd)"""
    if h.get('noyard'):return [round(1000+h['front'],2) if 'front' in h else 2000.]
    return [h['front']] if 'front' in h else []

def way(h,d,side=1,WAY_W=WAY_W,WAY_OUT=WAY_OUT):
    """проход WAY_W x WAY_OUT перед дверью в точке d по местной X; side=-1: дверь на стороне -Z"""
    import shapely
    u=(math.cos(h['yaw'])*h['yard'],-math.sin(h['yaw'])*h['yard']);v=(math.sin(h['yaw'])*h['yard'],math.cos(h['yaw'])*h['yard']);w=h['width']/2
    return shapely.Polygon([(h['x']+u[0]*a+v[0]*b,h['z']+u[1]*a+v[1]*b) for a,b in((d-WAY_W/2,side*(w+.05)),(d+WAY_W/2,side*(w+.05)),(d+WAY_W/2,side*(w+WAY_OUT)),(d-WAY_W/2,side*(w+WAY_OUT)))])

def body_poly(h):
    """место дома без башни"""
    import shapely
    u=(math.cos(h['yaw'])*h['length']/2,-math.sin(h['yaw'])*h['length']/2);v=(math.sin(h['yaw'])*h['width']/2,math.cos(h['yaw'])*h['width']/2)
    return shapely.Polygon([(h['x']+a*u[0]+b*v[0],h['z']+a*u[1]+b*v[1]) for a,b in((-1,-1),(1,-1),(1,1),(-1,1))])

def towers(new,all_,street,hit,hard):
    """ставит h['tower']: длинному дому tower_field, короткому ±1 башня снаружи торца, ±2 внутри длины (снаружи нигде не свободно), 0 башни нет.
    Свободно: TOWER_FREE м без дороги, тротуара, других домов и уже поставленных башен.
    Из свободных берётся торец, где от двери можно пройти (hit(площадь) говорит, занята ли она) и башня не в чужом здании.
    hard(дом, площадь): там стоит то, что сборка не снимает. Сначала ищется дверь, перед которой свободно CLEAR_OUT м, и только потом WAY_OUT. Возвращает поставленные башни"""
    import shapely
    box={o['id']:body_poly(o) for o in all_}
    lane=lambda h:[way(h,d,1,2*WAY_W,CLEAR_OUT) for d in doors(h)]
    placed,ways=[],[p for h in new if h['type'] in SECTIONED for p in lane(h)]      # башни и проходы от дверей уже решённых домов
    for h in new:
        h['tower']=0
        if h['type'] not in TOWERED:continue
        near=[box[o['id']] for o in all_ if o['id']!=h['id'] and math.hypot(o['x']-h['x'],o['z']-h['z'])<(math.hypot(o['length'],o['width'])+h['length']+h['width'])/2+TOWER_FREE+1]
        out=[e for e in(1,-1) if all(tower_poly(h,e,TOWER_FREE).intersection(g).area<.5 for g in[street,*near,*placed]) and not any(tower_poly(h,e,TOWER_X).intersects(g) for g in ways)]
        if h['length']>=LONG:                                  # башня с каждого торца
            def free(e):
                if e not in out:return False
                h['tower']=e;p=way(h,doors(h)[0]);return not(hit(p) or any(p.intersection(g).area>.005 for g in[*near,*placed]) or hit(tower_poly(h,e,TOWER_X)))
            m=way(h,middle(h,free),1,WAY_W,STEPS+1.2);h['tower']=tower_field(h,free,not hard(h,m) and all(m.intersection(g).area<.005 for g in[*near,*placed]));placed+=[tower_poly(h,e,TOWER_X) for e in ends(h)];ways+=lane(h);continue
        best=None
        for far,t in[(far,t) for far in(CLEAR_OUT,WAY_OUT) for t in out+[2,-2]]:
            h['tower']=t;p=way(h,doors(h)[0],1,WAY_W,far)
            if hit(p) or any(p.intersection(g).area>.005 for g in[*near,*placed]):continue
            if abs(t)==2 or not hit(tower_poly(h,t,TOWER_X)):best=t;break
            if best is None and far==WAY_OUT:best=t
        h['tower']=best if best is not None else(out[0] if out else 2)
        ways+=lane(h)
        if abs(h['tower'])==1:placed.append(tower_poly(h,h['tower'],TOWER_X))
    return placed

def replaced():
    """дома, которые строятся заново: houses.py их не трогает"""
    return [{**h,'sections':sections(h)} for h in houses() if h['type'] in TYPES and (h['type']=='S' or h['width']<=WIDE)]

def owned():
    """высокие дома, которые остаются как у Умара (или как после houses.py, если дом старой карты)"""
    return [{**h,'type':'U','tower':0} for h in houses() if h['type'] in OWN]

def main():
    import numpy as np,shapely
    from scipy.spatial import cKDTree
    sys.path.insert(0,str(ROOT/'tools/port/streets_lib'))
    from raster import City,load,srgb,outline
    from friend import houses as friend_parts
    import load as assets
    args=[a for a in sys.argv[1:] if a!='--dry'];dry='--dry' in sys.argv;DST=pathlib.Path(args[0]) if args else ROOT
    P,cl=load();own=np.load(ROOT/'tools/port/streets_lib/cache/own.npy',allow_pickle=True)
    all_,new=houses(),replaced();ids={h['id'] for h in new};new=joined(new)
    row={h['id']:h for h in new};inner={i for h in new for i in h.get('ids',[])}-set(row);all_=[row.get(h['id'],h) for h in all_ if h['id'] not in inner]      # ряд корпусов это один дом
    file_=np.array([o.split(':')[0] if ':' in o else '' for o in own],object)
    bldg=collections.defaultdict(list)
    for i,o in enumerate(own):
        a=o.split('/')
        if len(a)>2:bldg[a[0]+'/'+a[2]].append(i)
    friends=np.array([('_uylar' in o.split(':')[0]) if ':' in o else (o=='?' and P[i,19]>0) for i,o in enumerate(own)])
    old=friend_parts(own,P)|np.array([bool(BLDG.search(str(o))) for o in own])     # все дома, для земли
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
    town=pickle.load(open(ROOT/'tools/port/streets_lib/cache/street.pkl','rb'));walk,road=town['street'],town['road'];shapely.prepare(walk);shapely.prepare(road)
    def in_tower(h,q):
        """насколько точка вне наружной башни (<=0 внутри); без башни далеко"""
        a,b=local(h,q);out=np.full(np.shape(q)[:-1],1e9)
        for e in ends(h):out=np.minimum(out,np.maximum(np.abs(a-h['yard']*e*(h['length']/2+TOWER_X/2))-TOWER_X/2,np.abs(b-(h['width']-TOWER_Z)/2)-TOWER_Z/2))
        return out
    gone=np.zeros(len(P),bool);mine={};shops={}
    def details(h):
        """номера деталей P, из которых собран дом h (без скамеек у двора и чужих домов вплотную)"""
        L,W=h['length']/2,h['width']/2;r=math.hypot(L+AROUND,W+AROUND)
        if '/' in h['id']:
            # дом старой карты: кроме его папки снимается дом друга, построенный на том же месте (его файла может не быть в houses.json)
            idx=np.array(TP.query_ball_point((h['x'],h['z']),r),int);idx=idx[friends[idx]]
            idx=np.union1d(np.array(bldg.get(h['id'],[]),int),idx[outside(h,xz[idx])<=.9]).astype(int)
        else:
            idx=np.array(TP.query_ball_point((h['x'],h['z']),r),int);idx=idx[np.isin(file_[idx],files(h))|((own[idx]=='?')&(P[idx,19]>0))]     # '?': безымянные детали района, там и сами корпуса
            out=outside(h,xz[idx]);idx=idx[out<=AROUND];out=outside(h,xz[idx]);keep=np.zeros(len(idx),bool)
            keep|=(out>.9)&(top[idx]<1.2)&(np.maximum(size[idx,0],size[idx,2])<2.5)          # скамейки и урны во дворе
            for o in others:                                                                 # чужой дом вплотную не трогаем
                if math.hypot(o['x']-h['x'],o['z']-h['z'])<r+math.hypot(o['length'],o['width'])/2:keep|=(out>0)&(outside(o,xz[idx])<=0)
            if h['type']=='S':
                # переходы между корпусами друга: снаружи всех корпусов школы и не дальше 6 м сразу от двух
                O=np.array([outside(o,xz[idx]) for o in new if o['type']=='S' and o['id'].split(':')[0]==h['id'].split(':')[0]])
                keep|=(O.min(0)>.3)&((O<6).sum(0)>=2)
                for s in signs:                                                          # щит под вывеской школы
                    n,up=np.array(s['normal'],float),np.array(s['up'],float);d=P[idx][:,[3,7,11]]-s['pos']
                    keep|=((np.abs(d@np.cross(up,n))<=s['w']/2+.4)&(np.abs(d@up)<=s['h']/2+.4)&(d@n>=-.8)&(d@n<=.2)
                           &(top[idx]-low[idx]<=s['h']+1.2)
                           &(size[idx].max(1)>=.7*s['w'])&(size[idx].max(1)<=1.6*s['w']+2))     # щит длинный, рамы окон за ним не щит
            idx=idx[~keep]
        return idx
    for h in new:mine[h['id']]=details(h)
    # детали домов U: не снимаются. На стыке с новым домом деталь у того, к чьей стене она ближе: обрезок старого торца снимается вместе со своим домом
    keep=owned();own_parts=[];taken=np.zeros(len(P),bool)
    for i in mine.values():taken[i]=True
    for h in keep:
        i=details(h) if '/' not in h['id'] else np.array(bldg.get(h['id'],[]),int);c=i[taken[i]]
        if len(c):
            u=np.abs(outside(h,xz[c]));n=np.min([np.where(np.isin(c,mine[o['id']]),np.abs(outside(o,xz[c])),99.) for o in new if math.hypot(o['x']-h['x'],o['z']-h['z'])<200],0);i=np.setdiff1d(i,c[n<u])
        own_parts.append(i)
    own_parts=np.unique(np.concatenate(own_parts))
    # что останется стоять: по этому выбирается место башни и сторона входа в школу
    assets.A=DST/'assets';now=assets.visible()[0]
    key=lambda a:[tuple(k) for k in np.round(a[:,[3,7,11]]*20).astype(int).tolist()]
    present=set(key(now));present=np.array([k in present for k in key(P)])
    cut_by_streets=np.zeros(len(P),bool);f=ROOT/'tools/port/streets_lib/cache/drop.npy'
    if f.exists():d=np.load(f);cut_by_streets[d[d<len(P)]]=True
    back=own_parts[~present[own_parts]&~cut_by_streets[own_parts]]                     # прошлая сборка их сняла: на чистой карте таких 0
    print('домов U',len(keep),'их деталей',len(own_parts),'из них нет в нынешней сборке, вернутся',len(back));present[back]=True
    poly,area=outline(P)
    base=np.zeros(len(P),bool)
    for i in mine.values():base[i]=True
    stay=np.flatnonzero(present&~base&(top>Y0+.35)&(low<Y0+2.)&(P[:,15]>.3)&(area>.02)&(area<4000))
    stay_poly=shapely.polygons(poly[stay]);stay_tree=shapely.STRtree(stay_poly)
    # старые ступени крыльца ниже stay: робот и игрок о них спотыкаются
    low_step=np.flatnonzero(present&~base&(top>Y0+.05)&(top<=Y0+.35)&(low<Y0)&(P[:,15]>.3)&(size.max(1)<=12)&(np.minimum(size[:,0],size[:,2])<=1.)&(area>.02))
    step_poly=shapely.polygons(poly[low_step]);step_tree=shapely.STRtree(step_poly)
    def leftover(h,i,side=1):
        """низкое крыльцо или мелочь из файла самого дома: перед новой дверью её снимаем"""
        if '/' in h['id'] or not(file_[i] in files(h) or (own[i]=='?' and P[i,19]>0)):return False
        wide=max(size[i,0],size[i,2])
        if h['type']=='S' and side*local(h,xz[i])[1]<h['width']/2+.3:return False      # щиты и переходы у самой стены
        return (top[i]<=Y0+1.3 and wide<=20) or (wide<6 and top[i]<Y0+3.5)
    def yard_thing(h,i,side=1):
        """чужая мелочь перед дверью: забор, ворота, столб, лавка. Стены домов, навесы и вывески не трогаем"""
        thin,wide=sorted((size[i,0],size[i,2]))
        if h['type']=='S' and thin<.2 and wide>=14 and size[i,1]<1.3 and top[i]<Y0+1.8 and side*local(h,xz[i])[1]>=h['width']/2+.3:return True      # длинный низкий забор поперёк двора школы
        if old[i] and not(max(size[i,0],size[i,2])<2.5 and top[i]<Y0+1.5) or side*local(h,xz[i])[1]<h['width']/2+.3:return False
        return low[i]<Y0+1.9 and thin<.6 and wide<14 or wide<3 and top[i]<Y0+3.
    loose=lambda h,i,side=1:leftover(h,i,side) or yard_thing(h,i,side)
    sign=lambda i:max(size[i,0],size[i,2])<3 and top[i]<Y0+3.2      # вывеска или урна соседа: со ступеней её снимаем
    def hit_by(h,side=1):
        return lambda p:any(stay_poly[j].intersection(p).area>.005 and not loose(h,stay[j],side) for j in stay_tree.query(p,'intersects'))
    built=towers(new,all_,shapely.union_all([walk,road]),lambda p:any(stay_poly[j].intersection(p).area>.05 for j in stay_tree.query(p,'intersects')),
        lambda h,p:any(stay_poly[j].intersection(p).area>.005 and not loose(h,stay[j]) and not sign(stay[j]) for j in stay_tree.query(p,'intersects')))
    for h in new:                        # подъезды упираются в соседний дом, а с другой стороны свободно: двор там
        if h['type'] not in SECTIONED:continue
        if len(SX):
            a,b=local(h,SX)
            if ((np.array([q['pos'][1] for q in signs])<4.5)&(np.abs(a)<h['length']/2+1)&(b>-h['width']/2-3)&(b<.8-h['width']/2)).any():continue      # с другой стороны магазины: подъездам там не место
        rest=[body_poly(o) for o in all_ if o['id']!=h['id'] and math.hypot(o['x']-h['x'],o['z']-h['z'])<150]+built
        def closed():return sum(hit_by(h)(p) or any(p.intersection(g).area>.005 for g in rest) for p in(way(h,d,1,WAY_W,CLEAR_OUT) for d in doors(h)))
        n=closed()
        if not n:continue
        h['yard']*=-1;m=closed()
        if m<n:print('двор с другой стороны',h['id'],'закрытых подъездов',n,'->',m)
        else:h['yard']*=-1;print('подъезды закрыты с обеих сторон',h['id'],n,m)
    for h in new:                        # школа, у которой перед дверью чужой корпус, а с другой стороны свободно
        if h['type']!='S':continue
        rest=[body_poly(o) for o in new if o is not h]
        def shut():
            p=way(h,0.,1,WAY_W,CLEAR_OUT);return hit_by(h)(p) or any(p.intersection(g).area>.005 for g in rest)      # на все 6 м, а не на 3
        if not shut():continue
        h['yard']*=-1
        if shut():h['yard']*=-1
    for h in new:                        # дверь под вывеской, когда вывеска на другой стороне от двора
        if h['type']!='S':continue
        x=school_front(h,signs)
        if x is None:continue
        p=way(h,x,-1)
        if any(p.intersection(body_poly(o)).area>.005 for o in new if o is not h):
            print('под вывеской двери нет, вплотную другой корпус:',h['id']);continue
        h['front']=x
    lost=[]
    for h in new:                        # в каждую школу должна вести хоть одна свободная дверь: если обе закрыты, ищем другой пролёт
        if h['type']!='S':continue
        rest=[body_poly(o) for o in all_ if o['id']!=h['id'] and math.hypot(o['x']-h['x'],o['z']-h['z'])<150]
        free=lambda d,side:(lambda p:not hit_by(h,side)(p) and all(p.intersection(g).area<.005 for g in rest))(way(h,d,side,WAY_W,CLEAR_OUT))      # и дальше 3 м: длинный забор закрывает двор целиком
        h['noyard']=not free(0.,1)                # дворовую дверь не открыть: её не будет (SchoolKit.yard_door)
        if not h['noyard'] or 'front' in h and free(h['front'],-1):continue
        xs=[x for x in school_bays(h) if free(x,-1)]
        if xs:h['front']=min(xs,key=lambda x:abs(x-h.get('front',0.)));print('дверь в другом пролёте',h['id'],h['front'])
        else:lost.append(h['id']);h.pop('front',None)      # ни одной двери
    print('ШКОЛЫ БЕЗ ВХОДА',lost)
    # корпус без входа не ошибка, если рядом открыт другой корпус этой же школы (как в tools/check_doors.gd)
    shut=[(h['id'],round(h['x']),round(h['z'])) for h in new if h['id'] in lost and not any(o['type']=='S' and o['id'] not in lost
          and o['id'].split(':')[0]==h['id'].split(':')[0] and math.hypot(o['x']-h['x'],o['z']-h['z'])<80 for o in new)]
    if shut:raise SystemExit(f'СТОП: в школу не войти (корпус, x, z): {shut}')
    paths=[];foreign={}
    for h in new:
        L,W=h['length']/2,h['width']/2;r=math.hypot(L+AROUND,W+AROUND);idx=mine[h['id']]
        if ends(h):
            # то из файла этого дома, что стоит на месте башни
            more=np.array(TP.query_ball_point((h['x'],h['z']),r+TOWER_X),int)
            more=more[np.isin(file_[more],files(h))&(in_tower(h,xz[more])<=.2)]
            idx=np.union1d(idx,more).astype(int)
        for d,side in[(d,1) for d in doors(h) if not h.get('noyard')]+([(h['front'],-1)] if 'front' in h else []):
            p=way(h,d,side,CLEAR_W,CLEAR_OUT);paths.append(p);q=way(h,d,side,CLEAR_W,WAY_OUT+(STEPS if h['tower'] and (d,'steps') in gallery_ways(h) else 0))
            idx=np.union1d(idx,[stay[j] for j in stay_tree.query(p,'intersects') if stay_poly[j].intersection(p).area>.005 and (yard_thing(h,stay[j],side) or stay_poly[j].intersects(q) and leftover(h,stay[j],side))]).astype(int)
            idx=np.union1d(idx,[low_step[j] for j in step_tree.query(q,'intersects') if file_[low_step[j]] in files(h)]).astype(int)
            if h['tower'] and (d,'steps') in gallery_ways(h):      # вывеска соседа прямо на ступенях
                q=way(h,d,side,CLEAR_W,STEPS+.4);idx=np.union1d(idx,[stay[j] for j in stay_tree.query(q,'intersects') if stay_poly[j].intersection(q).area>.005 and sign(stay[j])]).astype(int)
        inside=stay[outside(h,xz[stay])<=-.3];inside=inside[~old[inside]&(np.maximum(size[inside,0],size[inside,2])<14)&(half[inside]<2.5)]      # навес или лавка улицы внутри нового дома
        if len(inside):foreign[h['id']]=len(inside);idx=np.union1d(idx,inside).astype(int)
        if len(h.get('ids',[]))>1:                 # между корпусами ряда теперь дом: забор, ворота и лавки оттуда уходят
            gap=stay[outside(h,xz[stay])<=.2];idx=np.union1d(idx,gap[~old[gap]&(np.maximum(size[gap,0],size[gap,2])<14)]).astype(int);paths.append(body_poly(h))
        idx=idx[top[idx]>=GROUND]
        # магазины 1-го этажа со стороны дороги: вывески и всё под ними остаются
        zones=[]
        if len(SX) and h['type']!='S':             # у школы нет магазинов, её вывески висят выше щитами
            a,b=local(h,SX)
            for j in np.flatnonzero((np.abs(a)<L+1)&(b<-(W-.8))&(b>-(W+3))):
                if signs[j]['pos'][1]<4.5:zones.append((a[j],signs[j].get('w',2)/2+1.5))
        if zones:
            a,b=local(h,xz[idx]);shop=np.zeros(len(idx),bool)
            for c,w in zones:shop|=(np.abs(a-c)<w)&(b<-(W-.3))&(top[idx]<4.6)
            idx=idx[~shop]
        idx=np.setdiff1d(idx,own_parts)            # дом U рядом не трогаем
        gone[idx]=True;mine[h['id']]=idx;shops[h['id']]=zones
    # земля у входа: по оставшемуся полу в 1,5 м перед дворовой стеной
    # земля без домов, без снятого выше и без старых тротуаров, которые уже убрали улицы: иначе дом встаёт на то, чего нет
    ct=City(P[present&~(old|gone)],cl)
    cells=collections.defaultdict(list);empty=[]
    for h in new:
        u=np.array([math.cos(h['yaw']),-math.sin(h['yaw'])]);v=np.array([math.sin(h['yaw']),math.cos(h['yaw'])])*h['yard']
        xs,side=([h['front']],-1) if h.get('noyard') and 'front' in h else (doors(h),1)
        step=np.array([h['tower']!=0 and (x,'steps') in gallery_ways(h) for x in xs]);q=np.array([h['x'],h['z']])+u*h['yard']*np.array(xs)[:,None]+v*side*(h['width']/2+.4+STEPS*step)[:,None]     # перед каждой дверью, у ступеней перед нижней
        H=np.maximum(ct.at(q[:,0],q[:,1])[3],0.)
        H=np.where(shapely.contains_xy(walk,q[:,0],q[:,1])&~shapely.contains_xy(road,q[:,0],q[:,1]),np.maximum(H,.303),H)
        y=float(max(sorted(set(H.tolist())),key=lambda v:((np.abs(H-v-.08)<=.19)*(1+~step)).sum())+.08)  # высота одна на дом: та, что подходит большинству дверей, дверь важнее ступеней
        idx=mine[h['id']];col=collections.Counter()
        for i in idx[outside(h,xz[idx])<=.3]:
            s=sorted(size[i])
            if 2*half[i]>2 and s[2]>2:col[tuple(int(round(float(c))) for c in srgb(P[i,12:15]))]+=s[2]*2*half[i]
        rgb=col.most_common(1)[0][0] if col else DEFAULT
        if h['type']=='D8':rgb=(228,228,224) if h['id'].startswith('vosxod') else (230,218,186)    # белые стены Восхода, кремовая плитка общежитий
        if not len(idx):empty.append(h['id'])
        cells['%d_%d'%(math.floor(h['x']/CELL),math.floor(h['z']/CELL))].append(
            [h['id'],h['type'],h['x'],round(y,3),h['z'],h['yaw'],h['length'],h['width'],h['floors'],h['sections'],h['yard'],*rgb,zlib.crc32(h['id'].encode())%65536,h['tower'],*front_field(h)])
    for h in keep:                       # высота земли у длинной стороны двора; точнее по дверям её поставит own_houses.py
        u=np.array([math.cos(h['yaw']),-math.sin(h['yaw'])]);v=np.array([math.sin(h['yaw']),math.cos(h['yaw'])])*h['yard'];n=max(2,int(h['length']/6))
        q=np.array([h['x'],h['z']])+u*np.linspace(-h['length']/2+2,h['length']/2-2,n)[:,None]+v*(h['width']/2+1.)
        y=float(np.median(np.maximum(ct.at(q[:,0],q[:,1])[3],0.)))+.08
        cells['%d_%d'%(math.floor(h['x']/CELL),math.floor(h['z']/CELL))].append(
            [h['id'],'U',h['x'],round(y,3),h['z'],h['yaw'],h['length'],h['width'],h['floors'],1,h['yard'],*DEFAULT,zlib.crc32(h['id'].encode())%65536,0])
    print('домов',len(new),'снято деталей',int(gone.sum()),'с магазинами',sum(bool(z) for z in shops.values()),'без старых деталей',len(empty),empty[:5])
    bad=[(h['id'],round(h['length']/h['sections'],1)) for h in new if h['type'] in SECTIONED and not SEC_MIN<=h['length']/h['sections']<=SEC_MAX]
    print('секций вне %d-%d м:'%(SEC_MIN,SEC_MAX),len(bad),bad[:5])
    print('по типам',dict(collections.Counter(h['type'] for h in new+keep)))
    print('школы без дворовой двери',[(h['id'],front_field(h)[0]) for h in new if h.get('noyard')])
    print('школы с дверью под вывеской',[(h['id'],h['front']) for h in new if 'front' in h])
    print('ряды корпусов',[(h['ids'],h['length'],h['tower']) for h in new if len(h.get('ids',[]))>1])
    print('башни (тип, поле tower)',sorted(collections.Counter((h['type'],h['tower']) for h in new if h['tower']).items()))
    print('чужих вещей внутри домов снято',sum(foreign.values()),foreign)
    if dry:return
    # вырезать из кусков карты по середине детали
    T=cKDTree(P[gone][:,[3,7,11]]) if gone.any() else None
    kept=cKDTree(P[~gone][:,[3,7,11]])
    Y={r[0]:r[3] for c in cells.values() for r in c};B=[(h,Y[h['id']]) for h in new]      # только заменённые дома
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
                c=r[:,[3,7,11]].astype(float)+org;far=T.query(c,distance_upper_bound=.06)[0]
                # .06: двойник снятой детали со сдвигом в несколько сантиметров, которого нет в чистой карте
                q=(far<.01)|((far<.06)&(kept.query(c,distance_upper_bound=.01)[0]>=.01))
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
                        if min(outside(h,c[i,[0,2]]),in_tower(h,c[i,[0,2]]))<=.3 and tall[i]>y+.35:q[i]=True;break
                if q.any():ch=True;cut[1]+=int(q.sum());sol=sol[~q]
            if ch:f.write_bytes(b'NVM1'+struct.pack('<2I',g2,len(sol))+bytes(out)+sol.tobytes())
    # кондиционеры, балконы и трубы старого генератора на этих домах
    # деревья не ближе TREE_FREE к проходу
    f=DST/'assets/map/green.json';G=json.load(open(f,encoding='utf-8'));near_door=shapely.union_all(paths).buffer(TREE_FREE);shapely.prepare(near_door);n0=n1=0
    for c in G['chunks'].values():
        k=[t for t in c['t'] if not shapely.contains_xy(near_door,t[1],t[3])];n0+=len(c['t']);n1+=len(k);c['t']=k
    json.dump(G,open(f,'w',encoding='utf-8'),ensure_ascii=False,separators=(',',':'));print('деревьев от дверей убрано',n0-n1)
    # предметы и точки жителей новых районов (tools/district_life.py) тоже не стоят у дверей
    f=DST/'assets/data/district_life.json'
    if f.exists():
        D=json.load(open(f,encoding='utf-8'));n0=len(D['objects'])
        D['objects']=[o for o in D['objects'] if o.get('at') or not shapely.contains_xy(near_door,o['p'][0],o['p'][2])];print('предметов от дверей убрано',n0-len(D['objects']))
        if n0!=len(D['objects']):json.dump(D,open(f,'w',encoding='utf-8'),ensure_ascii=False,separators=(',',':'))
    det=json.load(open(DST/'assets/map/details.json',encoding='utf-8'));R=np.frombuffer((DST/'assets/map/details.nvd').read_bytes(),'<f4').reshape(-1,8)
    spots=[]
    for h,_ in B:
        u=np.array([math.cos(h['yaw']),-math.sin(h['yaw'])])*(h['length']/2+1.8);v=np.array([math.sin(h['yaw']),math.cos(h['yaw'])])*(h['width']/2+1.8);c=np.array([h['x'],h['z']])
        spots.append(shapely.Polygon([c-u-v,c+u-v,c+u+v,c-u+v]))
        spots+=[tower_poly(h,e,TOWER_X) for e in ends(h)]
    U=shapely.union_all(spots);shapely.prepare(U);chunks={};body=bytearray()
    for n,(a,k) in det['chunks'].items():
        r=R[a//32:a//32+k];r=r[~(shapely.contains_xy(U,r[:,1],r[:,3])&np.isin(r[:,0],(0,1,2,8)))];chunks[n]=[len(body),len(r)];body+=r.tobytes()
    det['chunks']=chunks;(DST/'assets/map/details.nvd').write_bytes(bytes(body));json.dump(det,open(DST/'assets/map/details.json','w',encoding='utf-8'),ensure_ascii=False,separators=(',',':'))
    (DST/'assets/blocks').mkdir(parents=True,exist_ok=True)
    json.dump({'cell':CELL,'cells':cells},open(DST/'assets/blocks/places.json','w',encoding='utf-8'),ensure_ascii=False,separators=(',',':'))
    print('вырезано из кусков',cut[0],'столкновений',cut[1])

if __name__=='__main__':
    main()
    if '--dry' not in sys.argv and not [a for a in sys.argv[1:] if a!='--dry']:
        sys.path.insert(0,str(ROOT/'tools/port'));import schools;schools.main()      # одна школа на месте старых корпусов (assets/blocks/schools.json)
