#!/usr/bin/env python3
"""Карта травы после улиц: по улице трава растёт только на газоне и островах, на асфальте и плитке никогда.
  python tools/port/streets_cover.py [папка]"""
import sys,json
for _s in (sys.stdout,sys.stderr):_s.reconfigure(encoding="utf-8",errors="replace")
import json,zlib,pathlib,pickle,numpy as np,cv2
sys.path.insert(0,str(pathlib.Path(__file__).parent));from streets import *
DST=pathlib.Path(sys.argv[1]) if len(sys.argv)>1 else ROOT
D=pickle.load(open(ROOT/'tools/port/streets_lib/cache/street.pkl','rb'));C=json.load(open(ROOT/'assets/map/cover.json'));blob=(ROOT/'assets/map/cover.nvc').read_bytes();n=C['side'];q=C['cell'];pal=C['palette'];g=min(range(len(pal)),key=lambda i:sum(abs(a-b) for a,b in zip(pal[i],(98,124,62))))
from scipy import ndimage
D['lawn']=D['lawn'].buffer(-.55);D['med']=D['med'].buffer(-.75);lay=[('street',0),('road',3),('lawn',1),('med',1)];T={k:STRtree(polys(D[k])) for k,_ in lay};names=set(C['chunks'])|{f.stem for f in OUT.glob('*.nvs')};idx={};out=bytearray();ch=0
for nm in sorted(names):
    x,z=map(int,nm.split('_'));bx=box(x*64-2,z*64-2,x*64+66,z*64+66);a=C['chunks'].get(nm);p=np.frombuffer(zlib.decompress(blob[a[0]:a[0]+a[1]]),np.uint8).reshape(3,n,n).copy() if a else np.zeros((3,n,n),np.uint8);im=np.full((n+8,n+8),255,np.uint8)
    for k,v in lay:
        for j in T[k].query(bx,'intersects'):
            for r in polys(T[k].geometries[j].intersection(bx)):
                f=lambda c:np.round(((np.asarray(c.coords)-(x*64,z*64))/q+4-.5)*16).astype(np.int32);cv2.fillPoly(im,[f(r.exterior)]+[f(h) for h in r.interiors],v,cv2.LINE_8,4)
    m=im!=255
    if m.any():
        e=np.clip(ndimage.distance_transform_edt(im==1),0,31).astype(np.uint8);e2=np.clip(ndimage.distance_transform_edt(im==3),0,31).astype(np.uint8);s=np.s_[4:-4,4:-4];im,m,e,e2=im[s],m[s],e[s],e2[s]
        p[0][m]=(im|(np.where(im==1,e,np.where(im==3,e2,0))<<3))[m];hh=np.where(im==1,LAWN_Y-.02,np.where(im==3,Y,WALK_Y));p[1][m]=np.clip(np.round((hh+.1)/1.7*255),0,255).astype(np.uint8)[m];p[2][m]=(g|64)      # 64: метка улицы, Hide её не гасит
        ch+=1
    w=zlib.compress(p.tobytes(),6);idx[nm]=[len(out),len(w)];out+=w
(DST/'assets/map/cover.nvc').write_bytes(bytes(out));C['chunks']=idx;json.dump(C,open(DST/'assets/map/cover.json','w'),separators=(',',':'));print('страниц с улицей',ch)
