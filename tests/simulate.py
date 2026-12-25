from pathlib import Path
import sys,unicodedata
from PIL import Image,ImageDraw,ImageFont
from lupa import lua52,lua53

root=Path(__file__).resolve().parent.parent
def span(s):
    return sum(2 if unicodedata.east_asian_width(c) in ('W','F') else 1 for c in s.decode())
def trunc(s,n):
    a=''
    for c in s.decode():
        if span((a+c).encode())>=n:break
        a+=c
    return a.encode()

def rect(x,y,w,h,color):
    global last,labels,used,canvas,draw
    x,y,w,h=map(int,(x,y,w,h))
    assert 1<=x<=W-w+1 and 1<=y<=H-h+1,(x,y,w,h)
    if w==W and h==H:
        labels={}
        used=set()
        canvas=Image.new("RGB",(W*9,H*18))
        draw=ImageDraw.Draw(canvas)
    if h==1 and w==W:
        used={a for a in used if a[1]!=y}
    draw.rectangle(((x-1)*9,(y-1)*18,(x+w-1)*9-1,(y+h-1)*18-1),fill='#%06x'%color)

def put(x,y,s,color):
    global count
    count+=1
    x,y=int(x),int(y)
    assert 1<=x<=W-span(s)+1 and 1<=y<=H,(x,y,s)
    labels[(x,y)]=s.decode()
    for a in range(x,x+span(s)):
        assert (a,y) not in used,(a,y,s)
        used.add((a,y))
    for c in s.decode():
        width=span(c.encode())
        draw.text(((x-1)*9+width*4.5,(y-.5)*18),c,font=cn if width==2 else mono,fill='#%06x'%color,anchor='mm')
        x+=width

def click(s):
    for (x,y),v in labels.items():
        if s.decode() in v:return x,y
    raise ValueError((s.decode(),list(labels.values())))

def snap(s):
    if engine==lua53:
        canvas.save(out/(s.decode()+str(W)+'.png'))

def init(w,h):
    global W,H
    W,H=w,h
    rect(1,1,W,H,0)
cn=ImageFont.truetype('msyh.ttc',15)
mono=ImageFont.truetype('consola.ttf',16)
out=Path(sys.argv[1])
out.mkdir(exist_ok=True)
count=0
init(80,25)
put(1,1,b'Test',0)
for x,y,s in [(2,1,b'overlap'),(80,5,b'wide'),(3,26,b'outside')]:
    try:put(x,y,s,0)
    except AssertionError:pass
    else:raise RuntimeError("Text geometry check failed")
for engine in (lua52,lua53):
    count=0
    lua=engine.LuaRuntime(encoding=None,unpack_returned_tuples=True)
    for f in (init,rect,put,click,snap,span,trunc):lua.globals()[f.__name__.encode()]=f
    lua.globals().program=(root/'cell8.lua').read_bytes()
    lua.execute((root/'tests'/'simulate.lua').read_bytes())
    print(engine.__name__,count,"text runs checked")
