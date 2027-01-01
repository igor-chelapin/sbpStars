# Рисует красную светящуюся радужку с волокнами и зрачком по форме исходной.
import numpy as np, sys
from PIL import Image
from scipy import ndimage as nd
src,dst,seed=sys.argv[1],sys.argv[2],int(sys.argv[3])
im=np.asarray(Image.open(src).convert('RGBA')).astype(float)/255
h,w=im.shape[:2]; a=im[...,3]
out=np.zeros((h,w,4)); out[...,3]=a; out[...,0]=0.05
rng=np.random.default_rng(seed)
lab,n=nd.label(a>0.5)
sizes=nd.sum(a>0.5,lab,range(1,n+1))
yy,xx=np.mgrid[0:h,0:w]
for k in np.argsort(sizes)[-2:]+1:
    m=lab==k; ys,xs=np.where(m)
    cy,cx=(ys.min()+ys.max())/2,(xs.min()+xs.max())/2
    ry,rx=(ys.max()-ys.min())/2+1,(xs.max()-xs.min())/2+1
    u,v=(xx-cx)/rx,(yy-cy)/ry
    r=np.hypot(u,v); t=np.arctan2(v,u)
    fib=np.zeros_like(r)
    for f in (23,37,61): fib+=np.sin(t*f+rng.uniform(0,6.28)+np.sin(r*9+rng.uniform(0,6))*0.9)
    fib=0.5+fib/6
    glow=np.exp(-((r-0.55)/0.24)**2)              # светлое кольцо
    low=np.clip(0.55+0.55*v,0.25,1.1)              # снизу ярче, сверху тень века
    base=(0.30+0.85*glow*(0.45+0.75*fib))*low
    base*=np.clip((1.0-r)/0.16,0,1)**0.8           # тёмный ободок
    pup=np.hypot(u/0.17,v/0.36)                    # вытянутый зрачок
    base*=np.clip((pup-0.92)/0.28,0,1)
    edge=np.exp(-((pup-1.28)/0.2)**2)*0.35*low     # горячая кромка зрачка
    R=np.clip(base+edge,0,1); G=np.clip((base-0.62)*0.55+edge*0.45,0,0.55); B=np.clip(R*0.05,0,1)
    for c,x in enumerate((R,G,B)): out[...,c]=np.where(nd.binary_dilation(m,iterations=6),x,out[...,c])
Image.fromarray((np.clip(out,0,1)*255).astype('uint8'),'RGBA').save(dst)
