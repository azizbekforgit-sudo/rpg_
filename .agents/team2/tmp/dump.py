import json,math
S=1/3.571
D=json.load(open('assets/data/rooms/Farhod.json',encoding='utf-8'))
for g in D['GROUPS']:
    if g['name']=='Roof': continue
    for r in g['parts']:
        sx,sy,sz,cx,cy,cz=[v*S for v in r[:6]]
        hx,hz=sx/2,sz/2
        if (abs(cz-41)<6 and cx-hx<-10 and cx+hx>-48 and cy-sy/2<2 and max(sx,sz)>3) or (30<cx<48 and 36<cz<47 and cy<2 and max(sx,sz)>2):
            print(g['name'],'size',[round(v,2) for v in (sx,sy,sz)],'at',[round(v,2) for v in (cx,cy,cz)],r[7],r[8:])
