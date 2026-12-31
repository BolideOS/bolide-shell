#!/usr/bin/env python3
"""Draws the wallpapers that match the Neon Dusk and Graphite themes.

Usage: theme_wallpapers.py [WALLPAPERS_DIR]   (default: ../wallpapers)
Needs numpy and Pillow. The random seeds are fixed, so the result is repeatable.
"""
import sys
from pathlib import Path

import math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops
S=1536

def grad(stops):
    a=np.zeros((S,1,3))
    ys=np.linspace(0,1,S)
    for c in range(3):
        a[:,0,c]=np.interp(ys,[p for p,_ in stops],[k[c] for _,k in stops])
    return np.repeat(a,S,axis=1)

def noise(a,amp,seed):
    r=np.random.default_rng(seed)
    n=r.normal(0,amp,(512,512,1)); n=np.repeat(np.repeat(n,3,0),3,1)
    return a+n

def add(img,layer): return ImageChops.add(img,layer)

def glow(layer,r,k=1.0):
    g=layer.filter(ImageFilter.GaussianBlur(r))
    return g.point(lambda v:min(255,int(v*k)))

def ridge(seed,base,amp,rough=0.55,n=9):
    r=random.Random(seed); pts=[0.0,0.0]
    a=amp
    for _ in range(n):
        q=[]
        for i in range(len(pts)-1):
            q+= [pts[i],(pts[i]+pts[i+1])/2+r.uniform(-a,a)]
        q.append(pts[-1]); pts=q; a*=rough
    return [(i*S/(len(pts)-1),base-abs(p)) for i,p in enumerate(pts)]


def neon():
    H=int(S*0.60)
    a=grad([(0,(5,2,18)),(0.22,(22,7,54)),(0.42,(78,16,104)),(0.55,(190,38,128)),(0.60,(255,120,110)),(0.601,(12,3,28)),(1,(6,1,16))])
    img=Image.fromarray(np.clip(noise(a,1.6,1),0,255).astype('uint8'))
    r=random.Random(5)
    st=Image.new('RGB',(S,S)); d=ImageDraw.Draw(st)
    for _ in range(150):
        x=r.uniform(0,S); y=r.uniform(0,S*0.40); s=r.choice([1.6,2,2.4,3.4]); v=int(r.uniform(90,235)*(1-y/S*1.7))
        d.ellipse((x-s,y-s,x+s,y+s),fill=(v,int(v*.9),min(255,v+20)))
    img=add(img,st)
    # sun
    R=int(S*0.205); cx=S//2; cy=int(H-R*0.52)
    ys=np.linspace(0,1,2*R)
    sun=np.zeros((2*R,2*R,3))
    for c,(p,q,m) in enumerate(((238,240,226),(136,62,34),(62,58,128))):
        sun[:,:,c]=np.interp(ys,[0,.5,1],[p,q,m])[:,None]
    sun=Image.fromarray(sun.astype('uint8'))
    m=Image.new('L',(2*R,2*R)); md=ImageDraw.Draw(m); md.ellipse((0,0,2*R-1,2*R-1),fill=255)
    y=R*0.80; t=R*0.030
    while y<2*R: md.rectangle((0,y,2*R,y+t),fill=0); y+=R*0.155; t*=1.32
    halo=Image.new('RGB',(S,S)); ImageDraw.Draw(halo).ellipse((cx-R,cy-R,cx+R,cy+R),fill=(255,70,150))
    hm=Image.new('L',(S,S)); ImageDraw.Draw(hm).rectangle((0,0,S,H),fill=255)
    g=add(glow(halo,110,.55),glow(halo,34,.30)); img=add(img,Image.composite(g,Image.new('RGB',(S,S)),hm))
    sm=Image.new('L',(S,S)); sm.paste(m,(cx-R,cy-R)); sm=ImageChops.multiply(sm,hm)
    sl=Image.new('RGB',(S,S)); sl.paste(sun,(cx-R,cy-R)); img=Image.composite(sl,img,sm)
    # far and near ridges
    for seed,amp,fill,rim,w in ((11,170,(48,12,78),(255,95,190),3),(29,250,(17,5,38),(70,232,255),4)):
        p=ridge(seed,H+4,amp)
        near=seed==29
        q=[]
        for x,y0 in p:
            u=abs(x-cx)/(S/2)
            k=max(0,(u-(.34 if near else .16))/(.66 if near else .84))**.8
            q.append((x,H+2-(H+4-y0+ (120 if near else 60))*k))
        d=ImageDraw.Draw(img); d.polygon(q+[(S,H+4),(0,H+4)],fill=fill)
        l=Image.new('RGB',(S,S)); ImageDraw.Draw(l).line(q,fill=rim,width=w,joint='curve')
        l=Image.composite(l,Image.new('RGB',(S,S)),hm)
        img=add(img,glow(l,9,1.4)); img=add(img,l.point(lambda v:int(v*.75)))
    # floor
    fl=Image.new('RGB',(S,S)); d=ImageDraw.Draw(fl)
    for i in range(-22,23):
        d.line((cx+i*34,H,cx+i*330,S),fill=(188,52,214),width=4)
    z=1.0
    while z<=22:
        y=H+(S-H)*1.15/z if z>1 else S+10
        d.line((0,y,S,y),fill=(72,196,255),width=max(2,int(7/z**.6))); z+=0.42+z*.08
    fade=np.zeros((S,S)); yy=np.linspace(0,1,S-H); fade[H:,:]=(np.interp(yy,[0,.12,.5,1],[.25,.75,.62,.30])*255)[:,None]
    fm=Image.fromarray(fade.astype('uint8'))
    blk=Image.new('RGB',(S,S))
    fl=Image.composite(fl,blk,fm)
    img=add(img,glow(fl,12,1.5)); img=add(img,fl)
    # sun on the floor
    ref=Image.new('RGB',(S,S)); d=ImageDraw.Draw(ref)
    for i in range(14):
        y=H+8+i*22; w=R*(.95-.055*i); d.rounded_rectangle((cx-w,y,cx+w,y+7),4,fill=(int(190-10*i),int(50-2*i),int(120-6*i)))
    img=add(img,glow(ref,10,.8))
    img=img.point(lambda v:int(v*.86))
    h=Image.new('RGB',(S,S)); ImageDraw.Draw(h).line((0,H,S,H),fill=(255,170,230),width=5)
    img=add(img,glow(h,14,2.0)); img=add(img,h)
    return img


def graphite():
    yy=np.repeat(np.arange(S)[:,None]/S,S,axis=1)
    base=grad([(0,(24,25,29)),(1,(10,10,12))])
    img=Image.fromarray(np.clip(base,0,255).astype('uint8'))
    curves=[]
    N=7
    for i in range(N):
        t=i/(N-1)
        curves.append((0.13+0.80*t, 0.085-0.03*t, 1.05+0.25*t, 0.5+1.15*t))
    X=np.linspace(0,1,S)
    for i,(b,amp,f,ph) in enumerate(curves):
        y=b+amp*np.sin(2*math.pi*(f*X*0.9)+ph)+0.10*(X-.5)
        cov=np.clip((yy-y[None,:])*S+.5,0,1)
        m=Image.fromarray((cov*255).astype('uint8'))
        sh=m.filter(ImageFilter.GaussianBlur(34)); sh=ImageChops.offset(sh,0,-16)
        img=Image.composite(Image.new('RGB',(S,S)),img,sh.point(lambda v:int(v*.62)))
        dep=np.clip((yy-y[None,:])/0.22,0,1)
        lit=58-3.2*i; dark=20-1.2*i
        L=(lit*(1-dep)**1.7+dark*(1-(1-dep)**1.7))
        L=L*(0.70+0.45*np.exp(-((X-(.30+.07*i))**2)/.06))[None,:]
        g=np.stack([L,L*1.02,L*1.09],2)
        g=noise(g,1.5,20+i)
        img=Image.composite(Image.fromarray(np.clip(g,0,255).astype('uint8')),img,m)
        ln=np.exp(-(((yy-y[None,:])*S-3)/2.4)**2)
        if i==3:
            br=(0.35+0.65*np.exp(-((X-.62)**2)/.05))[None,:]
            lay=np.stack([ln*br*255,ln*br*138,ln*br*31],2)
            l=Image.fromarray(lay.astype('uint8'))
            up=glow(l,26,2.6); img=add(img,up); img=add(img,glow(l,7,1.2)); img=add(img,l)
        else:
            br=(0.25+0.75*np.exp(-((X-(.30+.07*i))**2)/.05))[None,:]
            lay=np.stack([ln*br*62,ln*br*64,ln*br*70],2)
            img=add(img,Image.fromarray(lay.astype('uint8')))
    return img


if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).parent.parent / "wallpapers")
    for name, draw in (("020-neon-dusk", neon), ("021-graphite-waves", graphite)):
        image = draw().resize((512, 512), Image.LANCZOS)
        image.save(out / "full" / f"{name}.jpg", quality=88, optimize=True)
        for size in (140, 160, 180, 200, 227):
            image.resize((size, size), Image.LANCZOS).save(
                out / str(size) / f"{name}.jpg", quality=88, optimize=True)
