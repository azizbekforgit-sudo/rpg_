import json,sys,math
sys.path.insert(0,'tools/port'); import landmarks as L
S=L.STUD
R={'farhod':['Farhod'],'sport':['SportPalace','SportSquare'],'tsum':['Tsum']}
D={n:json.load(open(f'assets/data/rooms/{n}.json',encoding='utf-8')) for v in R.values() for n in v}
def probe(pid,x,z):
    hit=[]
    for n in R[pid]:
        for g in D[n]['GROUPS']:
            if g['name']=='Roof': continue
            for r in g['parts']:
                sx,sy,sz,cx,cy,cz=[v*S for v in r[:6]]
                ry=math.radians(r[9]) if len(r)>8 else 0
                dx,dz=x-cx,z-cz; u=dx*math.cos(ry)-dz*math.sin(ry); w=dx*math.sin(ry)+dz*math.cos(ry)
                if abs(u)<sx/2+0.3 and abs(w)<sz/2+0.3: hit.append((round(cy-sy/2,2),round(cy+sy/2,2),n,g['name'],r[7],round(sx,1),round(sz,1)))
    floor=max([h[1] for h in hit if h[1]<=2.6 and h[5]>1 and h[6]>1],default=0)
    block=[h for h in hit if h[1]>floor+0.3 and h[0]<floor+1.7]
    return floor,block
for a in sys.argv[1:]:
    pid,x,z=a.split(','); f,b=probe(pid,float(x),float(z)); print(a,'floor',round(f,2),'block',b[:6])
