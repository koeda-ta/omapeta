# 紹介ページの映像から README 用の GIF を作る（1.8 倍速、キー表示を焼き込み、静止画と同じ場面から始める）
import subprocess,sys,json,re,html
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
site=Path(sys.argv[1]); tmp=Path(sys.argv[2]); tmp.mkdir(exist_ok=True); out=site/"readme"
S=1.8; F="/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Bold.ttf"
def clips(p): return {c["src"].split("/")[-1][:-4]:c for m in re.findall(r"data-clip='([^']*)'",p.read_text()) for c in json.loads(html.unescape(m))}
C={"ja":clips(site/"index.html"),"en":clips(site/"en/index.html")}
J=[("ja",n,960 if n=="history" else 720) for n in ("history","search-s","fill-s","multi","pin","image","color","drag","capture","localsend-s")]+[("en","history",960)]
def run(j):
    l,n,w=j; c=C[l][n]; src=(site if l=="ja" else site/"en")/c["src"]; name=n.replace("-s","")+("" if l=="ja" else "-en")
    st=c["start"]; ins=["-i",str(src)]; f=f"[0:v]setpts=PTS/{S},fps=15,scale={w}:-2:flags=lanczos[v0]"; last="v0"; k=0
    for i,(t,label) in enumerate(c["cues"]):
        if not label: continue
        nxt=c["cues"][i+1][0] if i+1<len(c["cues"]) else 1e9; png=tmp/f"{name}-{i}.png"; k+=1
        subprocess.run(["magick","-background","#ffcf33","-fill","#14302d","-font",F,"-pointsize","26","label:"+label,"-bordercolor","#ffcf33","-border","16x5","-strip",str(png)],check=True)
        ins+=["-i",str(png)]; f+=f";[{last}][{k}:v]overlay=(W-w)/2:H-h-12:enable='between(t,{t/S:.3f},{min(t+.8*S,nxt)/S-.01:.3f})'[v{k}]"; last=f"v{k}"
    a=st/S
    f+=f";[{last}]split[x][y];[x]trim=start={a:.3f},setpts=PTS-STARTPTS[p];[y]trim=end={a:.3f},setpts=PTS-STARTPTS[q];[p][q]concat=n=2:v=1,split[g][h];[g]palettegen=stats_mode=diff[pal];[h][pal]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle"
    o=out/(name+".gif"); subprocess.run(["ffmpeg","-y","-loglevel","error","-threads","2",*ins,"-filter_complex",f,"-loop","0",str(o)],check=True)
    return f"{o.name} {o.stat().st_size//1024}K"
with ThreadPoolExecutor(4) as e: print(*e.map(run,J))
