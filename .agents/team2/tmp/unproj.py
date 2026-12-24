import sys,math,numpy as np
sys.path.insert(0,'tools/port');import landmarks as L
a=L.world('sport',-55,62);b=L.world('sport',-54,52)
o=np.array([a[0],46.7,a[1]]);t=np.array([b[0],0,b[1]])
f=(t-o)/np.linalg.norm(t-o);r=np.cross(f,[0,1,0]);r/=np.linalg.norm(r);u=np.cross(r,f)
h=math.tan(math.radians(75)/2)
for px,py in [(645,340),(625,325),(668,360),(600,430),(720,370),(560,200),(690,300)]:
    d=f+r*((px-640)/360*h)+u*((360-py)/360*h); k=-o[1]/d[1]; p=o+d*k
    print((px,py),[round(float(v),1) for v in L.local('sport',p[0],p[2])])
