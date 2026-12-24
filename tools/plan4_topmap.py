"""Вид сверху куска города из assets/map: python tools/plan4_topmap.py x0 z0 x1 z1 файл.png [масштаб]"""
import json, struct, sys, math
import numpy as np
from PIL import Image, ImageDraw
x0,z0,x1,z1=map(float,sys.argv[1:5]); out=sys.argv[5]; k=float(sys.argv[6]) if len(sys.argv)>6 else 4
info=json.load(open('assets/map/index.json')); cs=info['chunk']; items=[]
def read(n,ox,oz):
    b=open(f'assets/map/{n}.nvm','rb').read(); _,cnt,sol=struct.unpack_from('<III',b); o=12
    for i in range(cnt):
        sh,cl,far,c=struct.unpack_from('<IIII',b,o); o+=16
        a=np.frombuffer(b,'<f4',c*16,o).reshape(c,16); o+=c*64
        for r in a: items.append((r[:12].reshape(3,4),(ox,oz),r[12:15],sh))
read('big',0,0)
for cx in range(math.floor(x0/cs)-1,math.floor(x1/cs)+2):
    for cz in range(math.floor(z0/cs)-1,math.floor(z1/cs)+2):
        n=f'{cx}_{cz}'
        if n not in info['chunks']: continue
        read(n,cx*cs,cz*cs)
P=[]
for m,(ox,oz),col,sh in items:
    B=m[:,:3]; c=m[:,3]; top=c[1]+np.abs(B[1]).sum()/2
    # верхняя грань: ось с наибольшим |y|
    a=int(np.argmax(np.abs(B[1]))); u,v=[B[:,i] for i in range(3) if i!=a]
    q=[c+s*u/2+t*v/2 for s,t in ((1,1),(1,-1),(-1,-1),(-1,1))]
    P.append((top,[((p[0]+ox-x0)*k,(p[2]+oz-z0)*k) for p in q],col))
P.sort(key=lambda p:p[0])
im=Image.new('RGB',(int((x1-x0)*k),int((z1-z0)*k)),(60,60,60)); d=ImageDraw.Draw(im)
for t,q,c in P:
    c=np.clip(c,0,1); d.polygon(q,fill=tuple(int(255*x) for x in c))
for gx in range(int(x0//50*50),int(x1)+1,50): d.line([((gx-x0)*k,0),((gx-x0)*k,im.height)],fill=(255,0,255)); d.text(((gx-x0)*k+2,2),str(gx),fill=(255,0,0))
for gz in range(int(z0//50*50),int(z1)+1,50): d.line([(0,(gz-z0)*k),(im.width,(gz-z0)*k)],fill=(255,0,255)); d.text((2,(gz-z0)*k+2),str(gz),fill=(255,0,0))
g=json.load(open('assets/data/road_graph.json')); S=1/3.571
for l in g['links']:
    a=g['nodes'][int(l[0])-1]; b=g['nodes'][int(l[1])-1]
    d.line([((a[0]*S-x0)*k,(a[1]*S-z0)*k),((b[0]*S-x0)*k,(b[1]*S-z0)*k)],fill=(0,255,255),width=1)
im.save(out); print(len(items),im.size)
