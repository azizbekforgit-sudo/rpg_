"""верхняя поверхность города, клетка 0,25 м. kind: 0 пусто 1 асфальт 2 трава 3 земля 4 плитка/бетон 5 прочее; src: 0 карта 1 район; ob: препятствие 0,35-1,6 м"""
import numpy as np, cv2, math, os, pathlib, json
ROOT=pathlib.Path(__file__).resolve().parents[3];C=.25
def srgb(c):c=np.clip(c,0,1);return np.where(c<=.0031308,c*12.92,1.055*c**(1/2.4)-.055)*255
def kinds(P,cl):
    c=srgb(P[:,12:15]);r,g,b=c.T;mx=c.max(1);mn=c.min(1);k=np.full(len(P),4)
    k[(mx<125)&(mx-mn<16)]=1
    k[P[:,17]==cl.index('asphalt')]=1
    k[(g>r*1.04)&(g>b*1.15)]=2;k[(P[:,17]==cl.index('grass'))&(g>=r*.98)]=2
    k[(r>g*1.03)&(g>b*1.08)&(mx<190)&(k!=1)]=3
    k[(P[:,17]==cl.index('ground'))]=3
    return k
def outline(P):
    U=np.stack([P[:,[0,8]],P[:,[1,9]],P[:,[2,10]]],1)/2;pr=((0,1),(1,2),(2,0))
    ar=np.stack([np.abs(U[:,i,0]*U[:,j,1]-U[:,i,1]*U[:,j,0]) for i,j in pr],1);k=ar.argmax(1);r=np.arange(len(P))
    u=U[r,np.array([p[0] for p in pr])[k]];v=U[r,np.array([p[1] for p in pr])[k]];c=P[:,[3,11]]
    return np.stack([c-u-v,c+u-v,c+u+v,c-u+v],1),ar[r,k]*4
def flatcyl(P):
    s=np.sqrt(P[:,0]**2+P[:,4]**2+P[:,8]**2);return (P[:,16]==1)&(np.abs(P[:,4])/np.maximum(s,1e-6)>.9)
class City:
    def __init__(s,P,cl,marks=False):
        s.P=P;s.k=kinds(P,cl);s.ground=cl.index('ground');s.poly,s.area=outline(P);h=np.abs(P[:,4:7]).sum(1)/2;s.top=P[:,7]+h;s.low=P[:,7]-h;s.h=h
        s.fc=flatcyl(P);s.rad=np.sqrt(P[:,1]**2+P[:,5]**2+P[:,9]**2)/2
        fl=(s.top<1.0)&(s.area>.05)&(P[:,15]>.9);c=srgb(P[:,12:15])
        mark=(s.h*2<.06)&(s.area<12)&(s.k==4)  # разметка
        s.floor=fl&~mark
        s.ob=(s.top>.52)&(s.low<1.6)&(s.top-np.maximum(s.low,0)>.3)&(P[:,15]>.05)
        s.lo=s.poly.min(1);s.hi=s.poly.max(1);s.order=np.argsort(s.top,kind='stable')
        s.G={}
        o=s.order[(s.floor|s.ob)[s.order]];T=256.
        a=np.floor(s.lo[o]/T).astype(int);b=np.floor(s.hi[o]/T).astype(int)
        for i,(x0,z0),(x1,z1) in zip(o.tolist(),a.tolist(),b.tolist()):
            for x in range(x0,x1+1):
                for z in range(z0,z1+1):s.G.setdefault((x,z),[]).append(i)
        s.cache={}
    def tile(s,x,z):
        if (x,z) in s.cache:return s.cache[x,z]
        n=1024;K=np.zeros((n,n),np.uint8);S=np.zeros((n,n),np.uint8);O=np.zeros((n,n),np.uint8);H=np.full((n,n),-1,np.float32);I=np.full((n,n),-1,np.int32)
        org=np.array([x*256.,z*256.]);sh=4
        for i in s.G.get((x,z),[]):
            if s.fc[i]:
                c=((s.P[i,[3,11]]-org)/C-.5);ct=tuple(int(round(v*16)) for v in c);rd=int(round(s.rad[i]/C*16))
                f=lambda im,v:cv2.circle(im,ct,rd,v,-1,cv2.LINE_8,sh)
            else:
                q=np.round(((s.poly[i]-org)/C-.5)*16).astype(np.int32);f=lambda im,v:cv2.fillConvexPoly(im,q,v,cv2.LINE_8,sh)
            if s.floor[i]:f(K,int(s.k[i]));f(S,int(s.P[i,19]));f(H,float(s.top[i]));f(I,int(i))
            if s.ob[i] and s.floor[i]==False:f(O,1)
        r=(K,S,O,H,I);s.cache[x,z]=r;return r
    def at(s,x,z):
        """выборка по точкам: (kind,src,ob,height,idx)"""
        x=np.asarray(x);z=np.asarray(z);tx=np.floor(x/256).astype(int);tz=np.floor(z/256).astype(int);out=[np.zeros(x.shape,t) for t in (np.uint8,np.uint8,np.uint8,np.float32,np.int32)]
        for a,b in set(zip(tx.ravel().tolist(),tz.ravel().tolist())):
            m=(tx==a)&(tz==b);t=s.tile(a,b);i=((z[m]-b*256)/C).astype(int);k=((x[m]-a*256)/C).astype(int)
            for o,q in zip(out,t):o[m]=q[i,k]
        return out
GREEN_TOP,GREEN_MIN=.6,1.                    # газон на полотне: плоская зелёная деталь ниже 0,6 м, на асфальте больше 1 м²
def cells(g,size):
    """контур всего города кусками не больше size: пересечение с целым контуром идёт секунды"""
    import shapely;out=[]
    def split(g,b):
        if g.is_empty:return
        w,h=b[2]-b[0],b[3]-b[1]
        if max(w,h)<=size:out.append(g);return
        x,z=(b[0]+b[2])/2,(b[1]+b[3])/2
        for q in(((b[0],b[1],x,b[3]),(x,b[1],b[2],b[3])) if w>h else ((b[0],b[1],b[2],z),(b[0],z,b[2],b[3]))):split(shapely.intersection(g,shapely.box(*q)),q)
    split(g,g.bounds);return out
def green_on_road(ct,road,gone=None):
    """зелёные плиты, которые видны на полотне: номера деталей и их площадь на асфальте. gone: снятые детали"""
    import shapely;G=cells(road,64.)
    i=np.flatnonzero((ct.k==2)&(ct.top>.138)&(ct.top<GREEN_TOP)&(ct.h*2<.9)&(ct.P[:,16]!=2)&(ct.area>GREEN_MIN)&(True if gone is None else ~gone))
    g=shapely.polygons(ct.poly[i]);c=ct.fc[i];g[c]=shapely.buffer(shapely.points(ct.P[i][:,[3,11]][c]),ct.rad[i][c]);bad=~shapely.is_valid(g);g[bad]=shapely.buffer(g[bad],0)
    a,b=shapely.STRtree(G).query(g,'intersects');on=np.bincount(a,shapely.area(shapely.intersection(g[a],np.array(G,object)[b])),len(i))
    m=on>GREEN_MIN;return i[m],on[m]
def green_report(ct,road,gone=None):
    i,on=green_on_road(ct,road,gone);o=np.argsort(-on)
    return len(i),f'зелёного на полотне: {len(i)} плит, {on.sum():.0f} м²'+''.join(f'\n  x {ct.P[i[q],3]:.0f}, z {ct.P[i[q],11]:.0f}: {on[q]:.0f} м², верх {ct.top[i[q]]:.2f}' for q in o[:20])
def load():
    P=np.load(ROOT/'tools/port/streets_lib/cache/P.npy').astype(float);return P,json.load(open(ROOT/'tools/port/streets_lib/cache/cl.json'))
def graph():
    g=json.load(open(ROOT/'assets/data/road_graph.json'));S=.28;N=np.array(g['nodes'])[:,:2]*S;return N,g['links'],S
