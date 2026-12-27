#!/usr/bin/env python3
"""Дорожки жителей после улиц: узел, который оказался на полотне, острове или газоне, переезжает на ближайшую плитку (до 9 м). Переходы не трогает.
  python tools/port/streets_foot.py [папка]      повторный запуск ничего не меняет"""
import sys,json,math,pathlib,pickle,collections,numpy as np,shapely,shapely.ops
from shapely import LineString
sys.path.insert(0,str(pathlib.Path(__file__).parent));from streets import *
DST=pathlib.Path(sys.argv[1]) if len(sys.argv)>1 else ROOT
D=pickle.load(open(ROOT/'tools/port/streets_lib/cache/street.pkl','rb'));f=DST/'assets/data/foot_graph.json';g=json.load(open(f,encoding='utf-8'))
n=np.array([[r[0],r[2]] for r in g['nodes']],float)*S;L_=np.array(g['links'],int);cross=np.zeros(len(n),bool);cross[L_[L_[:,2]>0][:,:2].ravel()-1]=True
def inside(q,p):shapely.prepare(D[q]);return shapely.contains_xy(D[q],*p.T)
def bad(p):return (inside('road',p)|inside('med',p)|inside('lawn',p))&~cross
b=bad(n);W=[q for q in polys(shapely.buffer(D['walk'],-.7),.5)];T=STRtree(W);moved=0
for i in np.flatnonzero(b):
    p=Point(n[i]);j=T.query_nearest(p,max_distance=9.)
    if not len(j):continue
    q=shapely.ops.nearest_points(W[j[0]],p)[0];g['nodes'][i][0]=round(q.x/S,1);g['nodes'][i][2]=round(q.y/S,1);n[i]=(q.x,q.y);moved+=1
w=inside('walk',n)
for i in np.flatnonzero(w):g['nodes'][i][1]=round(WALK_Y/S,2)
def on_road():
    """узлы, оставшиеся на полотне дальше 9 м от плитки: проход поперёк дороги -> переход, остальные связи убрать.
    Номера узлов и связей не сдвигаются: на них ссылаются road_blocks.json и signals.json, убранная связь это [0,0,0]."""
    A=ROOT/'assets/data';rb=json.load(open(A/'road_blocks.json',encoding='utf-8'));sig=json.load(open(A/'signals.json',encoding='utf-8')).get('foot',{})
    closed={int(x) for x in rb.get('foot',[])}|{int(x) for x in sig.get('close',[])}
    L=g['links'];adj=collections.defaultdict(dict);keep=set()                 # adj[узел][сосед]=номер связи, 0: добавлена светофорами
    for i,(a,b,f) in enumerate(L,1):
        if a and i not in closed:adj[a][b]=i;adj[b][a]=i
    for a,b,*_ in sig.get('links',[]):
        a,b=(int(v) if v>0 else len(n)-int(v) for v in (a,b));keep|={a,b};adj[a].setdefault(b,0);adj[b].setdefault(a,0)
    shapely.prepare(D['road']);on=shapely.contains_xy(D['road'],*n.T)
    cr={int(v) for l in L if l[2]%2 for v in l[:2]}
    bad={int(i)+1 for i in np.flatnonzero(on) if int(i)+1 not in cr and adj[int(i)+1]}
    N,RL,_=graph();axes=[LineString([N[l[0]-1],N[l[1]-1]]) for l in RL];AT=STRtree(axes)
    mid=lambda i:i in bad and len(adj[i])==2
    def walk(a,b):
        way=[a,b]
        while mid(way[-1]) and len(way)<12:way.append(next(v for v in adj[way[-1]] if v!=way[-2]))
        return way
    crossing=0
    def passages(need_axis):
        """прямая цепочка узлов на полотне между двумя концами вне его: это переход, связям флаг 1"""
        nonlocal bad,crossing
        seen=set()
        for i in sorted(bad):
            if i not in bad or i in seen or not mid(i):continue
            a,b=adj[i];way=walk(i,a)[::-1]+walk(i,b)[1:];seen|=set(way[1:-1])
            e,f=way[0],way[-1]
            if e>len(n) or f>len(n) or e in bad or f in bad:continue
            pts=[n[v-1] for v in way];span=math.dist(pts[0],pts[-1]);run=sum(math.dist(p,q) for p,q in zip(pts,pts[1:]))
            if span>60 or run>span*1.25:continue
            s=LineString([pts[0],pts[-1]]);u=(pts[-1]-pts[0])/max(span,1e-6)
            def across(j):
                p,q=np.asarray(axes[j].coords);v=(q-p)/max(math.dist(p,q),1e-6);return abs(u@v)<.7
            if need_axis and not any(across(j) for j in AT.query(s,'intersects')):continue
            for p,q in zip(way,way[1:]):
                if adj[p][q]:L[adj[p][q]-1][2]|=1
            bad-=set(way);crossing+=1
    passages(True)
    def joined(i):
        """соседи узла связаны между собой и без него"""
        want=list(adj[i])
        if len(want)<2:return True
        todo=[want[0]];got={i,want[0]};left=set(want[1:])
        while todo and left:
            nxt=[]
            for v in todo:
                for w in adj[v]:
                    if w not in got:got.add(w);nxt.append(w);left.discard(w)
            todo=nxt
        return not left
    gone=0;again=True
    while again:
        again=False
        for i in sorted(bad-keep):
            if not joined(i):continue
            for j,li in list(adj[i].items()):
                del adj[j][i]
                if li:L[li-1][:]=[0,0,0];gone+=1
            adj[i].clear();bad.discard(i);again=True
    passages(False)                                                          # убрать нельзя, а идут через полотно
    print('переходов отмечено',crossing,'связей убрано',gone,'узлов на полотне осталось (без них граф распадётся)',len(bad))
on_road()
json.dump(g,open(f,'w',encoding='utf-8'),ensure_ascii=False,separators=(',',':'));print('узлов не на месте',int(b.sum()),'переехало',moved,'осталось',int(bad(n).sum()),'на плитке',int(w.sum()))
