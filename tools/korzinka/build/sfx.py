import numpy as np, subprocess, sys, os
O=sys.argv[1]; os.makedirs(O,exist_ok=True); S=32000; r=np.random.default_rng(3); t=lambda d: np.arange(int(d*S))/S
def bp(x,lo,hi): f=np.fft.rfft(x); q=np.fft.rfftfreq(len(x),1/S); f*=1/(1+(lo/np.maximum(q,1))**4)*1/(1+(q/hi)**4); return np.fft.irfft(f,len(x))
def save(n,x,peak=.7,loop=False):
    x=np.asarray(x); x=x/np.abs(x).max()*peak
    if loop: k=int(.12*S); w=np.linspace(0,1,k); x[:k]=x[:k]*w+x[-k:]*(1-w); x=x[:-k]
    else: k=64; x[:k]*=np.linspace(0,1,k); x[-k:]*=np.linspace(1,0,k)
    subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(S),'-ac','1','-i','-','-c:a','libvorbis','-q:a','4',f'{O}/{n}.ogg'],input=x.astype('<f4').tobytes(),check=True)
n=lambda d: r.standard_normal(int(d*S))
a=t(.09); save('beep',np.sin(2*np.pi*1980*a)+.3*np.sin(2*np.pi*3960*a),.5)
a=t(.5); save('pay_ok',np.where(a<.16,np.sin(2*np.pi*1320*a),np.sin(2*np.pi*1760*a))*np.exp(-3*(a%.16 if 0 else a)),.5)
a=t(.45); save('pay_bad',np.sign(np.sin(2*np.pi*220*a))*(a%.22<.15),.35)
save('belt',bp(n(2.2),60,420)+.25*np.sin(2*np.pi*100*t(2.2)),.35,True)
a=t(2.0); rat=sum(np.pad(bp(n(.02),900,5200)*np.exp(-np.arange(int(.02*S))/200),(int(p*S),0))[:len(a)].copy() if 0 else np.concatenate([np.zeros(int(p*S)),bp(n(.02),900,5200)*np.hanning(int(.02*S)),np.zeros(len(a))])[:len(a)]*r.uniform(.3,1) for p in np.sort(r.uniform(0,1.95,46))); save('cart_roll',bp(n(2.0),120,900)*.5+rat*1.6,.5,True)
a=t(.5); save('cart_take',sum(np.sin(2*np.pi*f*a)*np.exp(-a*k) for f,k in ((1870,16),(2630,20),(3410,26),(910,12)))+bp(n(.5),1500,7000)*np.exp(-a*22),.55)
a=t(.9); save('door',bp(n(.9),200,1600)*np.sin(np.pi*a/.9)**1.5+.2*np.sin(2*np.pi*(90+40*a)*a),.35)
a=t(.7); save('chime',np.where(a<.28,np.sin(2*np.pi*784*a),np.sin(2*np.pi*659*a))*np.exp(-2.6*(a%.28)),.4)
a=t(1.1); save('receipt',bp(n(1.1),1800,6500)*(np.sin(2*np.pi*24*a)>-.2)*(a<.95),.3)
for i in (1,2,3): a=t(.22); save(f'take_{i}',bp(n(.22),500+300*i,4200)*np.exp(-a*18)+.4*np.sin(2*np.pi*(150+20*i)*a)*np.exp(-a*40),.45)
for i in (1,2): a=t(.4); save(f'bag_{i}',bp(n(.4),2200,9000)*(np.abs(np.sin(2*np.pi*(6+i)*a))**2)*np.exp(-a*4),.35)
a=t(.25); save('put',np.sin(2*np.pi*170*a)*np.exp(-a*36)+.5*bp(n(.25),700,3000)*np.exp(-a*45),.5)
save('fridge',np.sin(2*np.pi*50*t(3))+.5*np.sin(2*np.pi*100*t(3)+1)+.4*bp(n(3),80,300),.2,True)
a=t(1.2); save('alarm',np.sign(np.sin(2*np.pi*np.where(a%.4<.2,880,1175)*a)),.3)
