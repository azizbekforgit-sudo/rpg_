#!/usr/bin/env python3
"""Атлас листвы 2048 на 1024: верхний ряд ветки пород, нижний ряд целые кроны для дальнего вида. Рисуется кодом, чужих картинок нет.
  python tools/port/leaves.py -> assets/trees/leaves.png"""
import math,pathlib,random,cairocffi as cairo,numpy as np
from PIL import Image
OUT=pathlib.Path(__file__).resolve().parents[2]/'assets/trees';OUT.mkdir(parents=True,exist_ok=True);N=512
# порода: форма листа, длина (доля клетки), листьев, цвета низ/середина/верх
KIND=[('plane',.125,170,(70,98,40),(104,132,56),(150,168,80)),('elm',.07,430,(52,82,36),(80,112,46),(122,146,64)),('heart',.145,125,(78,112,44),(116,148,60),(164,186,92)),('poplar',.085,300,(62,94,44),(92,124,56),(140,162,82))]
def leaf(c,shape,L):
    if shape=='elm':c.move_to(0,0);c.curve_to(L*.35,-L*.34,L*.8,-L*.26,L,0);c.curve_to(L*.8,L*.26,L*.35,L*.34,0,0)
    elif shape=='heart':c.move_to(0,0);c.curve_to(-L*.2,-L*.5,L*.5,-L*.62,L,0);c.curve_to(L*.5,L*.62,-L*.2,L*.5,0,0)
    elif shape=='poplar':c.move_to(0,0);c.line_to(L*.25,-L*.4);c.curve_to(L*.5,-L*.4,L*.8,-L*.15,L,0);c.curve_to(L*.8,L*.15,L*.5,L*.4,L*.25,L*.4);c.close_path()
    else:                                                                   # чинара: пять лопастей
        p=[(0,0),(.12,-.3),(.02,-.55),(.34,-.4),(.5,-.62),(.62,-.3),(1,0)];c.move_to(0,0)
        for x,y in p[1:]:c.line_to(x*L,y*L)
        for x,y in p[::-1][1:]:c.line_to(x*L,-y*L)
        c.close_path()
def paint(c,shape,L,col,vein):
    leaf(c,shape,L);g=cairo.LinearGradient(0,-L*.5,0,L*.5);a=[v/255 for v in col];g.add_color_stop_rgb(0,*[min(1,v*1.18) for v in a]);g.add_color_stop_rgb(.5,*a);g.add_color_stop_rgb(1,*[v*.78 for v in a]);c.set_source(g);c.fill()
    c.set_source_rgba(*[min(1,v*1.35) for v in a],.55);c.set_line_width(max(.8,L*.025));c.move_to(0,0);c.line_to(L*.9,0)
    if vein:
        for t in(.25,.45):c.move_to(L*t,0);c.line_to(L*(t+.22),-L*.24);c.move_to(L*t,0);c.line_to(L*(t+.22),L*.24)
    c.stroke()
def cluster(k,seed):
    shape,ln,count,lo,mid,hi=KIND[k];rnd=random.Random(seed);s=cairo.ImageSurface(cairo.FORMAT_ARGB32,N,N);c=cairo.Context(s);tips=[]
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    for b in range(9):                                                      # веточки из середины низа
        a=-math.pi/2+(b-4)*.36+rnd.uniform(-.1,.1);r=N*rnd.uniform(.26,.37);x0,y0=N/2,N*.62;x1,y1=x0+math.cos(a)*r,y0+math.sin(a)*r*.95+(abs(b-4)*8)
        c.set_source_rgb(.30,.24,.16);c.set_line_width(5-abs(b-4)*.4);c.move_to(x0,y0);c.curve_to(x0+math.cos(a)*r*.4,y0+math.sin(a)*r*.6,x1-10,y1+8,x1,y1);c.stroke();tips+=[(x0+(x1-x0)*t,y0+(y1-y0)*t,a) for t in(.35,.5,.65,.8,.92,1.)]
    for i in range(count):
        x,y,a=rnd.choice(tips);x+=rnd.gauss(0,N*.045);y+=rnd.gauss(0,N*.045);f=i/count;L=N*ln*rnd.uniform(.75,1.15)
        v=math.hypot(x-N/2,y-N/2);u=N*.485-L
        if v>u:x=N/2+(x-N/2)*u/v;y=N/2+(y-N/2)*u/v
        m=f+rnd.uniform(-.18,.18);col=[(lo[j]+(mid[j]-lo[j])*min(1,m*2)) if m<.5 else mid[j]+(hi[j]-mid[j])*min(1,m*2-1) for j in range(3)]
        c.save();c.translate(x,y);c.rotate(a+rnd.gauss(0,.9));c.set_source_rgba(.05,.08,.02,.28);c.save();c.translate(3,5);leaf(c,shape,L);c.fill();c.restore();paint(c,shape,L,[max(0,v) for v in col],shape!='elm');c.restore()
    a=np.frombuffer(s.get_data(),np.uint8).reshape(N,N,4)[:,:,[2,1,0,3]].astype(float);al=a[:,:,3:];a[:,:,:3]=np.where(al>0,a[:,:,:3]*255/np.maximum(al,1),0);return a.astype(np.uint8)
def crown(k,cl):
    """вся крона издали: ветки породы по эллипсу, низ темнее; ствол в середине"""
    rnd=random.Random(50+k);im=Image.new('RGBA',(N,N));d=[]
    w,h={0:(.44,.36),1:(.46,.33),2:(.40,.38),3:(.20,.47)}[k];cy=.40 if k!=3 else .48
    from PIL import ImageDraw,ImageEnhance
    dr=ImageDraw.Draw(im);tc=[(150,138,118),(98,76,56),(118,96,72),(120,108,88)][k];dr.polygon([(N*.475,N-1),(N*.525,N-1),(N*.512,N*.5),(N*.488,N*.5)],fill=tc+(255,));dr.rectangle((N*.473,N*.9,N*.527,N-1),fill=(224,222,214,255))
    src=Image.fromarray(cl);items=[]
    lob=[(0,-.35,.62)]+[(math.cos(a)*.6,math.sin(a)*.42+.12,rnd.uniform(.36,.5)) for a in [i*6.283/7+rnd.uniform(-.25,.25) for i in range(7)]] if k!=3 else [(rnd.uniform(-.25,.25),t,.55-abs(t)*.25) for t in(-.75,-.45,-.15,.15,.45,.75)]
    for i in range(170 if k!=3 else 120):                                   # крона из 6-8 «подушек» с просветами, а не шар
        a=rnd.uniform(0,6.283);r=rnd.random()**.6;l=rnd.choice(lob);items.append(((l[0]+r*math.cos(a)*l[2])*w*.93,cy+(l[1]+r*math.sin(a)*l[2]*.85)*h,rnd.uniform(.11,.18) if k!=3 else rnd.uniform(.1,.15)))
    items.sort(key=lambda q:-q[1])
    for x,y,s in items:
        q=src.rotate(rnd.uniform(-70,70),Image.BICUBIC).resize((int(N*s*1.5),)*2,Image.LANCZOS);f=.62+.55*(1-(y-(cy-h))/(2*h));f*=rnd.uniform(.9,1.08);z=np.asarray(q).astype(float);z[:,:,:3]*=f;q=Image.fromarray(np.clip(z,0,255).astype(np.uint8));im.alpha_composite(q,(max(0,min(N-q.width,int(N*(.5+x)-q.width/2))),max(0,min(N-q.height,int(N*y-q.height/2)))))
    return np.asarray(im)
def bleed(a):
    """под прозрачным тот же цвет, что рядом: иначе тёмная кайма"""
    import cv2;al=a[:,:,3];rgb=a[:,:,:3].copy();m=(al>40).astype(np.uint8)
    for k in(5,17,65,201):
        w=cv2.blur(m.astype(np.float32),(k,k));b=cv2.blur((rgb*m[:,:,None]).astype(np.float32),(k,k))/np.maximum(w,1e-4)[:,:,None];n=(m==0)&(w>1e-3);rgb[n]=np.clip(b[n],0,255);m[n]=1
    return np.dstack([rgb,al])
A=np.zeros((2*N,4*N,4),np.uint8)
for k in range(4):q=cluster(k,11+k);A[:N,k*N:(k+1)*N]=bleed(q);A[N:,k*N:(k+1)*N]=bleed(crown(k,q))
Image.fromarray(A).save(OUT/'leaves.png');print(A.shape)
