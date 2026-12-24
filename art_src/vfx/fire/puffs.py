"""翻滾火團的連續圖（NE-601）：用小格子的流體算六種火團怎麼滾、怎麼捲、怎麼燒完，各存 16 張。

    python art_src/vfx/fire/puffs.py

輸出 art/vfx/fire/fire_puffs.png：每列一種、每格 96 像素；紅是熱度、綠是煙。種子固定，重跑會得到同一張圖。
"""
from pathlib import Path
import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter
from PIL import Image

OUT = Path(__file__).resolve().parents[3] / "art/vfx/fire/fire_puffs.png"
W,H=256,160; CELL=.75; DT=1/60
yy,xx=np.mgrid[0:H,0:W].astype(np.float32)
P=dict(cool_edge=.9,iters=24,soot=1.0)
def samp(a,x,y): return map_coordinates(a,[y,x],order=1,mode='nearest',prefilter=False)
class Sim:
    def __init__(s,seed=1,**k):
        s.p={**P,**k}; s.u=np.zeros((H,W),np.float32); s.v=s.u.copy(); s.T=s.u.copy(); s.S=s.u.copy(); s.pr=s.u.copy(); s.t=0; s.r=np.random.default_rng(seed)
        s.noise=gaussian_filter(s.r.standard_normal((H*2,W*2)),(3,3),mode='wrap').astype(np.float32); s.noise/=s.noise.std()
    def adv(s,a,x,y,x2,y2):
        f=samp(a,x,y); b=samp(f,x2,y2); r=f+.5*(a-b)
        x0=np.clip(x.astype(int),0,W-2);y0=np.clip(y.astype(int),0,H-2)
        c=np.stack([a[y0,x0],a[y0,x0+1],a[y0+1,x0],a[y0+1,x0+1]]); return np.clip(r,c.min(0),c.max(0))
    def step(s):
        p=s.p; d=DT/CELL; s.t+=DT
        x=np.clip(xx-s.u*d,0,W-1);y=np.clip(yy-s.v*d,0,H-1); x2=np.clip(xx+s.u*d,0,W-1);y2=np.clip(yy+s.v*d,0,H-1)
        u,v,T,S=[s.adv(a,x,y,x2,y2) for a in (s.u,s.v,s.T,s.S)]
        n=np.roll(s.noise,(int(s.t*70),int(-s.t*50)),(0,1))[:H,:W]
        cool=p['cool']*(1+p['cool_edge']*np.clip(n,-1,1.6))*(.35+1.1*(1-T))
        T2=np.maximum(0,T-cool*DT*np.sqrt(np.maximum(T,.02))*1.2); S=S*(1-.9*DT)+p['soot']*np.maximum(0,T-T2)*(T<.45)*1.6; T=T2
        k=np.exp(-p['drag']*DT); u*=k; v*=k
        v-=p['buoy']*DT*T*CELL
        # 渦度補強
        w=np.gradient(v,axis=1)-np.gradient(u,axis=0); a=np.abs(w); gy,gx=np.gradient(a); L=np.hypot(gx,gy)+1e-3
        m=(T>.03)|(S>.05)
        u+=p['conf']*DT*(gy/L*w)*m; v-=p['conf']*DT*(gx/L*w)*m
        # 壓力（燒的地方會膨脹）
        dv=np.zeros_like(u); dv[1:-1,1:-1]=.5*(u[1:-1,2:]-u[1:-1,:-2]+v[2:,1:-1]-v[:-2,1:-1])
        dv-=p['expand']*T*(1-T)*4*CELL
        q=s.pr*.9
        for _ in range(p['iters']):
            e=np.pad(q,1); q=(e[1:-1,2:]+e[1:-1,:-2]+e[2:,1:-1]+e[:-2,1:-1]-dv)*.25
        s.pr=q; e=np.pad(q,1)
        u-=e[1:-1,2:]-e[1:-1,:-2]; v-=e[2:,1:-1]-e[:-2,1:-1]
        s.u,s.v,s.T,s.S=u,v,T,S

V,F,C=6,16,96
sheet=np.zeros((V*C,F*C,3),np.uint8)
for v in range(V):
    s=Sim(seed=v+3,buoy=260.,conf=5.,cool=1.35,expand=.4,drag=1.6); r=np.random.default_rng(v)
    n=gaussian_filter(r.standard_normal((H,W)),7); n/=n.std()
    cx,cy=100,86; d=np.hypot((xx-cx)/1.25,yy-cy); s.T=np.clip(1.5-(d+n*5)/13,0,1).astype(np.float32)
    n2=gaussian_filter(r.standard_normal((H,W)),5); n2/=n2.std()
    s.u=(95*s.T*(1+.5*n2)).astype(np.float32); s.v=(30*n*s.T+(yy-cy)*3.0*s.T).astype(np.float32)
    px,py=float(cx),float(cy)
    for f in range(F):
        w=np.maximum(s.T,.2*s.S)+1e-6; q=w*(w>.05)+1e-9
        tx,ty=(q*xx).sum()/q.sum(),(q*yy).sum()/q.sum(); px,py=px+(tx-px)*.6,py+(ty-py)*.6
        span=62+14*(1-np.exp(-f/5))
        gy,gx=np.mgrid[0:C,0:C]; gx=px+(gx/(C-1)-.5)*span*1.15; gy=py+(gy/(C-1)-.5)*span*1.15
        fade=np.clip(8*(.5-np.maximum(np.abs(np.linspace(-.5,.5,C))[None],np.abs(np.linspace(-.5,.5,C))[:,None])),0,1)
        for ch,a in ((0,s.T),(1,np.clip(s.S,0,1))): sheet[v*C:(v+1)*C,f*C:(f+1)*C,ch]=(np.clip(map_coordinates(a,[gy,gx],order=3)*fade,0,1)*255)
        for _ in range(3): s.step()
Image.fromarray(sheet).save(OUT, optimize=True)
print(OUT)
