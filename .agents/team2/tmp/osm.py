import json,glob,math,sys
sys.stdout.reconfigure(encoding='utf-8'); sys.path.insert(0,'tools/port'); import landmarks as L
B={}
for f in glob.glob(r'C:\Users\ASUS\Desktop\navoi-gta\data\xd_s*.landmarks.json'):
    for r in json.load(open(f,encoding='utf-8')): B[r['key']]=r
S=L.STUD
def rect(pts):
    best=None
    for i in range(len(pts)):
        a,b=pts[i-1],pts[i]; ang=math.atan2(b[1]-a[1],b[0]-a[0]); c,s=math.cos(ang),math.sin(ang)
        u=[p[0]*c+p[1]*s for p in pts]; v=[-p[0]*s+p[1]*c for p in pts]
        area=(max(u)-min(u))*(max(v)-min(v))
        if best is None or area<best[0]:
            mu,mv=(max(u)+min(u))/2,(max(v)+min(v))/2
            best=(area,mu*c-mv*s,mu*s+mv*c,(max(u)-min(u))*S,(max(v)-min(v))*S,math.degrees(ang)%90)
    return best
for k in ['s1_b38','s1_b20','s2_b21','s3_b27']:
    r=B[k]; a=rect(r['pts'])
    print(k,r.get('osmName'),r.get('baseName'),r.get('kind'),'center studs',round(a[1],1),round(a[2],1),'size m',round(a[3],1),round(a[4],1),'edge angle mod90',round(a[5],2))
    for p in L.PLACES:
        if math.hypot(a[1]-p['x'],a[2]-p['z'])<500: print('    near',p['id'],'dist m',round(math.hypot(a[1]-p['x'],a[2]-p['z'])*S,1),'osm center in building axes',[round(float(v),1) for v in L.local(p['id'],a[1]*S,a[2]*S)],'place yaw mod90',round(p['yaw']%90,2))
for p in L.PLACES:
    if p['id']=='sport_square': continue
    print('== neighbours',p['id'])
    for k,r in B.items():
        c=rect(r['pts']); lx,lz=L.local(p['id'],c[1]*S,c[2]*S); lx,lz=float(lx),float(lz)
        if 20<math.hypot(lx,lz)<190 and k not in ('s1_b38','s1_b20','s2_b21','s3_b27'):
            print('  ',k,round(lx),round(lz),r.get('osmName') or r.get('facadeName'),r.get('kind'))
a=L.PLACES[0];b=L.PLACES[1]
for x,y in ((a,b),(b,a)):
    lx,lz=L.local(x['id'],y['x']*S,y['z']*S); print(x['id'],'->',y['id'],round(float(lx)),round(float(lz)))
