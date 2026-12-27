# 画面の一部を 20fps で録る。引数: 出力先 [cursor]。GEO で範囲を変える。SIGTERM で終わる
import subprocess,sys,time,signal,os
out=sys.argv[1]; geo=os.environ.get("GEO","160,62 960x676"); W,H=(int(v)*2 for v in geo.split()[1].split("x"))
g=["grim","-g",geo,"-s","2","-t","ppm"]+(["-c"] if "cursor" in sys.argv else [])+["-"]
stop=[]; signal.signal(signal.SIGTERM,lambda *a:stop.append(1))
def shot(): return subprocess.run(g,capture_output=True).stdout.split(b"\n",3)[3]
f=shot(); assert len(f)==W*H*3,len(f)
ff=subprocess.Popen(["ffmpeg","-y","-loglevel","error","-f","rawvideo","-pix_fmt","rgb24","-s",f"{W}x{H}","-r","20","-i","-","-c:v","libx264rgb","-preset","ultrafast","-qp","0","-threads","2",out+".mkv"],stdin=subprocess.PIPE)
t0=time.time(); open(out+".t0","w").write(str(t0)); n=0
while not stop:
    ff.stdin.write(f); n+=1
    time.sleep(max(0,t0+n/20-time.time()))
    f=shot()
    while n<(time.time()-t0)*20-1: ff.stdin.write(f); n+=1
ff.stdin.close(); ff.wait()
