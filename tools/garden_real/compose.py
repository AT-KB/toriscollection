"""描いた植物(out/*.png)を京都の庭に重ねて、見本の絵3枚を out/ に書く。アプリの素材は変えない。"""
import json,os,random
from PIL import Image,ImageFilter,ImageEnhance,ImageDraw
import numpy as np
H0=os.path.dirname(os.path.abspath(__file__))+"/"
R=H0+"../../toris_app/assets/"
OUT=H0+"out/"
def bird(im,n,x,y,dot):
    b=Image.open(R+f'sprites/chibi/{n}.png').convert('RGBA'); b=b.resize((b.width*dot,b.height*dot),Image.NEAREST)
    im.alpha_composite(b,(int(x-b.width/2),int(y-b.height)))
def small(p):
    t=Image.open(p).convert('RGBA');a=np.asarray(t).astype('float32');a=a.copy();al=a[...,3:]/255;a[...,:3]*=al
    o=np.stack([np.asarray(Image.fromarray(a[...,i]).resize((1080,1350),Image.LANCZOS)) for i in range(4)],-1);A=np.clip(o[...,3:],0,255);o[...,:3]=np.where(A>.5,o[...,:3]*255/np.maximum(A,.5),0);o[...,3:]=A
    return o.clip(0,255)
APPBG=Image.open(R+'garden/satoyama.jpg').convert('RGB')
K=Image.open(H0+'kyoto_bg.jpg').convert('RGB')   # 餌台を低く・切り株なし(作り方は README)
DY=108   # 餌台を下げた分(1080x1350 の絵で)
def pale(sky=.16,gnd=.30,sat=.84):
    a=np.asarray(ImageEnhance.Color(K).enhance(sat)).astype(float);y=np.arange(1350)[:,None,None]
    k=sky+(gnd-sky)*np.clip((y-420)/330,0,1);return Image.fromarray((a*(1-k)+np.array([243,247,234])*k).clip(0,255).astype('uint8')).convert('RGBA')
SS=4
def polymask(polys):
    m=Image.new('L',(1080*SS,1350*SS));d=ImageDraw.Draw(m)
    for p in polys:d.polygon([(x*SS,y*SS) for x,y in p],fill=255)
    return np.asarray(m.resize((1080,1350),Image.LANCZOS)).astype(float)/255
FEED=[[(x,min(y+DY,1050)) for x,y in p] for p in [[(461,787),(632,786),(632,811),(461,811)],[(503,753),(537,710),(552,709),(586,753),(580,756),(580,788),(511,788),(511,755)],[(503,811),(585,811),(585,824),(503,824)],[(531,824),(557,824),(557,1050),(533,1050)]]]
def grass(feet,seed=1):
    r=random.Random(seed);P=[]
    for x,y,w,h in feet:
        for _ in range(int(w*.9)):
            bx=x+r.uniform(-w,w);H=h*r.uniform(.45,1);t=r.uniform(-.35,.35)*H;ww=max(.9,h*.055);P.append([(bx-ww,y+4),(bx+ww,y+4),(bx+t,y-H)])
    return polymask(P)
def layer(name,feet,behind=True,part='all'):
    o=small(OUT+f'{name}_{part}.png');m=np.zeros((1350,1080))
    if behind:m=np.maximum(m,polymask(FEED))
    if feet:m=np.maximum(m,grass(feet))
    o[...,3]*=(1-m);return Image.fromarray(o.astype('uint8'),'RGBA')
def current():
    """いまのアプリの切り抜きを、植える場所どおりに重ねた絵(比べる用)。"""
    d=R+'garden/plants/kyoto/';c=json.load(open(d+'plants_kyoto.json'))['plants'];im=APPBG.convert('RGBA');sp={'kaki':3,'nanten':4,'momiji':1,'pine':2}
    for k in sorted(sp,key=lambda k:-c[k][str(sp[k])]['d']):
        e=c[k][str(sp[k])];im.alpha_composite(Image.open(d+e['image']).convert('RGBA'),(e['x0'],e['y0']))
    return im
from PIL import ImageFont
F=lambda n:ImageFont.truetype('/usr/share/fonts/opentype/ipafont-gothic/ipag.ttf',n)
im=pale(sky=.10,gnd=.30,sat=.86)
G={'k_momiji':([(431,846,14,20)],1),'k_kaki':([(664,879,17,22)],1),'k_pine':(None,1),'k_nanten':([(165,1182,85,62)],0)}
L={n:layer(n,f,b) for n,(f,b) in G.items()}
for n in('k_momiji','k_kaki','k_pine','k_nanten'):im.alpha_composite(L[n])
im.convert('RGB').save(OUT+'kyoto4_nobird.png')
for b,x,y,d in(('uso',352,664,4),('mejiro',652,604,4),('shijukara',884,768,5),('jou_bitaki',206,836,6)):bird(im,b,x,y,d)
im.convert('RGB').save(OUT+'kyoto4_C_garden.png')
now=current()
c=json.load(open(R+'garden/plants/kyoto/plants_kyoto.json'))['plants']
for b,k,s,d in(('uso','momiji',1,4),('mejiro','kaki',3,4),('shijukara','pine',2,5),('jou_bitaki','nanten',4,6)):
    p=c[k][str(s)]['perches'][0];bird(now,b,p['x'],p['y'],d)
W,H=864,1080;o=Image.new('RGB',(W*2+24,H+64),'white');d=ImageDraw.Draw(o)
for i,(x,t) in enumerate(((now,'いま'),(im,'C案の見本'))):o.paste(x.convert('RGB').resize((W,H),Image.LANCZOS),(i*(W+24),64));d.text((i*(W+24)+8,12),t,fill=(40,50,40),font=F(38))
o.save(OUT+'kyoto4_before_after.png')
o=Image.new('RGB',(2040,680),(222,232,214));d=ImageDraw.Draw(o)
for i,(k,t) in enumerate((('kaki','カキ'),('momiji','イロハモミジ'),('nanten','ナンテン'),('pine','アカマツ'))):
    e=Image.open(OUT+f'c_{k}_all.png').convert('RGBA').resize((510,595),Image.LANCZOS);o.paste(e,(i*510,75),e);d.text((i*510+24,20),t,fill=(40,50,40),font=F(36))
o.save(OUT+'kyoto4_closeup.png')
