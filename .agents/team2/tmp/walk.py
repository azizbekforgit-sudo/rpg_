import json,sys,math
sys.path.insert(0,'tools/port'); import landmarks as L
exec(open('.agents/team2/tmp/probe.py',encoding='utf-8').read().split('for a in sys.argv')[0])
g=json.load(open('assets/data/foot_graph.json',encoding='utf-8'))
old=40684
print('nodes',len(g['nodes']),'links',len(g['links']))
for a,b,_ in g['links']:
    if max(a,b)<=old: continue
    A,B=g['nodes'][a-1],g['nodes'][b-1]
    for pid in R:
        pa=L.local(pid,A[0]*L.STUD,A[2]*L.STUD); pb=L.local(pid,B[0]*L.STUD,B[2]*L.STUD)
        if math.hypot(*pa)>130: continue
        n=int(math.dist(pa,pb)/0.4)+1; bad=[]; prev=None; steps=[]
        for i in range(n+1):
            x=pa[0]+(pb[0]-pa[0])*i/n; z=pa[1]+(pb[1]-pa[1])*i/n
            f,bl=probe(pid,x,z)
            if bl: bad.append((round(x,1),round(z,1),bl[0]))
            if prev is not None and f-prev>0.45: steps.append((round(x,1),round(z,1),round(prev,2),round(f,2)))
            prev=f
        if bad or steps: print(pid,a,b,[round(v,1) for v in pa],[round(v,1) for v in pb],'bad',bad[:3],len(bad),'steps',steps[:3])
