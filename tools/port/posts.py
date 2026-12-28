#!/usr/bin/env python3
"""Тонкие стойки карты у дорог (столбики, фонари и опоры новых районов) в assets/data/prop_index.json: машина их сбивает, а не бьётся как о стену.
  python tools/port/posts.py [--dry]     --dry: только посчитать
Идёт после blocks.py: стойки уже на своих местах. Строка: [номер, "lamp_map", x, z, 0, досягаемость] в studs (props.gd).
Стойка: до 0,35 м в ширину, выше 2 м, стоит на земле, ближе 6 м к полотну и не часть дома друга."""
import collections,json,pathlib,pickle,sys
for s in(sys.stdout,sys.stderr):s.reconfigure(encoding='utf-8',errors='replace')
import numpy as np,shapely
from scipy.spatial import cKDTree
HERE=pathlib.Path(__file__).resolve().parent;ROOT=HERE.parents[1];CACHE=HERE/'streets_lib/cache';sys.path.insert(0,str(HERE/'streets_lib'))
import load as LD
from raster import cells,load
from friend import houses
WIDE,TALL,NEAR,FOOT=.35,2.,6.,.6                 # м: ширина, высота, до полотна, низ стойки не выше
STUD=1/3.571;USUAL=2.5*STUD;ARM=2.8;PARTS=6          # USUAL: сколько берёт lamp_post; рука фонаря до ARM, если в столбе не больше PARTS деталей (больше: навес, турник)
FIRST=2000000;KIND='lamp_map';FILE=ROOT/'assets/data/prop_index.json'
def spans(P):return(np.abs(P[:,k:k+3]).sum(1) for k in(0,4,8))
def main():
    P,_=LD.visible();w,h,d=spans(P);low=P[:,7]-h/2;top=low+h;xyz=P[:,[3,7,11]];xz=P[:,[3,11]]
    C,_=load();own=np.load(CACHE/'own.npy',allow_pickle=True);home=cKDTree(C[houses(own,C)][:,[3,7,11]]).query(xyz,distance_upper_bound=.05)[0]<.05
    post=(np.maximum(w,d)<=WIDE)&(h>TALL)&(low<FOOT)&(P[:,16]!=2)&~home;i=np.flatnonzero(post)
    road=pickle.load(open(CACHE/'street.pkl','rb'))['road'];near=shapely.STRtree(cells(road,64.)).query(shapely.points(xz[i]),'dwithin',NEAR)[0];i=i[np.unique(near)]
    rows=[r for r in json.load(open(FILE,encoding='utf-8')) if r[1]!=KIND]
    lamps=[(l[2],l[4]) for c in json.load(open(ROOT/'assets/map/green.json'))['chunks'].values() for l in c['l']]
    known=cKDTree(lamps+[(r[2]*STUD,r[3]*STUD) for r in rows if r[1]!='tree' and not r[1].startswith('lamp_')])
    i=i[known.query(xz[i])[0]>USUAL]                                          # уже записанный предмет: его детали берёт он сам
    size=np.sqrt(np.stack([(P[:,[k,k+4,k+8]]**2).sum(1) for k in range(3)],1)).max(1)
    A=np.flatnonzero(((size<=26*STUD)|post)&(top>.4)&~((h<.1)&(P[:,7]<.3)));T=cKDTree(xz[A])
    lo=np.column_stack([P[:,3]-w/2,low,P[:,11]-d/2])-.05;hi=np.column_stack([P[:,3]+w/2,top,P[:,11]+d/2])+.05
    out=[];stat=collections.Counter();done=np.zeros((0,2))
    for q in i[np.lexsort((xz[i,1],xz[i,0]))]:
        around=A[T.query_ball_point(xz[q],ARM)];far=np.hypot(*(xz[around]-xz[q]).T)
        got={q};front=[q]                                                      # что держится на стойке: касается её по цепочке
        while front:
            b=front.pop()
            for y in around[((lo[around]<hi[b])&(hi[around]>lo[b])).all(1)]:
                if y not in got:got.add(y);front.append(y)
        reach=USUAL
        if len(got)<=PARTS:reach=max(USUAL,max(float(np.hypot(*(xz[y]-xz[q]))) for y in got)+.05)
        if (home[around]&((far<=USUAL)|(far<=reach)&(P[around,7]>low[q]+2))).any():stat['вплотную к дому, стоит']+=1;continue
        if len(done) and np.hypot(*(done[-50:]-xz[q]).T).min()<.3:stat['вторая деталь той же стойки']+=1;continue
        done=np.vstack([done,xz[q]]);stat['с рукой дальше обычного' if reach>USUAL else 'обычных']+=1
        out.append([FIRST+len(out),KIND,round(xz[q,0]/STUD,1),round(xz[q,1]/STUD,1),0,round(reach/STUD,2)])
    print('тонких стоек у дорог:',len(out),dict(stat))
    if '--dry' not in sys.argv:FILE.write_text(json.dumps(rows+out,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
if __name__=='__main__':main()
