import numpy as np
from PIL import Image
R='D:/NestEggWorktrees/umbrella/art/minigames/collector_round/'
import subprocess,io
get=lambda n: Image.open(io.BytesIO(subprocess.check_output(['git','-C','D:/NestEggWorktrees/umbrella','show','37ed43b2b:art/minigames/collector_round/'+n]))).convert('RGBA')
book=get('ledger.png'); f=get('ledger_fingers.png'); old=get('ledger_hand.png'); print(book.getbbox(),f.getbbox(),old.getbbox())
K=.68; WX,WY=175,333
h=f.crop(f.getbbox()); n=np.array(h).astype(float)
# 手指之間留著一段舊帳本的邊和白紙邊：只留皮膚和黑線
r,g,b,a=[n[...,i] for i in range(4)]
page=(abs(r-b)<34)&(r+g+b>230); cover=(r>52)&(r<135)&(g<62)&(b<66)&(r-g>28)
n[...,3]=np.where(page|cover,0,a); h=Image.fromarray(n.astype('uint8'))
h=h.resize((round(h.width*K),round(h.height*K)),Image.LANCZOS)
x=WX-10; y=round(WY-(337-267)*K)-14
W,H=old.size
hand=Image.new('RGBA',(W,H)); hand.alpha_composite(h,(x,y))
bk=book.resize((224,312),Image.LANCZOS); full=Image.new('RGBA',(W,H)); full.alpha_composite(bk,(59,0)); q=np.array(full); o2=np.array(old); q[:258,59:281]=np.where(o2[:258,59:281,3:]>200,o2[:258,59:281],q[:258,59:281]); q[258:292,57:283]=q[224:258,57:283][::-1]
q[:,57:285]=q[:,57:285][:,::-1].copy()   # 書口朝自己、書背朝外：名單才推得進去
full=Image.fromarray(q)
full.alpha_composite(hand)
full.save('ledger_hand.png'); hand.save('ledger_fingers.png')
o=Image.new('RGB',(W*4,H*2),(90,110,120))
for i,q in enumerate((old,full)): z=q.resize((W*2,H*2),Image.LANCZOS); o.paste(z,(i*W*2,0),z)
o.save('k.png')
