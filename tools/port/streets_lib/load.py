import json, struct, pathlib, numpy as np, math
from shapely import STRtree, box, points
ROOT=pathlib.Path(__file__).resolve().parents[3];A=ROOT/'assets'
def rows(d):
    idx=json.load(open(d/'index.json'));out=[]
    for n in idx['chunks']:
        f=d/f'{n}.nvm'
        if not f.exists():continue
        b=f.read_bytes();g,ns=struct.unpack_from('<2I',b,4);o=12;org=(0,0) if n=='big' else tuple(int(v)*64. for v in n.split('_'))
        for _ in range(g):
            sh,c,l,k=struct.unpack_from('<4I',b,o);a=np.frombuffer(b,'<f4',k*16,o+16).reshape(k,16).astype(float);o+=16+k*64
            a[:,3]+=org[0];a[:,11]+=org[1];out.append(np.column_stack([a,np.full(k,sh),np.full(k,c),np.full(k,n=='big')]))
    return np.concatenate(out),idx['classes']
def hide():
    h=json.load(open(A/'districts/hide.json'))
    f=lambda k:STRtree([box(min(b[0],b[2]),min(b[1],b[3]),max(b[0],b[2]),max(b[1],b[3])) for b in h[k]])
    B,K=f('boxes'),f('keep')
    def inside(x,z):
        p=points(np.column_stack([x,z]));m=np.zeros(len(p),bool);m[np.unique(B.query(p,'intersects')[0])]=True
        k=np.zeros(len(p),bool);k[np.unique(K.query(p,'intersects')[0])]=True;return m&~k
    return inside
def visible():
    inside=hide();M,cl=rows(A/'map');D,cl2=rows(A/'districts');assert cl==cl2
    w=np.abs(M[:,0:3]).sum(1);h=np.abs(M[:,4:7]).sum(1);d=np.abs(M[:,8:11]).sum(1)
    slab=(h<.6)&(np.minimum(w,d)>30)&(M[:,7]<1)
    gone=inside(M[:,3],M[:,11])&~slab
    for i in np.flatnonzero(gone&(M[:,18]>0)):
        nx=max(1,math.ceil(w[i]/4));nz=max(1,math.ceil(d[i]/4));gx,gz=np.meshgrid(np.arange(nx+1)/nx*.98+.01,np.arange(nz+1)/nz*.98+.01)
        gone[i]=inside(M[i,3]-w[i]/2+w[i]*gx.ravel(),M[i,11]-d[i]/2+d[i]*gz.ravel()).all()
    f=A/'data/signals_hide.json';keep=np.ones(len(D),bool)                   # старые светофоры: их прячет hide.gd по центру детали
    if f.exists():
        from scipy.spatial import cKDTree;L=cKDTree(np.array(json.load(open(f)))[:,:3]);gone|=L.query(M[:,[3,7,11]],distance_upper_bound=.06)[0]<.06;keep=L.query(D[:,[3,7,11]],distance_upper_bound=.06)[0]>=.06
    D=D[keep]
    P=np.column_stack([np.concatenate([M[~gone],D]),np.r_[np.zeros((~gone).sum()),np.ones(len(D))]])
    posts=json.load(open(A/'data/road_blocks.json'))['posts']
    T=STRtree(points(np.array(posts)));w=np.abs(P[:,0:3]).sum(1);h=np.abs(P[:,4:7]).sum(1);d=np.abs(P[:,8:11]).sum(1)
    c=np.flatnonzero((w<=3)&(d<=3)&((h>.9)|(P[:,7]-h/2>.5)))
    hit=np.unique(T.query(points(P[c][:,[3,11]]),'dwithin',1.2)[0]);k=np.ones(len(P),bool);k[c[hit]]=False
    return P[k],cl   # 0-15 базис,цвет; 16 форма 17 класс 18 big 19 район
if __name__=='__main__':
    P,cl=visible();np.save(ROOT/'tools/port/streets_lib/cache/P.npy',P.astype('f4'));json.dump(cl,open(ROOT/'tools/port/streets_lib/cache/cl.json','w'));print(P.shape,cl,P[:,[3,11]].min(0),P[:,[3,11]].max(0))
