import json,sys,math
sys.path.insert(0,'tools/port'); import landmarks as L
from PIL import Image,ImageDraw
S=L.STUD; K=9
im=Image.new('RGB',(120*K,135*K),'white'); d=ImageDraw.Draw(im)
def P(x,z): return ((x+60)*K,(z+45)*K)
D=json.load(open('assets/data/rooms/Farhod.json',encoding='utf-8'))
rows=[(r,g['name']) for g in D['GROUPS'] if g['name']!='Roof' for r in g['parts']]
rows.sort(key=lambda t:t[0][4]+t[0][1]/2)
for r,g in rows:
    sx,sy,sz,cx,cy,cz=[v*S for v in r[:6]]; top=cy+sy/2; bot=cy-sy/2
    a=math.radians(r[9]) if len(r)>8 else 0
    pts=[P(cx+u*math.cos(a)+w*math.sin(a), cz-u*math.sin(a)+w*math.cos(a)) for u,w in ((-sx/2,-sz/2),(sx/2,-sz/2),(sx/2,sz/2),(-sx/2,sz/2))]
    if top<=1.35 and sx>1 and sz>1: c=int(235-top*90); d.polygon(pts,fill=(c,c,c),outline=(c-30,c-30,c))
    elif top>0.5 and bot<2.5: d.polygon(pts,fill=(200,40,40) if top-bot>0.0 else None)
for x in range(-60,61,10): d.text(P(x,-44),str(x),fill='blue')
for z in range(-40,90,10): d.text(P(-59,z),str(z),fill='blue')
g=json.load(open('assets/data/foot_graph.json',encoding='utf-8'))
for a,b,_ in g['links']:
    A,B=g['nodes'][a-1],g['nodes'][b-1]
    pa=L.local('farhod',A[0]*S,A[2]*S); pb=L.local('farhod',B[0]*S,B[2]*S)
    if math.hypot(*pa)<110: d.line([P(*pa),P(*pb)],fill=(0,150,0) if max(a,b)>40684 else (0,0,255),width=2)
im.save('.agents/team2/tmp/farhod_plan.png')
