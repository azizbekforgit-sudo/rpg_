#!/usr/bin/env python3
"""План 13: светофоры ТОЛЬКО там, где они есть в Навои. Игру не запускает, интернет не нужен.
  python tools/signals_real.py         docs/plan13/real_lights.json + карта -> assets/data/signals.json и docs/plan13/SIGNALS.md
  python tools/signals_real.py --hide  все светофоры старой карты -> assets/data/signals_hide.json (что спрятать)
Добавить светофор: новая строка в real_lights.json (id, name, lat, lon, source), nodes не писать, найдёт сам. Потом запустить первую команду.
Места в метрах (x восток, z юг), углы как rotation.y: лицо модели смотрит в -Z.
junctions: {id, name, x, z, cycle, shift, plan, ways, walks}
  plan   [[с, свет A, свет B, пешеходам через A, пешеходам через B, что происходит]]; свет: green, blink, yellow, red, redyellow
  ways   подъезды машин: {link, dir, stop, phase, poles: [[x, z, yaw], ...]}; stop: м от конца связи до стоп-линии, там передний бампер
  mast   в каждом подъезде: [x, z, yaw, размер 1..3] столб светофора-арки, он на 4,6 м дальше стоп-линии; poles: старые места, на них не ставить
  walks  переходы: {phase: какую дорогу пересекает, a, b: концы [x, z], width, heads: [[x, z, yaw], [x, z, yaw]]}
zebras: [[x, z, yaw, ширина, id или 0]]; signs как раньше
foot: {close: [связи foot_graph убрать], nodes: [[x, z]], links: [[a, b, переход 0/1, id, фаза]]}; a, b: больше 0 узел foot_graph, меньше 0 новый узел (-1 первый)"""
import collections, json, math, pathlib, struct, sys
for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
ROOT = pathlib.Path(__file__).resolve().parents[1]; A = ROOT / 'assets/data'; DOC = ROOT / 'docs/plan13'; S = 0.28
LAT0, LON0 = 40.10332, 65.37386; KX, KZ = 111320 * math.cos(math.radians(LAT0)), 110540

class Roads:
    def __init__(s):
        g = json.load(open(A / 'road_graph.json', encoding='utf-8')); s.N = [None] + [(n[0] * S, n[1] * S, n[2], n[3]) for n in g['nodes']]
        s.L = [None] + [dict(a=l[0], b=l[1], fwd=l[2], back=l[3], w=l[4] * S, med=l[5] * S, speed=l[6]) for l in g['links']]; s.at = collections.defaultdict(list); s.grid = collections.defaultdict(set)
        for i, l in enumerate(s.L):
            if not l: continue
            s.at[l['a']].append(i); s.at[l['b']].append(i); a, b = s.N[l['a']], s.N[l['b']]; l['len'] = math.dist(a[:2], b[:2]); n = int(l['len'] // 20) + 1
            for k in range(n + 1): s.grid[int((a[0] + (b[0] - a[0]) * k / n) // 40), int((a[1] + (b[1] - a[1]) * k / n) // 40)].add(i)
    def width(s, l): return (l['fwd'] + l['back']) * l['w'] + l['med']
    def big(s, i): return s.L[i]['speed'] >= 1 or s.L[i]['w'] >= 2.9
    def near(s, x, z, r, only=None):
        """(расстояние, связь, доля) ближайшей связи"""
        best = (r, 0, 0); c = int(r // 40) + 1
        for cx in range(-c, c + 1):
            for cz in range(-c, c + 1):
                for i in s.grid.get((int(x // 40) + cx, int(z // 40) + cz), ()):
                    l = s.L[i]
                    if only and not only(i) or l['len'] < .5: continue
                    a, b = s.N[l['a']], s.N[l['b']]; t = min(1, max(0, ((x - a[0]) * (b[0] - a[0]) + (z - a[1]) * (b[1] - a[1])) / l['len'] ** 2))
                    d = math.hypot(x - a[0] - (b[0] - a[0]) * t, z - a[1] - (b[1] - a[1]) * t)
                    if d < best[0]: best = (d, i, t)
        return best
    def cross(s, x, z, r):
        """узел перекрёстка (3 и больше дорог, хотя бы две широкие) не дальше r"""
        best = (r, 0)
        for i in range(1, len(s.N)):
            n = s.N[i]
            if abs(n[0] - x) > r or abs(n[1] - z) > r or len(s.at[i]) < 3 or sum(s.big(k) for k in s.at[i]) < 2: continue
            d = math.hypot(n[0] - x, n[1] - z)
            if d < best[0]: best = (d, i)
        return best[1]
    def side(s, l, d):
        """м от оси связи до правого края по ходу d"""
        if l['fwd'] and l['back']: return l['med'] / 2 + (l['fwd'] if d > 0 else l['back']) * l['w']
        return s.width(l) / 2


def yaw(ux, uz): return math.atan2(-ux, -uz)   # -Z модели смотрит вдоль (ux, uz)

R = Roads(); REAL = {r['id']: r for r in json.load(open(DOC / 'real_lights.json', encoding='utf-8'))}; PR = collections.defaultdict(list)
for r in json.load(open(A / 'prop_index.json', encoding='utf-8')):
    if r[1] != 'traffic_light':
        for cx in {int((r[2]*S+e)//8) for e in (-.8, .8)}:
            for cz in {int((r[3]*S+e)//8) for e in (-.8, .8)}: PR[cx, cz].append((r[2]*S, r[3]*S))
F=json.load(open(A/'foot_graph.json',encoding='utf-8'));n=[None]+[(a[0]*S,a[2]*S) for a in F['nodes']]
RB=json.load(open(A/'road_blocks.json',encoding='utf-8'));closed=set(RB['foot'])
def hit(a,b,c,d):
    f=lambda p,q,r:(q[0]-p[0])*(r[1]-p[1])-(q[1]-p[1])*(r[0]-p[0])
    return f(a,b,c)*f(a,b,d)<0 and f(c,d,a)*f(c,d,b)<0
G=collections.defaultdict(list)
for i,l in enumerate(R.L):
    if not l: continue
    a,b=R.N[l['a']],R.N[l['b']]
    for cx in range(int(min(a[0],b[0])//40),int(max(a[0],b[0])//40)+1):
        for cz in range(int(min(a[1],b[1])//40),int(max(a[1],b[1])//40)+1): G[cx,cz].append(i)
def over(p,q):
    s=set()
    for cx in range(int(min(p[0],q[0])//40),int(max(p[0],q[0])//40)+1):
        for cz in range(int(min(p[1],q[1])//40),int(max(p[1],q[1])//40)+1):
            for i in G[cx,cz]:
                l=R.L[i]
                if i not in s and hit(p,q,R.N[l['a']][:2],R.N[l['b']][:2]): s.add(i)
    return s
def ends(k,o): # узел-начало ближе к перекрёстку, конец
    l=R.L[k];return l['b'] if l['a']==o else l['a']
def ang(u,v): return math.degrees(math.acos(max(-1,min(1,u[0]*v[0]+u[1]*v[1]))))
def off(x,z,r=40):
    best=9e9
    for cx in range(int(x//40)-1,int(x//40)+2):
        for cz in range(int(z//40)-1,int(z//40)+2):
            for i in G[cx,cz]:
                l=R.L[i];a,b=R.N[l['a']],R.N[l['b']]
                if l['len']<.5: continue
                t=max(0,min(1,((x-a[0])*(b[0]-a[0])+(z-a[1])*(b[1]-a[1]))/l['len']**2));best=min(best,math.hypot(x-a[0]-(b[0]-a[0])*t,z-a[1]-(b[1]-a[1])*t)-R.width(l)/2)
    return best
def lanes(k,frm): # (въезд к frm, выезд от frm)
    l=R.L[k];return (l['fwd'],l['back']) if l['b']==frm else (l['back'],l['fwd'])
FN=collections.defaultdict(list)
for i,p in enumerate(n):
    if p: FN[int(p[0]//30),int(p[1]//30)].append(i)
newnodes=[];newlinks=[];close=set();J=[];zeb=[];rep=[]
def busy(x,z): return any(math.hypot(a-x,b-z)<.8 for a,b in PR.get((int(x//8),int(z//8)),()))
def solve(jid):
    j=REAL[jid];g=set(j.get('nodes') or group((j['lon']-LON0)*KX,-(j['lat']-LAT0)*KZ));cx=sum(R.N[m][0] for m in g)/len(g);cz=sum(R.N[m][1] for m in g)/len(g)
    # ветки наружу; короткие съезды, которые возвращаются в этот же перекрёсток, пропускаем
    def chain(node,k,far=60):
        out=[(k,node)];cur=ends(k,node);d=R.L[k]['len']
        while d<far:
            nx=[q for q in R.at[cur] if q!=out[-1][0]]
            if cur in g: return None
            if len(nx)!=1: break
            out.append((nx[0],cur));cur=ends(nx[0],cur);d+=R.L[out[-1][0]]['len']
        return None if cur in g else out
    ext=[];slip=[]
    for m in g:
        for k in R.at[m]:
            o=ends(k,m)
            if o in g or R.L[k]['len']<6: continue
            c=chain(m,k);(ext if c else slip).append(c or k)
    for m,k in j.get('twin',[]): ext.append(chain(m,k))   # вторая половина проспекта идёт отдельной дорогой рядом
    def head(c):
        a=R.N[c[0][1]];b=R.N[ends(*c[0])];d=math.dist(a[:2],b[:2]);return ((b[0]-a[0])/d,(b[1]-a[1])/d)
    arms=[]
    for c in ext:
        u=head(c)
        for a in arms:
            if ang(u,a['u'])<32: a['c'].append(c);break
        else: arms.append(dict(u=u,c=[c]))
    for a in arms:
        big=max(a['c'],key=lambda c:(R.width(R.L[c[0][0]]),R.L[c[0][0]]['len']));a['u']=head(big);a['n']=sum(lanes(*c[0])[0]+lanes(*c[0])[1] for c in a['c']);a['in']=sum(lanes(*c[0])[0] for c in a['c']);a['sp']=max(R.L[c[0][0]]['speed'] for c in a['c'])
    top=max(arms,key=lambda a:(a['sp'],a['n']));
    for a in arms:
        t=ang(a['u'],top['u']);a['ph']='A' if t<45 or t>135 else 'B'
    roads=[(k,m) for m in g for k in R.at[m]]
    roads+=[(k,m) for m,k in j.get('twin',[])[:1]]
    ways=[];walks=[]
    for a in arms:
        u=a['u'];v=(-u[1],u[0]);E=0   # v: поперёк
        P=lambda x,z:(x-cx)*u[0]+(z-cz)*u[1];Q=lambda x,z:(x-cx)*v[0]+(z-cz)*v[1]
        for k,m in roads:
            l=R.L[k];p,q=R.N[l['a']],R.N[l['b']];s=abs((q[0]-p[0])*v[0]+(q[1]-p[1])*v[1])/l['len']
            if s<.5: continue
            mine=[Q(*R.N[ends(c[0][0],c[0][1])][:2]) for c in a['c']];lo=min(mine)-8;hi=max(mine)+8
            for t in range(11):   # только там, где чужая дорога проходит напротив этого подъезда
                x,z=p[0]+(q[0]-p[0])*t/10,p[1]+(q[1]-p[1])*t/10
                if lo<Q(x,z)<hi and P(x,z)<30: E=max(E,P(x,z)+R.width(l)/2*s)
        E=max([E]+[P(*R.N[c[0][1]][:2])+3.5 for c in a['c'] if P(*R.N[c[0][1]][:2])<30 and c[0][1] in g]);a['E']=E;zc=E+1+2;sl=E+6
        def at(c,pr):
            for i,(k,m) in enumerate(c):
                p=R.N[m];q=R.N[ends(k,m)];p0,p1=P(*p[:2]),P(*q[:2])
                if p1>=pr or i==len(c)-1:
                    t=max(0,min(1,(pr-p0)/((p1-p0) or 1)));return i,k,m,t*R.L[k]['len'],(p[0]+(q[0]-p[0])*t,p[1]+(q[1]-p[1])*t),((q[0]-p[0])/R.L[k]['len'],(q[1]-p[1])/R.L[k]['len'])
        lo,hi=9e9,-9e9;row=[]
        for c in a['c']:
            i,k,m,d,(x,z),h=at(c,zc);w=R.width(R.L[k]);lo=min(lo,Q(x,z)-w/2);hi=max(hi,Q(x,z)+w/2);row.append([round(x,2),round(z,2),round(yaw(*h),3),round(w,1),jid])
        a['w']=hi-lo;zeb.extend(row)
        ins=[]
        for c in a['c']:
            if not lanes(*c[0])[0]: continue
            i,k,m,d,(x,z),h=at(c,sl);
            if R.L[k]['len']-d<3 and i==0: d=max(3,R.L[k]['len']-3)
            if d<3 and i>0: k,m=c[i-1];d=R.L[k]['len']-3
            dr=1 if R.L[k]['b']==m else -1;ins.append((k,dr,d,x,z,h,Q(x,z)))
        # правый край по ходу машин: едут к центру (-u), правая рука = v со знаком
        rt=(u[1],-u[0])   # направо для едущего по -u
        for k,dr,d,x,z,h,q in ins:
            e=R.side(R.L[k],dr);main=None;st=0.9
            while st<5:
                px,pz=x+rt[0]*(e+st),z+rt[1]*(e+st)
                if off(px,pz)>.5 and not busy(px,pz): main=[round(px,2),round(pz,2),round(yaw(*u),3)];break
                st+=.4
            left=None
            if lanes(k,m)[0]>=2 and not (R.L[k]['fwd'] and R.L[k]['back']):
                px,pz=x-rt[0]*(R.width(R.L[k])/2+.7),z-rt[1]*(R.width(R.L[k])/2+.7)
                if off(px,pz)>.4: left=[round(px,2),round(pz,2),round(yaw(*u),3)]
            ways.append(dict(link=k,dir=dr,stop=round(d,2),phase=a['ph'],pole=main,has=0,poles=[q for q in (main,left) if q],arm=arms.index(a)))
        # пешеходы: концы перехода за краем дороги
        en=[]
        for s,edge in ((-1,lo),(1,hi)):
            st=1.0
            while st<6:
                q=edge+s*st;x,z=cx+u[0]*zc+v[0]*q,cz+u[1]*zc+v[1]*q
                if off(x,z)>.6 and not busy(x,z): break
                st+=.4
            en.append((x,z))
        walks.append(dict(phase=a['ph'],a=[round(t,2) for t in en[0]],b=[round(t,2) for t in en[1]],width=round(a['w'],1),arm=arms.index(a)))
        w=walks[-1];dx,dz=en[1][0]-en[0][0],en[1][1]-en[0][1];L=math.hypot(dx,dz);dx/=L;dz/=L
        w['heads']=[]
        for (x,z),sg_ in ((en[0],1),(en[1],-1)):
            t=next((t for t in (1.6,2.4,.9,-.9) if not busy(x+u[0]*t,z+u[1]*t) and off(x+u[0]*t,z+u[1]*t)>.3),1.6)
            w['heads'].append([round(x+u[0]*t,2),round(z+u[1]*t,2),round(yaw(dx*sg_,dz*sg_),3)])
    return dict(id=jid,x=cx,z=cz,arms=arms,ways=ways,walks=walks,nodes=sorted(g),slip=slip)

def times(s):
    """секунды: пешеход 1,3 м/с + 5 с на старт и запас; машинам не меньше 20/15 с; жёлтый 3; все красные по ширине"""
    wA=max(w['width'] for w in s['walks'] if w['phase']=='A');wB=max([w['width'] for w in s['walks'] if w['phase']=='B'] or [7])
    la=max(a['in'] for a in s['arms'] if a['ph']=='A');lb=max([a['in'] for a in s['arms'] if a['ph']=='B'] or [1])
    ga=max(16+5*la,wB/1.3+5,20);gb=max(10+5*lb,wA/1.3+5,15);ga,gb=math.ceil(min(ga,45)),math.ceil(gb)
    clr=2 if max(wA,wB)<20 else 3
    return ga,gb,clr
def feet(s,add):
    jid=s['id'];cx,cz=s['x'],s['z']
    arm=[k for a in s['arms'] for c in a['c'] for k,m in c[:2]]+[k for m in s['nodes'] for k in R.at[m]]
    arm=set(arm);R0=max(a['E'] for a in s['arms'])+32
    cl=set()
    for i,(a,b,f) in enumerate(F['links']):
        if math.dist(n[a],(cx,cz))>R0+20 or i+1 in closed: continue
        o=over(n[a],n[b])
        if o&arm:
            mx,mz=(n[a][0]+n[b][0])/2,(n[a][1]+n[b][1])/2
            if math.dist((mx,mz),(cx,cz))<R0: cl.add(i+1)
    # соседи каждого узла после закрытия
    ad=collections.Counter()
    for i,(a,b,f) in enumerate(F['links']):
        if i+1 not in cl and i+1 not in closed: ad[a]+=1;ad[b]+=1
    ids={}
    for wi,w in enumerate(s['walks']):
        for e in 'ab':
            p=tuple(w[e]);add['nodes'].append([w[e][0],w[e][1]]);ids[wi,e]=-len(add['nodes'])
        add['links'].append([ids[wi,'a'],ids[wi,'b'],1,jid,w['phase']])
    joined=collections.Counter()
    for (wi,e),me in ids.items():
        p=s['walks'][wi][e];near=sorted((math.dist(p,n[i]),i) for cx_ in(-1,0,1) for cz_ in(-1,0,1) for i in FN[int(p[0]//30)+cx_,int(p[1]//30)+cz_] if ad[i]>0)
        for d,i in near:
            if d>30: break
            if not over(p,n[i]): add['links'].append([me,i,0]);joined[me]+=1;break
    ks=list(ids.items())
    for x in range(len(ks)):   # углы: концы соседних переходов без дороги между ними
        for y in range(x):
            (wa,ea),ia=ks[x];(wb,eb),ib=ks[y]
            if wa==wb: continue
            p,q=s['walks'][wa][ea],s['walks'][wb][eb]
            if math.dist(p,q)<32 and not over(p,q) and all(off(p[0]+(q[0]-p[0])*t/8,p[1]+(q[1]-p[1])*t/8)>-.3 for t in range(9)): add['links'].append([ia,ib,0]);joined[ia]+=1;joined[ib]+=1
    return cl,[k for k,v in ids.items() if not joined[v]]
MIDDLE = {1: 3.0, 2: 4.6, 3: 7.9}   # м от столба до середины табло, как в tools/signals_arka.py
def mast(w, heads):
    """место арки: у края дороги, за переходом; не на дороге, не в фонаре, не вплотную к пешеходному столбу"""
    x0, z0, y = w['poles'][0]; ux, uz = -math.sin(y), -math.cos(y); rx, rz = math.cos(y), -math.sin(y); l = R.L[w['link']]; n = l['fwd'] if w['dir'] > 0 else l['back']; wide = n*l['w']; best = None
    for fwd in (4.6, 4.0, 5.2, 3.4, 2.6, 1.8, 0):
        for side in (0, .5, 1, 1.5, 2):
            x, z = x0-ux*fwd-rx*side, z0-uz*fwd-rz*side
            if off(x, z) < .5 or busy(x, z) or any(math.hypot(x-a, z-b) < 1.2 for a, b in heads): continue
            k = abs(fwd-4.6)+side*.6
            if best is None or k < best[0]: best = (k, x, z)
    _, x, z = best or (0, x0, z0); size = 1 if n == 1 else 2 if wide < 9 else 3
    assert off(x+rx*MIDDLE[size], z+rz*MIDDLE[size]) < 0, 'табло не над дорогой'
    return [round(x, 2), round(z, 2), y, size]
def make():
    add=dict(nodes=[],links=[]);js=[];shut=set()
    for jid,r in REAL.items():
        s=solve(jid);hd=[h[:2] for w in s['walks'] for h in w['heads']];[w.update(mast=mast(w,hd)) for w in s['ways']];ga,gb,clr=times(s);cl,alone=feet(s,add);shut|=cl
        plan=[[ga-3,'green','red',False,True,'едет А, пешеходы идут через Б'],[3,'blink','red',False,True,'зелёный А мигает'],[3,'yellow','red',False,False,'жёлтый А'],[clr,'red','redyellow',False,False,'все стоят, Б готовится'],
              [gb-3,'red','green',True,False,'едет Б, пешеходы идут через А'],[3,'red','blink',True,False,'зелёный Б мигает'],[3,'red','yellow',False,False,'жёлтый Б'],[clr,'redyellow','red',False,False,'все стоят, А готовится']]
        cyc=sum(r[0] for r in plan);lat=LAT0-s['z']/KZ;lon=LON0+s['x']/KX
        js.append(dict(id=jid,name=r['name'],x=round(s['x'],1),z=round(s['z'],1),lat=round(lat,6),lon=round(lon,6),kind='cross',source=r['source'],nodes=s['nodes'],**{'from':[r['source']]},cycle=cyc,shift=(jid*17)%cyc,plan=plan,ways=[{k:v for k,v in w.items()} for w in s['ways']],walks=s['walks'],_arms=[(a['ph'],a['in'],a['w']) for a in s['arms']],_alone=alone,_slip=s['slip']))
    return js,add,shut

def group(x, z):
    """узлы одного перекрёстка: ближайший узел и соседи через короткие перемычки"""
    n0 = R.cross(x, z, 40)
    if not n0: sys.exit(f'рядом с {x:.0f}, {z:.0f} нет перекрёстка на карте игры')
    g = {n0}; todo = [(n0, 0.0)]; seen = {n0}
    while todo:
        c, d = todo.pop()
        for k in R.at[c]:
            o = ends(k, c); e = d + R.L[k]['len']
            if o in seen or e > 26 or not R.big(k): continue
            seen.add(o); todo.append((o, e))
            if len(R.at[o]) >= 3: g.add(o)
    return sorted(g)

def check(js):
    """светофор обязан быть безопасным: эти правила проверяются каждый раз"""
    for j in js:
        for r in j['plan']:
            go = lambda c: c in ('green', 'blink', 'yellow'); s, a, b, wa, wb, _ = r
            assert not (go(a) and go(b)), (j['id'], 'обе дороги едут')
            assert not (go(a) and wa) and not (go(b) and wb), (j['id'], 'пешеход идёт под машины')
        for w in j['walks']:
            t = sum(r[0] for r in j['plan'] if r[3 if w['phase'] == 'A' else 4]); assert t >= w['width'] / 1.3 + 3, (j['id'], 'пешеход не успеет', t, w['width'])
        for w in j['ways']: assert w['poles'], (j['id'], 'подъезд без столба', w['link'])
        assert 45 <= j['cycle'] <= 90, (j['id'], j['cycle'])

def hide():
    """каждая деталь каждого светофора старой карты: узнаём по размеру и высоте. [x, y, z] м"""
    KIND = {(.2,.2,6.0):6.42,(.01,.25,.25):2.67,(.35,.4,1.1):5.52,(.32,.32,6.5):3.47,(.25,.35,.7):2.82,(.08,1.2,2.6):7.32,(.44,.44,1.1):.76,(.3,.3,6.0):3.28,(.22,.22,6.0):3.28,(.14,.14,4.0):6.18}
    LENS = {(.05,.26,.26),(.04,.22,.22),(.3,.34,1.0)}
    P = [(r[2]*S, r[3]*S) for r in json.load(open(A/'prop_index.json', encoding='utf-8')) if r[1] == 'traffic_light']; out = set(); seen = set(); lost = 0
    for d in ('map', 'districts'):
        D = ROOT/'assets'/d; have = {}
        for i, (x, z) in enumerate(P):
            for cx in {int((x+e)//64) for e in (-6.5, 6.5)}:
                for cz in {int((z+e)//64) for e in (-6.5, 6.5)}:
                    f = D/f'{cx}_{cz}.nvm'
                    if (cx, cz) not in have:
                        rows = []
                        if f.exists():
                            raw = f.read_bytes(); c, k = struct.unpack_from('<2I', raw, 4); o = 12
                            for _ in range(c):
                                m = struct.unpack_from('<4I', raw, o)[3]; o += 16
                                for q in struct.iter_unpack('<16f', raw[o:o+m*64]): rows.append((q[3]+cx*64, q[7], q[11]+cz*64, tuple(sorted(round(math.sqrt(sum(q[a+4*b]**2 for b in range(3))), 2) for a in range(3)))))
                                o += m*64
                            for q in struct.iter_unpack('<16f', raw[o:o+k*64]): rows.append((q[3]+cx*64, q[7], q[11]+cz*64, tuple(sorted(round(t, 2) for t in q[12:15]))))
                        have[cx, cz] = rows
                    for a, y, b, sz in have[cx, cz]:
                        if math.hypot(a-x, b-z) < 6.5 and (sz in LENS and y > 2 or sz in KIND and abs(KIND[sz]-y) < .12): out.add((round(a, 2), round(y, 2), round(b, 2))); seen.add(i)
    near = leftovers() - out; out |= near
    json.dump([list(p) for p in sorted(out)], open(A/'signals_hide.json', 'w', encoding='utf-8'), separators=(',', ':'))
    print(f'Старых светофоров карты {len(P)}, детали нашлись у {len(seen)}, спрятать деталей {len(out)} (из них рядом с новыми без записи в prop_index {len(near)}).')

# план 18, задача 7: светофоры новых районов и арки, которых нет в prop_index. Детали по размерам
HEADS = {(.34,.42,1.2),(.35,.42,1.2),(.35,.4,1.1),(.3,.34,1.0),(.3,.4,.7)}
DARK = {(.18,.18,6.2),(.2,.2,6.2),(.2,.2,6.4),(.14,.14,3.61),(.14,.14,4.0),(.14,.14,5.51),(.14,.14,6.0),(.14,.14,7.0)}
BARE = {(.2,.2,6.4),(.14,.14,7.0),(.05,.26,.26)}   # арки и линзы, у которых голову уже спрятали: тоже опорные
LAMP = {(.12,.12,.12),(.12,.26,.26),(.05,.24,.24),(.05,.26,.26),(.05,.28,.28),(.04,.22,.22)}

def leftovers():
    """детали старых светофоров, стоящих рядом (25 м) с новыми столбами из signals.json"""
    J = json.load(open(A/'signals.json', encoding='utf-8'))['junctions']
    new = [p for j in J for w in j['ways'] for p in ([w['mast']] if 'mast' in w else w['poles'])] + [h for j in J for c in j['walks'] for h in c['heads']]
    close = lambda x, z, r, pts: any(math.hypot(x-p[0], z-p[1]) < r for p in pts)
    rows = []
    for d in ('map', 'districts'):
        for cx, cz in {(int((p[0]+e)//64), int((p[1]+f)//64)) for p in new for e in (-40, 0, 40) for f in (-40, 0, 40)}:
            f = ROOT/'assets'/d/f'{cx}_{cz}.nvm'
            if not f.exists(): continue
            raw = f.read_bytes(); c, k = struct.unpack_from('<2I', raw, 4); o = 12
            for _ in range(c):
                m = struct.unpack_from('<4I', raw, o)[3]; o += 16
                for q in struct.iter_unpack('<16f', raw[o:o+m*64]):
                    rows.append((q[3]+cx*64, q[7], q[11]+cz*64, tuple(sorted(round(math.sqrt(sum(q[a+4*b]**2 for b in range(3))), 2) for a in range(3))), sum(q[12:15])))
                o += m*64
    heads = [(r[0], r[2]) for r in rows if (r[3] in HEADS or r[3] in BARE and r[1] > 2) and r[4] < .2 and close(r[0], r[2], 32, new)]
    return {(round(x, 2), round(y, 2), round(z, 2)) for x, y, z, sz, col in rows
            if (sz in HEADS | DARK and col < .2 or sz in LAMP and y > 2) and close(x, z, 8.5, heads) and close(x, z, 30, new)}

def main():
    if '--hide' in sys.argv: hide(); return
    old = json.load(open(DOC/'signals_old.json', encoding='utf-8')); js, add, shut = make(); check(js)
    lit = {n for j in js for n in j['nodes']}; was = {n for j in old['junctions'] for n in j['nodes']}; signs = [s for s in old['signs'] if all(math.hypot(s[1]-j['x'], s[2]-j['z']) > 32 for j in js)]
    keep = [[*z[:4], 0] for z in old['zebras'] if all(math.hypot(z[0]-j['x'], z[1]-j['z']) > 42 for j in js)]
    def put(kind, x, z, y):
        if all(math.hypot(s[1]-x, s[2]-z) > (25 if s[0] == kind else 6) for s in signs) and off(x, z) > .3 and all(math.hypot(x-j['x'], z-j['z']) > 32 for j in js): signs.append([kind, round(x, 2), round(z, 2), round(y, 3)])
    def stand(k, d, back):
        l = R.L[k]; to = R.N[l['b'] if d > 0 else l['a']]; fr = R.N[l['a'] if d > 0 else l['b']]; ux, uz = (to[0]-fr[0])/l['len'], (to[1]-fr[1])/l['len']; e = R.side(l, d)+.8
        return to[0]-ux*back-uz*e, to[1]-uz*back+ux*e, yaw(-ux, -uz)
    for m in was - lit:   # здесь светофора больше нет: ставим «Уступи дорогу» на меньшей дороге
        ks = [k for k in R.at[m] if R.L[k]['len'] > 14]
        if len(ks) < 3 or not any(R.L[k]['speed'] == 2 for k in ks): continue
        for k in ks:
            l = R.L[k]; d = 1 if l['b'] == m else -1
            if (l['fwd'] if d > 0 else l['back']) and R.big(k) and l['speed'] < 2: put('yield', *stand(k, d, min(max(R.width(R.L[q])/2 for q in ks if R.L[q]['speed'] == 2)+2, l['len']-3)))
    for x, z, y, w, j in old['zebras']:   # бывшие «переходы со светофором»: знак «Пешеходный переход»
        if j and [x, z, y, w, 0] in keep:
            for s in (1, -1):
                ux, uz = -math.sin(y)*s, -math.cos(y)*s; put('walk', x-ux*3-uz*(w/2+.8), z-uz*3+ux*(w/2+.8), yaw(-ux, -uz))
    pub = [{k: v for k, v in j.items() if k[0] != '_'} for j in js]
    d = dict(cycle=old['cycle'], junctions=pub, zebras=[z for z in zeb]+keep, signs=signs, foot=dict(close=sorted(shut), **add))
    json.dump(d, open(A/'signals.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    t = ['# Светофоры Навои: где стоят и сколько секунд', '', 'Карта: © OpenStreetMap contributors, ODbL. Камеры: api-portal.gov.uz, октябрь 2026.', '', '| № | Перекрёсток | Карта | Откуда знаем | Цикл | Зелёный А | Зелёный Б | Красный А | Красный Б | Пешеходу через А | через Б |', '| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |']
    for j in js:
        ga, gb = [j['plan'][i][0]+3 for i in (0, 4)]; c = j['cycle']
        t.append(f"| {j['id']} | {j['name']} | [{j['lat']}, {j['lon']}](https://maps.google.com/?q={j['lat']},{j['lon']}) | {j['source']} | {c} | {ga} | {gb} | {c-ga-3} | {c-gb-3} | {gb} | {ga} |")
    (DOC/'SIGNALS.md').write_text('\n'.join(t)+'\n', encoding='utf-8')
    print(f"Светофоров {len(js)}, столбов для машин {sum(len(w['poles']) for j in js for w in j['ways'])}, пешеходных {sum(len(w['heads']) for j in js for w in j['walks'])}. Зебр {len(d['zebras'])}, знаков {len(signs)}. Проверка безопасности пройдена.")

if __name__ == '__main__': main()
