# 捏紙的手拆三層：手（食指、下面手指、手掌）→ 紙 → 拇指；另把遊戲裡的收據、名單彎成手上那個樣子
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
R='D:/NestEggWorktrees/umbrella/art/minigames/collector_round/'
src=Image.open('pinch_src.png').convert('RGBA'); W,H=src.size
CUT=905   # 手腕切在這裡（袖口左邊的陰影前）
a=np.array(src).astype(float); rgb=a[...,:3]; al=a[...,3]
def poly(pts):
    m=Image.new('L',(W*2,H*2),0); ImageDraw.Draw(m).polygon([(x*2,y*2) for x,y in pts],fill=255)
    return np.array(m.resize((W,H),Image.LANCZOS)).astype(float)/255
# 拇指：沿著畫好的黑線外側走，後面接回手掌的地方切在沒有線的平塗皮膚上
thumb=poly([(570,323),(556,328),(538,333),(515,336),(497,340),(487,345),(481,352),(480,362),(485,374),(497,385),(512,391),(530,394),(553,393),(580,388),(608,383),(640,384),(662,387),(680,393),(700,392),(712,383),(722,372),(730,350),(726,330),(716,312),(690,304),(664,308),(630,312),(600,315),(585,319)])
# 紙：亮的米色和背面的灰
paper=poly([(240,440),(268,404),(312,345),(335,318),(352,306),(372,300),(420,296),(445,297),(490,307),(540,317),(572,325),(560,392),(551,411),(520,409),(470,403),(405,409),(340,396),(318,398),(270,428),(246,440)])
s=(rgb.max(2)-rgb.min(2)); 
skin=(rgb[...,0]-rgb[...,2]>48)&(al>40)
keep=(1-paper)*(al/255)
# 紙壓住食指上緣的那一條：把紙的範圍裡本來就是皮膚的留下，再沿紙的下緣補線
under=(paper>0.5)&skin&(rgb[...,0]<225)&(np.add.outer(np.arange(H),np.zeros(W))>392)
hand=a.copy(); hand[...,3]=np.where(under,al,keep*255)
hand=Image.fromarray(hand.clip(0,255).astype('uint8'))
S=4; big=hand.resize((W*S,H*S),Image.LANCZOS) if False else hand
d=Image.new('RGBA',(W*4,H*4),(0,0,0,0)); dd=ImageDraw.Draw(d)
line=[(391,421),(396,412),(405,406),(418,401),(432,397),(470,401),(510,405),(551,408),(580,403),(610,396),(642,386)]
dd.line([(x*4,y*4) for x,y in line],fill=(24,16,14,255),width=11,joint='curve'); d=d.resize((W,H),Image.LANCZOS)
hand.alpha_composite(d)
# 線以上、拇指以下的空隙和食指上緣外面清乾淨
gap=poly([(230,250),(640,250),(560,322),(480,340),(478,372),(520,396),(555,395),(610,384),(642,384),(610,394),(580,401),(551,406),(510,403),(470,399),(432,395),(418,399),(405,404),(394,410),(385,420),(230,470)])
index_back=poly([(538,319),(575,305),(640,280),(700,255),(716,312),(664,308),(600,315),(570,325)])
h=np.array(hand).astype(float); h[...,3]*=1-np.clip(gap-index_back,0,1)*(1-thumb); hand=Image.fromarray(h.clip(0,255).astype('uint8'))
t=a.copy(); pale=(rgb.min(2)>170); pale=np.array(Image.fromarray((pale*255).astype('uint8')).filter(ImageFilter.MaxFilter(3)))>0; t[...,3]=np.where(pale,0,al*thumb); thumb_im=Image.fromarray(t.clip(0,255).astype('uint8'))
def finish(im):
    im=im.crop((0,0,CUT,H)); im=im.transpose(Image.FLIP_LEFT_RIGHT)      # 手朝右，手腕在 x=0
    n=np.array(im).astype(float); h2,w2=n.shape[:2]; out=np.zeros_like(n); mid=425.0
    for x in range(w2):  # 手腕往袖口收細：x 0..230 從 0.66 到 1
        k=0.66+0.34*min(1,max(0,(x/250)))**0.8 if x<250 else 1.0
        ys=mid+(np.arange(h2)-mid)/k; y0=np.clip(np.floor(ys).astype(int),0,h2-2); f=(ys-y0)[:,None]
        col=n[:,x]; pm=col.copy(); pm[:,:3]*=pm[:,3:]/255; v=pm[y0]*(1-f)+pm[y0+1]*f
        v[(ys<0)|(ys>h2-2)]=0; aa=np.maximum(v[:,3:],1e-3); v[:,:3]=v[:,:3]*255/aa; out[:,x]=v
    return Image.fromarray(out.clip(0,255).astype('uint8'))
hand,thumb_im=finish(hand),finish(thumb_im)
# 手上的紙：把收據、名單的字和章照畫好的那張紙的透視與垂度彎過去
def held(name):
    f=Image.open(R+name+'.png').convert('RGBA').resize((400,560),Image.BICUBIC); p=np.array(f).astype(float)
    p=p[34:512,40:372]; ph,pw=p.shape[:2]    # 去掉外框線，輪廓重新描
    X=lambda x:CUT-x
    near=[(572,325),(551,409)]; # 靠手的邊（上、下）
    top=np.array([(572,325),(540,317),(490,307),(445,297),(420,296),(372,300),(335,318),(312,345),(290,371),(268,404),(244,436)],float)
    bot=np.array([(551,409),(520,405),(470,401),(420,395),(380,390),(335,385),(318,386),(300,392),(285,401),(265,416),(244,437)],float)
    def along(c,t):
        dd=np.r_[0,np.cumsum(np.hypot(*np.diff(c,axis=0).T))]; return np.stack([np.interp(t*dd[-1],dd,c[:,i]) for i in (0,1)],-1)
    N=900; M=260; t=np.linspace(0,1,N)[:,None]; A=along(top,t[:,0]); B=along(bot,t[:,0])
    s2=2; c=np.zeros((H*s2,W*s2,4))
    u=np.linspace(0,1,M)
    for i in range(N):
        pts=A[i][None]*(1-u[:,None])+B[i][None]*u[:,None]
        # 紙頭（標題）在遠端；上緣是紙的左邊
        sy=np.clip((1-i/(N-1))*(ph-1),0,ph-1).astype(int); sx=((u)*(pw-1)).astype(int); col=p[sy,sx].copy()
        shade=1.06 if i/N<0.45 else 1.06-0.5*(i/N-0.45); col[:,:3]=np.clip(col[:,:3]*shade,0,255); col[:,3]=255
        xi=(pts[:,0]*s2).round().astype(int); yi=(pts[:,1]*s2).round().astype(int); 
        for ox in(0,1):
            for oy in (0,1): c[yi+oy,xi+ox]=col
    im=Image.fromarray(c.astype('uint8')); d=ImageDraw.Draw(im)
    under=[(551,409),(470,403),(405,408),(370,402),(335,396),(318,397),(300,408),(272,426),(244,438)]+[tuple(q) for q in bot[::-1]]
    d.polygon([(x*s2,y*s2) for x,y in under],fill=(142,132,112,255))
    L=(26,20,18,255)
    for c2,w in ((top,5),(bot,4),(np.array(under[:9],float),4),(np.array(near,float),4)): d.line([(x*s2,y*s2) for x,y in c2],fill=L,width=w,joint='curve')
    return im.resize((W,H),Image.LANCZOS).crop((0,0,CUT,H)).transpose(Image.FLIP_LEFT_RIGHT)
rec,lst=held('receipt'),held('list')
box=(0,240,CUT-236,570); K=0.7
outs={}
for n,i in (('pinch_paper',hand),('pinch_thumb',thumb_im),('receipt_held',rec),('list_held',lst)):
    i=i.crop(box); i=i.resize((round(i.width*K),round(i.height*K)),Image.LANCZOS); outs[n]=i; i.save(n+'.png'); print(n,i.size,i.getbbox())
sh=Image.new('RGB',(outs['pinch_paper'].width*3,outs['pinch_paper'].height*2),(90,110,120)); w,h=outs['pinch_paper'].size
def put(x,y,*n):
    for q in n: sh.paste(outs[q],(x*w,y*h),outs[q])
put(0,0,'pinch_paper'); put(1,0,'pinch_thumb'); put(2,0,'list_held'); put(0,1,'pinch_paper','receipt_held','pinch_thumb'); put(1,1,'pinch_paper','list_held','pinch_thumb'); put(2,1,'pinch_paper','pinch_thumb')
sh.save('k.png'); print(sh.size)
