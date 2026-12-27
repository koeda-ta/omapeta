# 録った映像から、紹介ページの映像と静止画を作り、HTML の寸法・開始位置・キー表示を合わせる
import subprocess,os,json,re,html
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
S=Path(os.environ["OMAPETA_SHOTS"]); site=Path(os.environ["OMAPETA_PAGES"])
F="crop=1920:1352:0:0"
C={"history":(1,"hero",F),"history-s":(1,"hero","crop=960:1080:0:72"),"search":(1,"search","crop=1920:882:0:0"),"search-s":(1,"search","crop=960:330:0:72"),
 "multi":(1,"multi","crop=960:700:0:72"),"filter":(1,"filter","crop=1110:694:0:72"),
 "image":(2,"image","crop=958:1080:950:237"),"color":(2,"color","crop=958:720:950:237"),"edit":(2,"edit","crop=958:400:950:237"),"files":(2,"files","crop=940:588:0:72"),
 "fill":(3,"fill","crop=1920:792:0:0"),"fill-s":(3,"fill","crop=958:560:950:237"),"temporary":(3,"temporary","crop=940:640:0:72"),
 "pin":(4,"pin","crop=960:600:0:72"),"enlarge":(4,"enlarge","scale=1280:800:flags=lanczos"),"url":(4,"url","crop=958:672:950:237"),
 "localsend":(4,"localsend","crop=1920:882:0:0"),"localsend-s":(4,"localsend","crop=958:600:950:150"),
 "drag":(5,"drag","crop=1440:1080:0:0,scale=960:720:flags=lanczos"),"double":(5,"double","crop=958:672:950:237"),"capture":(5,"capture","scale=960:676:flags=lanczos")}
ENC=["-c:v","libx264","-preset","slow","-crf","21","-tune","animation","-threads","2","-colorspace","bt709","-color_primaries","bt709","-color_trc","bt709","-movflags","+faststart"]
def run(j):
    l,name=j; g,scene,vf=C[name]; b=f"{S}/work/{l}-{g}/v/{scene}"
    t0=float(open(b+".t0").read()); cues=[]
    if os.path.exists(b+".cue"):
        for x in open(b+".cue"): t,_,k=x.rstrip("\n").partition(" "); cues.append([round(float(t)-t0,2),k.strip()])
    dur=float(subprocess.check_output(["ffprobe","-v","error","-show_entries","format=duration","-of","csv=p=0",b+".mkv"]))
    if name=="history-s":
        a=next(t for t,k in cues if k=="Super + E"); z=next(t for t,k in cues if k=="Esc" and t>a)+.3; a-=.05
        vf=f"select='not(between(t,{a},{z}))',setpts=N/20/TB,"+vf; cues=[[round(t-(z-a if t>z else 0),2),k] for t,k in cues if not a<=t<=z]; dur-=z-a
    named=[t for t,k in cues if k]
    start={"hero":lambda:named[0]+.6,"search":lambda:named[-1]-.8,"multi":lambda:named[1]+.7,"image":lambda:dur-.8,"color":lambda:dur-.6,"edit":lambda:dur-.8,"fill":lambda:named[-1]-.6,"filter":lambda:named[1]+.7,"files":lambda:.3,"temporary":lambda:named[-1]-.5,
      "pin":lambda:cues[0][0]+.6,"enlarge":lambda:cues[0][0]+.9,"url":lambda:dur-.5,"localsend":lambda:named[1]+.5,"drag":lambda:dur-1,"double":lambda:dur-.6,"capture":lambda:4.4}[scene]()
    d=str(site)+("/img/" if l=="ja" else "/en/img/")
    subprocess.run(["ffmpeg","-y","-loglevel","error","-i",b+".mkv","-an","-vf",vf+",scale=out_color_matrix=bt709:out_range=tv,format=yuv420p",*ENC,d+name+".mp4"],check=True)
    subprocess.run(f"ffmpeg -loglevel error -ss {start:.2f} -i '{d+name}.mp4' -frames:v 1 -f image2pipe -c:v ppm - | magick - -strip -quality 90 -define webp:method=6 '{d+name}.webp'",shell=True,check=True)
    return (l,name),{"start":round(start,2),"cues":cues}
with ThreadPoolExecutor(6) as ex: K=dict(ex.map(run,[(l,n) for l in ("ja","en") for n in C]))
def size(p): return subprocess.check_output(["magick","identify","-format","%w %h",str(p)],text=True).split()
for l,f in (("ja","index.html"),("en","en/index.html")):
    base=(site/f).parent/"img"
    subprocess.run(["magick",f"{S}/work/{l}-3/v/settings.png","-crop","958x700+950+237","+repage","-strip","-quality","90",str(base/"record.webp")],check=True)
    p=site/f; s=p.read_text()
    def clip(m):
        cs=json.loads(html.unescape(m[1]))
        for c in cs: c.update(K[l,c["src"].split("/")[-1][:-4]])
        return "data-clip='"+json.dumps(cs,ensure_ascii=False,separators=(",",":"))+"'"
    s=re.sub(r"data-clip='([^']*)'",clip,s)
    def dims(m):
        w,h=size(base/(m[2]+".webp")); return f'{m[1]}img/{m[2]}.webp" width="{w}" height="{h}"'
    s=re.sub(r'((?:src|srcset)=")img/([\w-]+)\.webp" width="\d+" height="\d+"',dims,s)
    p.write_text(s)
json.dump({f"{l}/{n}":v for (l,n),v in K.items()},open(S/"clips.json","w"),ensure_ascii=False)
