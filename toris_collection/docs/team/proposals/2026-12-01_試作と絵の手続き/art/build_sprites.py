import sys, json, base64, io
import numpy as np
from PIL import Image
from collections import deque
out_dir = sys.argv[1]
S = 'toris_app/assets/sprites/'
def pixelize(path, size=64, pad=3, colors=24):
    im = Image.open(path).convert('RGBA'); a = np.array(im)
    if a[0,0,3] > 0 and a[0,0,:3].min() > 235:   # white square background (mejiro)
        m = a[...,:3].min(-1) > 240; h, w = m.shape; seen = np.zeros_like(m)
        q = deque([(0,0),(0,w-1),(h-1,0),(h-1,w-1)])
        while q:
            y, x = q.popleft()
            if y<0 or x<0 or y>=h or x>=w or seen[y,x] or not m[y,x]: continue
            seen[y,x] = True; q.extend([(y+1,x),(y-1,x),(y,x+1),(y,x-1)])
        a[seen,3] = 0; im = Image.fromarray(a)
    im = im.crop(im.getbbox()); w, h = im.size; s = (size-2*pad)/max(w,h)
    im = im.resize((max(1,round(w*s)), max(1,round(h*s))), Image.BOX)
    a = np.array(im); alpha = a[...,3] > 110
    rgb = Image.fromarray(a[...,:3]).quantize(colors=colors, method=Image.Quantize.MEDIANCUT).convert('RGB')
    o = np.zeros((size,size,4), np.uint8); hh, ww = alpha.shape; oy = size-pad-hh; ox = (size-ww)//2
    o[oy:oy+hh, ox:ox+ww, :3] = np.array(rgb); o[oy:oy+hh, ox:ox+ww, 3] = alpha*255
    return Image.fromarray(o)
def b64(im):
    buf = io.BytesIO(); im.save(buf, 'PNG', optimize=True); return 'data:image/png;base64,' + base64.b64encode(buf.getvalue()).decode()
birds = ['northern_cardinal','carolina_wren','blue_jay','tufted_titmouse','mejiro','enaga','shijukara','suzume','hiyodori']
data = {}
for b in birds:
    new = pixelize(S + b + '_detail.png'); new.save(f'{out_dir}/{b}_new.png')
    data[b] = {'new': b64(new), 'old': b64(Image.open(S + b + '.png').convert('RGBA'))}
json.dump(data, open(f'{out_dir}/sprites.json','w'))
print({k: (len(v['new']), len(v['old'])) for k, v in data.items()})

