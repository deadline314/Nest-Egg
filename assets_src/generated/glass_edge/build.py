"""玻璃邊緣的天空、雲、塔、桅杆和風向袋（NE-708），沒有字：天空和雲切自本機生成的原畫；塔是這裡畫的，只有大塊的面；
桅杆和風向袋切自 pylon.webp、sock.webp（吊台和橋墩用同一批原畫，由 tools/assets/build_stands.py 切；提示詞在 prompts.json）。
python assets_src/generated/glass_edge/build.py（要 numpy、opencv、Pillow）→ art/environment/backdrop/glass_edge_*.webp"""
import numpy as np, cv2
from PIL import Image,ImageDraw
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
sky=rd('sky.webp');sb=rd('towers_b.webp')
WIDE=384
SEAMS=[752,914]
full=rd('sky_wide.webp')
sky=heal(sky,[(508,196,532,364),(1266,354,1284,378),(1082,424,1128,572),(368,70,384,200),(1008,520,1024,610),(562,570,582,650)])
full[:,WIDE+300:]=sky[:,300:]
full=heal(full,[(WIDE+368,70,WIDE+384,200)])
def erase(im,boxes):
    # the towers of the painting were all rust and rails: air where they stood, with the brushwork of the air beside them
    m=np.zeros(im.shape[:2],np.uint8)
    for x0,y0,x1,y1 in boxes:m[y0:y1,x0:x1]=255
    f=blur(cv2.inpaint((np.clip(im,0,1)*255).astype(np.uint8),m,9,cv2.INPAINT_TELEA).astype(np.float32)/255,5)
    hi=im-blur(im,6)
    for x0,y0,x1,y1 in boxes:
        w=x1-x0;f[y0:y1,x0:x1]+=hi[y0:y1,x0-w-12:x1-w-12][:,::-1] if x0>w+12 else 0
    k=blur(m.astype(np.float32)/255,3)[...,None];return im*(1-k)+f*k
full=erase(full,[(566,290,652,440),(1150,258,1228,414),(1328,190,1408,392),(1552,222,1622,400),(1026,354,1066,392),(1472,336,1496,384),(1964,288,2004,386)])
# the filled-in part behind the big tower is a touch darker than the old sky: even out the broad tone, keep the brushwork
def level(im,at,top,reach=260):
    # take out a vertical step at one column: each side moves half way, less and less further out
    st=im[:,at+10:at+34].mean(1)-im[:,at-34:at-10].mean(1);st=cv2.GaussianBlur(st[:,None],(0,0),sigmaX=.1,sigmaY=14).reshape(-1,3)
    st*=(1-ss(top-40,top,np.arange(len(st))))[:,None]
    x=np.arange(im.shape[1])-at;w=np.where(x<0,.5,-.5)*np.clip(1-np.abs(x)/reach,0,1)**1.5
    return im+st[:,None]*w[None,:,None]
for at in SEAMS:full=heal(level(full,at,350),[(at-9,0,at+9,350)])
PAPER=full   # the towers of the sky are painted in at the end, over the healed paper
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
AIR=np.float32([.892,.707,.494])   # the light of this map: the game multiplies every picture in the back by it
# ---- towers: big flat shapes, no rust and no steelwork. Outlines are in screen pixels of the target picture (3.85 to one of the world's) ----
SCALE=1.56   # picture pixels to one of those
def wander(p,rng,a,torn=()):
    """no hand draws a ruler line: long edges are broken up and wander a little; the edges numbered in torn are chipped"""
    out=[]
    for e,((x0,y0),(x1,y1)) in enumerate(zip(p,p[1:]+p[:1])):
        long=np.hypot(x1-x0,y1-y0); chip=e in torn; n=max(1,int(long//(8 if chip else 18))); bite=0.
        nx,ny=-(y1-y0)/max(long,1),(x1-x0)/max(long,1)
        for i in range(n):
            t=i/n;j=0 if i==0 else a
            at=lambda b:(x0+(x1-x0)*t+rng.normal(0,j)+nx*b,y0+(y1-y0)*t+rng.normal(0,j)+ny*b)
            if chip and i:out.append(at(bite));bite=rng.choice([0.,0.,.6,1.2,2.])*rng.uniform(.7,1.2)   # concrete breaks in blocks: straight in, straight along
            out.append(at(bite))
    return out
def paint(name,size,body,planes,holes=(),torn={},far=.3,air=(.80,.48,.25),foot=60,rim=(1.0,.70,.40),wide=2.2,seed=1,lift=1.0):
    """body: outlines; planes: [(outline, colour)], the first is the colour of all the rest; holes: outlines cut out; torn: {'b0': edges}.
    far: how much of the air between is in it; foot: how high the cloud melts it from below; rim: the sun along every edge that faces left."""
    W,H=size; w,h=int(W*SCALE),int(H*SCALE); S=3; rng=np.random.default_rng(seed)
    def fill(polys):
        m=Image.new('L',(w*S,h*S),0); d=ImageDraw.Draw(m)
        for p,v in polys: d.polygon([(x*SCALE*S,y*SCALE*S) for x,y in p],fill=v)
        return np.asarray(m.resize((w,h),Image.LANCZOS)).astype(np.float32)/255
    m=fill([(wander(p,rng,.7,torn.get('b%d'%i,())),255) for i,p in enumerate(body)]+[(wander(p,rng,.5,torn.get('h%d'%i,())),0) for i,p in enumerate(holes)])
    c=np.ones((h,w,3),np.float32)*np.float32(planes[0][1])
    for p,col in planes[1:]:
        l=fill([(wander(p,rng,.8),255)])[...,None]; c=c*(1-l)+np.float32(col)*l
    # dry brush: long soft strokes downwards, and broad patches
    n=lambda sx,sy:(lambda a:a/a.std())(cv2.GaussianBlur(rng.normal(0,1,(h,w)).astype(np.float32),(0,0),sigmaX=sx,sigmaY=sy))
    c*=(1+np.clip(n(3.2,30)*.035+n(20,26)*.045,-.14,.14))[...,None]
    y=np.arange(h,dtype=np.float32)[:,None]
    # the sun: a warm line on every edge that looks left, a thinner one on what looks up; the hand presses harder here and there
    b=wide*SCALE; left=np.clip(m-cv2.warpAffine(m,np.float32([[1,0,b],[0,1,b*.25]]),(w,h)),0,1); up=np.clip(m-cv2.warpAffine(m,np.float32([[1,0,0],[0,1,b*.6]]),(w,h)),0,1)
    r=np.clip(np.maximum(left,up*.6)*(.80+n(6,16)*.22),0,1)[...,None]*.8   # the light only just catches the edge
    fog=np.clip(far+(1-far)*ss(h-foot*SCALE*2.6,h-foot*SCALE*.5,y)*.8,0,1)[...,None]
    c=c*(1-r)+np.float32(rim)*r
    c=c*(1-fog)+np.float32(air)*fog
    al=m*(1-ss(h-foot*SCALE,h-6,y+n(16,7)*7))
    a=np.dstack([np.clip(c*lift/AIR,0,1),np.clip(al,0,1)]); print(name,a.shape); return a
mv=lambda p,dx,dy:[(x+dx,y+dy) for x,y in p]
SHADE=dict(far=(.40,.25,.18),mid=(.36,.265,.21),near=(.265,.235,.22))
def far_a(): # a plain stepped block
    f=lambda p:mv(p,-244,-270)
    return paint('far_a',(96,190),[f([(248,460),(252,318),(264,316),(264,296),(279,292),(281,276),(303,280),(305,304),(315,306),(316,342),(329,346),(334,460)])],
        [(None,(.42,.265,.19)),(f([(240,460),(240,270),(276,270),(274,460)]),(.60,.36,.21)),(f([(306,470),(303,300),(340,300),(340,470)]),(.36,.22,.165))],far=.56,rim=(.98,.66,.36),wide=1.7,seed=3)
def far_b():
    f=lambda p:mv(p,-988,-230)
    return paint('far_b',(88,220),[f([(992,450),(997,300),(1003,298),(1004,256),(1015,254),(1017,236),(1028,240),(1030,262),(1046,268),(1047,322),(1062,328),(1070,450)])],
        [(None,(.42,.265,.19)),(f([(980,460),(990,230),(1014,230),(1015,460)]),(.60,.36,.21)),(f([(1042,460),(1040,260),(1080,260),(1080,460)]),(.36,.22,.165))],far=.56,rim=(.98,.66,.36),wide=1.7,seed=4)
def far_c():
    f=lambda p:mv(p,-1188,-160)
    return paint('far_c',(130,290),[f([(1192,460),(1204,268),(1213,264),(1214,212),(1232,206),(1235,168),(1246,172),(1249,214),(1262,222),(1264,244),(1290,250),(1300,300),(1310,460)])],
        [(None,(.40,.25,.185)),(f([(1180,470),(1190,160),(1228,160),(1224,470)]),(.58,.345,.205)),(f([(1262,470),(1258,230),(1320,230),(1320,470)]),(.345,.215,.165))],far=.54,rim=(.98,.66,.36),wide=1.7,seed=5)
def pair():  # two blocks that once held a bridge between them; one end of it still hangs on
    f=lambda p:mv(p,-420,-230)
    return paint('pair',(212,240),[f([(428,470),(434,284),(441,281),(442,250),(456,247),(458,238),(474,242),(476,258),(489,262),(490,292),(536,300),(541,309),(533,313),(538,322),(521,326),(491,322),(494,360),(500,364),(504,470)]),
        f([(548,470),(551,340),(559,336),(556,312),(566,306),(566,287),(585,282),(588,296),(603,302),(606,346),(616,350),(622,470)])],
        [(None,SHADE['mid']),(f([(420,470),(430,230),(455,230),(454,470)]),(.55,.33,.20)),(f([(478,470),(472,236),(550,290),(545,330),(506,330),(510,470)]),(.32,.235,.19)),
         (f([(540,470),(548,280),(574,280),(573,470)]),(.55,.33,.20)),(f([(596,470),(592,290),(630,290),(630,470)]),(.32,.235,.19))],
        [f([(468,336),(480,339),(482,374),(470,372)])],torn={'b0':(10,11,12,13,14,15),'b1':(1,2),'h0':(0,1,2)},far=.26,air=(.74,.45,.25),rim=(1.0,.68,.38),wide=1.6,seed=6)
def torn():  # the near one: a wide block with its shoulder ripped off and two floors blown through; the slabs stick out where it broke
    f=lambda p:mv(p,-840,-168)
    return paint('torn',(182,400),[f([(848,580),(856,232),(866,229),(867,192),(884,188),(886,176),(905,180),(907,196),(925,201),(924,222),(944,225),(943,238),(930,239),(932,258),(961,262),(960,276),(945,277),(946,292),(980,297),(984,372),(1000,377),(1014,580)])],
        [(None,SHADE['near']),(f([(836,590),(850,170),(883,170),(885,300),(879,590)]),(.56,.365,.24)),(f([(879,590),(884,300),(884,230),(904,236),(908,300),(902,590)]),(.285,.25,.232)),
         (f([(948,590),(950,352),(938,300),(930,190),(1020,190),(1020,590)]),(.235,.21,.20))],
        [f([(906,316),(925,317),(925,353),(906,348)]),f([(933,318),(959,320),(957,346),(951,345),(934,356)]),f([(966,320),(1002,322),(1004,350),(964,347)]),f([(898,232),(914,234),(914,262),(898,259)])],
        torn={'b0':(7,8,9,10,11,12,13,14,15,16,17,18,19),'h1':(3,),'h2':(2,)},far=.10,air=(.60,.38,.24),foot=70,wide=1.8,seed=8)
def slab():  # a single narrow slab, broken off slantwise at the top
    P=[(12,330),(18,64),(27,60),(28,30),(40,20),(52,26),(60,44),(72,40),(80,70),(92,82),(96,150),(110,156),(118,330)]
    return paint('slab',(130,330),[P],[(None,(.28,.24,.22)),([(0,330),(8,0),(44,0),(46,330)],(.56,.365,.24)),([(80,330),(74,30),(130,30),(130,330)],(.245,.21,.195))],
        [[(56,100),(78,104),(77,130),(57,127)]],torn={"b0":(4,5,6,7,8,9),"h0":(1,2)},far=.18,air=(.68,.42,.25),foot=64,rim=(1.0,.69,.39),wide=1.8,seed=11)
ALL=dict(far_a=far_a,far_b=far_b,far_c=far_c,pair=pair,torn=torn,slab=slab)

def into_sky(a,x,foot,k=.5):
    a=cv2.resize(a,None,fx=k,fy=k,interpolation=cv2.INTER_AREA);h,w=a.shape[:2];y=foot-h
    PAPER[y:foot,x:x+w]=PAPER[y:foot,x:x+w]*(1-a[...,3:])+a[...,:3]/np.float32([1.02,1.12,1.3])*a[...,3:]   # the sky is tinted in the game
into_sky(far_a(),574,446);into_sky(far_b(),1154,418);into_sky(far_c(),1322,404,.46);into_sky(far_a(),1550,402,.52);into_sky(far_b(),1958,392,.36)
save(PAPER[:700],'glass_edge_sky')
for each in (pair,torn,slab):save(each(),'glass_edge_tower_'+each.__name__)
# ---- the mast and the windsock ----
def cutout(p):
    a=np.asarray(Image.open(HERE/p).convert('RGBA')).astype(np.float32)/255;a[...,3]=np.clip((a[...,3]-.35)/.55,0,1);return a
def shrink(a,w,h):
    a=a.copy();a[...,:3]*=a[...,3:];a=cv2.resize(a,(w,h),interpolation=cv2.INTER_AREA);a[...,:3]/=np.maximum(a[...,3:],1e-3);return a
m=cutout('pylon.webp')[571:1159,176:356];m[...,:3]=m[...,:3]*.72+m[...,:3].mean(-1,keepdims=True)*.28
save(shrink(m,101,330),'glass_edge_mast',95)       # one length from joint to joint, they stack
save(shrink(cutout('sock.webp')[123:373,300:1300],364,91),'glass_edge_sock',95)
