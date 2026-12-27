#!/usr/bin/env python3
"""Дорожки жителей после улиц: узел, который оказался на полотне, острове или газоне, переезжает на ближайшую плитку (до 9 м). Переходы не трогает.
  python tools/port/streets_foot.py [папка]      повторный запуск ничего не меняет"""
import sys,json,pathlib,pickle,numpy as np,shapely,shapely.ops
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
json.dump(g,open(f,'w',encoding='utf-8'),ensure_ascii=False,separators=(',',':'));print('узлов не на месте',int(b.sum()),'переехало',moved,'осталось',int(bad(n).sum()),'на плитке',int(w.sum()))
