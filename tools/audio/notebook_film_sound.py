"""存錢本動畫的聲音（NE-685）：換手翻紙、每一筆的寫字聲、劃掉那一下。時間照 shot_notebook.gd 算；在專案根目錄跑，輸出 audio/film/notebook.ogg。"""
import json,math,random,subprocess
R=30*1.0; random.seed(4)
S=json.load(open('data/films/notebook_strokes.json',encoding='utf-8'))
t=2.75; ev=[('audio/sfx/yong_page_pick_02.ogg',1.80,.33,-9)]
WR=[("800",54,0,300),("800_strike",54,.75,420),("明早",50,.45,330)]
n=0
for w,h,p,v in WR:
    t+=p
    for s in S[w]:
        L=sum(math.dist(a,b) for a,b in zip(s['points'],s['points'][1:]))*h
        d=max(L/v,.05); a=0
        while a<d:
            l=min(.19,d-a); n=n%5+1
            ev.append((f'audio/sfx/yong_ledger_write_0{n}.ogg',t+a,max(l,.06),-3 if 'strike' in w else -7+random.uniform(-2,1))); a+=.15
        t+=d+.075
print('寫到',round(t,2),len(ev))
cmd=['ffmpeg','-y','-v','error']; f=''
for i,(p,at,l,g) in enumerate(ev):
    cmd+=['-i',p]; f+=f'[{i}]atrim=0:{l:.3f},afade=t=out:st={max(l-.03,0):.3f}:d=0.03,volume={g:.1f}dB,aformat=sample_rates=44100:channel_layouts=mono,adelay={int(at*1000)}[a{i}];'
f+=''.join(f'[a{i}]' for i in range(len(ev)))+f'amix=inputs={len(ev)}:normalize=0,apad=whole_dur=10,atrim=0:10[o]'
import os; os.makedirs('audio/film',exist_ok=True)
subprocess.run(cmd+['-filter_complex',f,'-map','[o]','-c:a','libvorbis','-q:a','4','audio/film/notebook.ogg'],check=True)
