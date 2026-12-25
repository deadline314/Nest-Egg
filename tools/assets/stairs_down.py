"""門洞裡「往下的樓梯」：站在樓梯口往下看（BG-165）。

用程式照透視畫，不用生成的：模型每次都把它畫成往上走的樓梯。看得到的是踏面，越遠越低越小，斜天花板跟著往下，底下一間亮著燈的地下室。
  python tools/assets/stairs_down.py art/environment/scene_props/door_parts/door_parts__stairs_down.png
"""
import math
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

W,H,S=224,480,4; w,h=W*S,H*S; rnd=random.Random(7)
im=Image.new('RGB',(w,h),(14,17,26)); d=ImageDraw.Draw(im)
EYE=1.75; PITCH=math.radians(33); F=h*0.62; HALF=0.62; N=13; RISE=.19; RUN=.25; CEIL=2.25
def P(x,y,z):  # x 右、y 高（樓梯口地面 0）、z 往前
    dy=y-EYE; c,s=math.cos(PITCH),math.sin(PITCH); zz=z*c-dy*s; yy=z*s+dy*c
    zz=max(zz,.12); return (w/2+F*x/zz, h*0.40-F*yy/zz)
mix=lambda a,b,t:tuple(int(p+(q-p)*t) for p,q in zip(a,b))
INK=(12,14,20)
def quad(pts,c,line=INK,lw=3): d.polygon(pts,fill=c); d.line(pts+[pts[0]],fill=line,width=lw,joint='curve')
Z0=.15; end_z=Z0+N*RUN; end_y=-N*RISE; DZ=1.3
WARM=(214,160,92)
# 兩側牆、斜天花板分段畫，越往下越靠近燈越暖
for i in range(N+1,-1,-1):
    z0=Z0+(i-1)*RUN if i else -.2; z1=Z0+i*RUN; y0=-max(i-1,0)*RISE; y1=-i*RISE; t=(i/N)**1.6
    for sx in (-1,1):
        base=mix((58,64,74) if sx<0 else (46,52,62),WARM,.55*t)
        d.polygon([P(sx*HALF,y0-.3,z0),P(sx*HALF,y1-.3,z1),P(sx*HALF,y1+CEIL,z1),P(sx*HALF,y0+CEIL,z0)],fill=base)
    d.polygon([P(-HALF,y0+CEIL,z0),P(HALF,y0+CEIL,z0),P(HALF,y1+CEIL,z1),P(-HALF,y1+CEIL,z1)],fill=mix((30,34,44),WARM,.35*t))
im=im.filter(ImageFilter.GaussianBlur(14)); d=ImageDraw.Draw(im)
# 底下的小平台和後牆
for sx in (-1,1): quad([P(sx*HALF,end_y,end_z-.3),P(sx*HALF,end_y,end_z+DZ),P(sx*HALF,end_y+CEIL,end_z+DZ),P(sx*HALF,end_y+CEIL,end_z-.3)],(140,108,74) if sx<0 else (122,94,68))
quad([P(-HALF,end_y,end_z),P(HALF,end_y,end_z),P(HALF,end_y,end_z+DZ),P(-HALF,end_y,end_z+DZ)],(150,116,78))
quad([P(-HALF,end_y,end_z+DZ),P(HALF,end_y,end_z+DZ),P(HALF,end_y+CEIL,end_z+DZ),P(-HALF,end_y+CEIL,end_z+DZ)],(172,132,84))
a=P(.12,end_y,end_z+DZ); b=P(.5,end_y+1.75,end_z+DZ); d.rectangle([a[0],b[1],b[0],a[1]],fill=(70,62,58),outline=INK,width=3)  # 地下室的門
for i in range(N,0,-1):   # 踏面從遠到近
    y=-(i-1)*RISE; z0=Z0+(i-2)*RUN+.0; z1=z0+RUN+.03; t=(i/N)**1.6
    if i==1: z0=-.3; z1=Z0
    y=-(i-1)*RISE
    c=mix((92,97,104),WARM,.6*t)
    quad([P(-HALF,y,z0),P(HALF,y,z0),P(HALF,y,z1),P(-HALF,y,z1)],c)
    e=mix((150,156,160),(250,214,150),t) if i>1 else (206,166,46)
    d.polygon([P(-HALF,y,z1-.045),P(HALF,y,z1-.045),P(HALF,y,z1),P(-HALF,y,z1)],fill=e); d.line([P(-HALF,y,z1),P(HALF,y,z1)],fill=INK,width=5)
    # 中間踩舊的一塊
    k=.55; m=(z0+z1)/2; d.polygon([P(-HALF*k,y,m-.04),P(HALF*k,y,m-.05),P(HALF*k*.9,y,m+.05),P(-HALF*k*.8,y,m+.04)],fill=mix(c,(40,42,48),.22))
for sx in (-1,1):   # 扶手
    pts=[P(sx*(HALF-.07),-i*RISE+.92,Z0+(i-.5)*RUN) for i in range(0,N+1)]
    for q in range(len(pts)-1):
        lw=max(4,int(26*(1-q/len(pts))**1.3)); d.line(pts[q:q+2],fill=INK,width=lw+8); 
    for q in range(len(pts)-1):
        lw=max(4,int(26*(1-q/len(pts))**1.3)); d.line(pts[q:q+2],fill=(120,72,52) if sx>0 else (98,62,50),width=lw)
    for i in range(1,N,3):
        a=P(sx*(HALF-.07),-i*RISE+.92,Z0+(i-.5)*RUN); b=P(sx*HALF,-i*RISE+.80,Z0+(i-.5)*RUN); d.line([a,b],fill=INK,width=9)
# 牆上的水痕和裂縫
lay=Image.new('RGBA',(w,h),(0,0,0,0)); l=ImageDraw.Draw(lay)
for _ in range(26):
    sx=rnd.choice((-1,1)); z=rnd.uniform(.2,end_z); y=-z/RUN*RISE+rnd.uniform(1.2,CEIL); q=rnd.uniform(.2,.7)
    l.line([P(sx*HALF,y,z),P(sx*HALF,y-q,z)],fill=(16,18,24,rnd.randint(40,90)),width=rnd.randint(4,14))
im.paste(lay.filter(ImageFilter.GaussianBlur(3)),(0,0),lay.filter(ImageFilter.GaussianBlur(3)))
g=Image.new('L',(w,h),0); c=P(0,end_y+CEIL-.25,end_z+.4); ImageDraw.Draw(g).ellipse([c[0]-190,c[1]-150,c[0]+190,c[1]+230],fill=120)
im=Image.composite(Image.new('RGB',(w,h),(255,206,128)),im,g.filter(ImageFilter.GaussianBlur(90)).point(lambda v:int(v*.75)))
d=ImageDraw.Draw(im); d.ellipse([c[0]-15,c[1]-12,c[0]+15,c[1]+22],fill=(255,240,200),outline=INK,width=3); d.rectangle([c[0]-9,c[1]-26,c[0]+9,c[1]-11],fill=(40,42,48))
im.resize((W,H),Image.LANCZOS).convert('RGBA').save(sys.argv[1])
