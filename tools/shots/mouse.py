# wlr-virtual-pointer を直接話す撮影用マウス。引数: move x y | down | up | wait 秒
import os, socket, struct, sys, time
s=socket.socket(socket.AF_UNIX); s.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"],os.environ["WAYLAND_DISPLAY"]))
def send(obj,op,data=b""): s.sendall(struct.pack("<IHH",obj,op,8+len(data))+data)
def text(v): b=v.encode()+b"\0"; return struct.pack("<I",len(b))+b+b"\0"*(-len(b)%4)
send(1,1,struct.pack("<I",2)); send(1,0,struct.pack("<I",3))
buf=b""; found=None; done=False
while not done:
    buf+=s.recv(65536)
    while len(buf)>=8:
        obj,op,size=struct.unpack("<IHH",buf[:8])
        if len(buf)<size: break
        body,buf=buf[8:size],buf[size:]
        if obj==2 and op==0:
            name,n=struct.unpack("<II",body[:8])
            if body[8:8+n-1]==b"zwlr_virtual_pointer_manager_v1": found=name
        if obj==3: done=True
send(2,0,struct.pack("<I",found)+text("zwlr_virtual_pointer_manager_v1")+struct.pack("<II",1,4))
send(4,0,struct.pack("<II",0,5))
t=lambda:int(time.monotonic()*1000)&0xffffffff
time.sleep(.3); a=sys.argv[1:]
while a:
    c=a.pop(0)
    if c=="move": x,y=int(a.pop(0)),int(a.pop(0)); send(5,1,struct.pack("<IIIII",t(),x,y,1280,800))
    elif c in("down","up"): send(5,2,struct.pack("<III",t(),0x110,c=="down"))
    elif c=="wait": time.sleep(float(a.pop(0))); continue
    send(5,4); time.sleep(.06)
