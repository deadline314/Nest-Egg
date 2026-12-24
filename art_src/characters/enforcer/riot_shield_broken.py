# The cracked shield the riot officer throws (NE-649): python riot_shield_broken.py <riot_shield.png> <out.png> <preview.png>
import sys, random
from PIL import Image, ImageDraw, ImageFilter
src,out=sys.argv[1:3]
im=Image.open(src).convert('RGBA'); W,H=im.size; S=4
rnd=random.Random(7)
def jag(pts,amp,step=9):
    o=[]
    for (x0,y0),(x1,y1) in zip(pts,pts[1:]):
        n=max(2,int(((x1-x0)**2+(y1-y0)**2)**.5/step))
        for i in range(n):
            t=i/n; o.append((x0+(x1-x0)*t+rnd.uniform(-amp,amp),y0+(y1-y0)*t+rnd.uniform(-amp,amp)))
    return o+[pts[-1]]
# chunks gone: front top corner, a bite in the front edge, the bottom front corner
gone=Image.new('L',(W*S,H*S),0); d=ImageDraw.Draw(gone)
edges=[jag([(118,0),(136,52),(168,74),(200,96)],4)+[(200,0)], jag([(200,236),(163,254),(150,282),(172,306),(200,318)],4), jag([(200,392),(168,404),(150,440)],3)+[(200,440)]]
for e in edges: d.polygon([(x*S,y*S) for x,y in e],fill=255)
gone=gone.resize((W,H),Image.LANCZOS)
a=im.getchannel('A'); keep=gone.point(lambda v:255-v)
# dents: darker patches
shade=Image.new('L',(W*S,H*S),0); d=ImageDraw.Draw(shade)
for x,y,rx,ry in [(112,196,26,34),(92,342,20,24)]: d.ellipse([(x-rx)*S,(y-ry)*S,(x+rx)*S,(y+ry)*S],fill=120)
shade=shade.resize((W,H)).filter(ImageFilter.GaussianBlur(7))
im=Image.composite(Image.new('RGBA',(W,H),(6,8,12,255)),im,shade)
# cracks: dark groove with a thin lit lip
over=Image.new('RGBA',(W*S,H*S),(0,0,0,0)); d=ImageDraw.Draw(over)
cr=[[(140,66),(122,118),(108,190)],[(152,268),(128,236),(108,190)],[(108,190),(84,232),(74,262)],[(122,118),(92,104)],[(92,342),(126,372),(156,402)],[(92,342),(78,312)],[(152,268),(140,316),(92,342)]]
for c in cr:
    p=[(x*S,y*S) for x,y in jag(c,4.5,11)]
    d.line([(x+2.2*S,y+1.4*S) for x,y in p],fill=(150,164,182,190),width=int(2.2*S))
    d.line(p,fill=(4,5,9,255),width=int(4.2*S),joint='curve')
# bare metal rim along the torn edges
for e in edges:
    p=[(x*S,y*S) for x,y in e if x<199 and 0<y<439]
    d.line([(x-3*S,y) for x,y in p],fill=(128,138,152,255),width=int(3*S)); d.line(p,fill=(5,6,10,255),width=int(7*S),joint='curve')
im.alpha_composite(over.resize((W,H),Image.LANCZOS))
from PIL import ImageChops
im.putalpha(ImageChops.multiply(a,keep)); im.save(out)
v=Image.new('RGB',(820,440),(90,96,104)); o=Image.open(src).convert('RGBA'); v.paste(o,(10,0),o); v.paste(im,(220,0),im)
for i,q in enumerate((o,im)):
    t=q.resize((25,55),Image.LANCZOS); v.paste(t.resize((100,220),Image.NEAREST),(480+i*140,100),t.resize((100,220),Image.NEAREST))
v.save(sys.argv[3])
