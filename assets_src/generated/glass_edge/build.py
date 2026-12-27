"""玻璃邊緣的天空、雲和塔（NE-708）：從四張本機生成的原畫切出九張圖，沒有字。
python assets_src/generated/glass_edge/build.py（要 numpy、opencv、Pillow）→ art/environment/backdrop/glass_edge_*.webp"""
import numpy as np, cv2
from PIL import Image
from pathlib import Path
HERE=Path(__file__).parent
OUT=str(HERE.parents[2]/'art/environment/backdrop')+'/'
rd=lambda p:np.asarray(Image.open(HERE/p).convert('RGB')).astype(np.float32)/255
ss=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
lum=lambda a:a@np.float32([.3,.59,.11])
blur=lambda a,s:cv2.GaussianBlur(a,(0,0),s)
def save(a,n,q=92):
    Image.fromarray((np.clip(a,0,1)*255+.5).astype(np.uint8)).save(OUT+n+'.webp',quality=q,method=6,exact=True);print(n,a.shape)
def heal(im,boxes,r=5):
    b=(im*255).astype(np.uint8);m=np.zeros(b.shape[:2],np.uint8)
    for x0,y0,x1,y1 in boxes:m[y0:y1,x0:x1]=255
    f=cv2.inpaint(b,m,r,cv2.INPAINT_TELEA).astype(np.float32)/255
    # inpainting is smooth: give it the paper grain of the picture back
    n=im-blur(im,3);g=np.roll(n,(0,60),(0,1));k=blur(m.astype(np.float32)/255,1.5)[...,None]
    return im*(1-k)+(f+g*.8)*k
sky=rd('sky.webp');tgt=rd('towers_a.webp');sb=rd('towers_b.webp')
WIDE=384
SEAMS=[752,914]
full=rd('sky_wide.webp')
sky=heal(sky,[(508,196,532,364),(1266,354,1284,378),(1082,424,1128,572),(368,70,384,200),(1008,520,1024,610),(562,570,582,650)])
full[:,WIDE+300:]=sky[:,300:]
full=heal(full,[(WIDE+368,70,WIDE+384,200)])
# the filled-in part behind the big tower is a touch darker than the old sky: even out the broad tone, keep the brushwork
def level(im,at,top,reach=260):
    # take out a vertical step at one column: each side moves half way, less and less further out
    st=im[:,at+10:at+34].mean(1)-im[:,at-34:at-10].mean(1);st=cv2.GaussianBlur(st[:,None],(0,0),sigmaX=.1,sigmaY=14).reshape(-1,3)
    st*=(1-ss(top-40,top,np.arange(len(st))))[:,None]
    x=np.arange(im.shape[1])-at;w=np.where(x<0,.5,-.5)*np.clip(1-np.abs(x)/reach,0,1)**1.5
    return im+st[:,None]*w[None,:,None]
for at in SEAMS:full=heal(level(full,at,350),[(at-9,0,at+9,350)])
save(full[:700],'glass_edge_sky')
# ---- cloud banks: the soft clouds of the two paintings, their tops melting away where they are dark ----
def strip(src,x0,x1,y0,h,ramp,k=1.5):
    a=src[y0:y0+h,x0:x1].copy();L=blur(lum(a),5);L=(L-blur(L,60))
    y=np.linspace(0,1,h)[:,None]*h/ramp
    return a,ss(.25,.95,y+k*L*2)*ss(0,.75,y)
def join(parts,over):
    H=max(p[0].shape[0] for p in parts);acc=None
    for a,al in parts:
        rgba=np.dstack([a,al])
        if acc is None:acc=rgba;continue
        w=ss(0,1,np.linspace(0,1,over))[None,:,None]
        mid=acc[:,-over:]*(1-w)+rgba[:,:over]*w
        acc=np.concatenate([acc[:,:-over],mid,rgba[:,over:]],1)
    return acc
def tile(a,w,over):
    a=a[:,:w+over].copy();k=ss(0,1,np.linspace(0,1,over))[None,:,None]
    a[:,:over]=a[:,w:w+over]*(1-k)+a[:,:over]*k
    return a[:,:w]
def match(a,ref):
    return np.clip((a-a.mean((0,1)))*(ref.std((0,1))/a.std((0,1)))+ref.mean((0,1)),0,1)
BODY=np.float32([.27,.33,.43])
def bank(parts,name,height,ref,crumbs):
    a=join([(match(p[0],ref),p[1]) for p in parts],220);a=tile(a,2048,200);h=a.shape[0]
    out=np.zeros((height,2048,4),np.float32);out[:h]=a;out[h:,:,:3]=a[-1:,:,:3];out[h:,:,3]=1
    out[...,:3]=heal(out[...,:3],crumbs,9);out[...,3]=blur(heal(np.dstack([out[...,3]]*3),crumbs,9)[...,0],1)   # crumbs of white that repeat with the tile
    # scraps of cloud that touch nothing are dropped: in front of a dark wall they read as litter
    n,lab=cv2.connectedComponents((np.hstack([out[...,3]]*3)>.12).astype(np.uint8));keep=np.zeros(n,np.float32);keep[np.unique(lab[-1])]=1;keep[0]=1
    out[...,3]*=blur(keep[lab][:,2048:4096],1)
    # under a lit top the cloud is solid: no holes showing what is behind
    wide=cv2.GaussianBlur(np.hstack([out[...,3]]*3),(0,0),sigmaX=34,sigmaY=6)[:,2048:4096];solid=blur(np.maximum.accumulate(ss(.4,.95,wide),0),6);out[...,3]=np.maximum(out[...,3],np.roll(solid,8,0)*(np.arange(height)[:,None]>8))
    y=np.arange(height)[:,None]
    rgb=out[...,:3];low=np.stack([blur(rgb[...,i],24) for i in range(3)],-1)
    t=ss(h*.72,h,y)[...,None];rgb=rgb*(1-t)+low*t
    t=ss(h*.8,height,y)[...,None];out[...,:3]=rgb*(1-t)+BODY*t
    save(out,name,90)
ref=sky[500:800,300:1300]
bank([strip(sb,0,1664,690,238,140),strip(sky,480,1390,560,238,140)],'glass_edge_bank_near',340,ref,[(800,56,868,106),(880,40,918,78)])
bank([strip(sky,260,1560,470,250,140),strip(sb,60,1500,678,250,140)],'glass_edge_bank_mid',340,ref*.85+np.float32([.78,.66,.56])*.15,[(1822,70,1890,118),(1902,52,1940,92)])
# the underside of the thick cloud the lift climbs into: painted cloud field above, the bank's own puffs hanging below
near=np.asarray(Image.open(OUT+'glass_edge_bank_near.webp').convert('RGBA')).astype(np.float32)/255.
f=match(full[420:620,:2048],ref);one=np.ones(f.shape[:2],np.float32);f=tile(join([(f,one),(f[:,300:1000],one[:,300:1000])],220),2048,200)[...,:3]
un=near[::-1].copy();y=np.arange(340)[:,None,None];un[...,:3]*=1-.25*ss(150,330,y)
w=1-ss(95,195,y[:200]);un[:200,:,:3]=un[:200,:,:3]*(1-w)+f*w;un[...,3:]*=ss(0,60,y)
save(un,'glass_edge_bank_under',90)
# ---- towers ----
def tower(src,mask,box,name,haze=0.,feet=120):
    x0,y0,x1,y1=box;a=src[y0:y1,x0:x1];m=mask[y0:y1,x0:x1]
    m=(m>.5).astype(np.uint8);n,lab,st,_=cv2.connectedComponentsWithStats(m,8)
    for i in range(1,n):
        if st[i,4]<250:m[lab==i]=0
    big=cv2.dilate(m,np.ones((9,9),np.uint8))
    bg=cv2.inpaint((a*255).astype(np.uint8),big,9,cv2.INPAINT_TELEA).astype(np.float32)/255
    core=cv2.morphologyEx(m,cv2.MORPH_OPEN,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(25,25)))
    core=cv2.erode(core,np.ones((7,7),np.uint8))
    dark=ss(.06,.2,lum(bg)-lum(a));warm=ss(.10,.22,np.abs(a-bg).max(-1))
    al=np.maximum(blur(core.astype(np.float32),1.2),np.maximum(dark,warm)*big)
    k=al[...,None];fg=np.clip((a-bg*(1-k))/np.maximum(k,.35),0,1);fg=np.where(k>.95,a,fg)
    h=al.shape[0];y=np.arange(h)[:,None]
    t=ss(h-feet-110,h-feet+20,y)[...,None]*.9;fg=fg*(1-t)+(lum(fg)[...,None]*.35+np.float32([.27,.29,.33]))*t   # sunk in the cloud's shade: no lit edge down there
    al=al*(1-ss(h-feet,h-6,y+18*np.sin(np.arange(al.shape[1])/37.)))
    save(np.dstack([fg,al]),name,92)
ub=np.asarray(Image.open(HERE/'u_b.png').convert('L'))/255.;ut=np.asarray(Image.open(HERE/'u_t.png').convert('L'))/255.
ul=np.zeros_like(ub);ul[96:704,96:512]=np.asarray(Image.open(HERE/'u_l.png').convert('L'))/255.
tower(tgt,ut,(320,10,604,770),'glass_edge_tower_slender',feet=200)
tower(sb,ub,(536,206,760,636),'glass_edge_tower_cooling')
tower(sb,ub,(924,190,1164,632),'glass_edge_tower_twin')
tower(sb,ub,(1344,106,1524,680),'glass_edge_tower_mast')
tower(sb,ul,(136,150,412,640),'glass_edge_tower_lean')
