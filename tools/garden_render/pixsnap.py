"""Snap a small garden render to a designed hue-shifted palette (light ordered dither on gradients), scale it up by whole pixels,
and paste chibi birds on the same grid. usage: py -3 pixsnap.py <dir> <name> [scale]"""
import sys, os
import numpy as np
from PIL import Image
out, name = sys.argv[1], sys.argv[2]; K = int(sys.argv[3]) if len(sys.argv) > 3 else 5
ramps = {
 "sky":   ["3f5f9a", "5a7ab8", "7d9bcc", "a7bfdc", "d6e2ee", "f2f4f0"],
 "haze":  ["466e55", "5d8268", "7f9c90", "98aeac", "b3c4bc", "cdd8cc"],
 "leaf":  ["1d3529", "2b4d31", "3b6536", "52803b", "6e9a43", "91b552", "bccf67"],
 "grass": ["35532a", "4a6e31", "618a3a", "7aa346", "97bc58"],
 "bark":  ["2a211b", "45372b", "655140", "88735b", "ad987c"],
 "soil":  ["452f22", "684b33", "8b6b49", "ad8c65", "ccae86"],
 "stone": ["3a3c37", "5b5d57", "82837c", "aaa99f"],
 "water": ["28465a", "47697e", "7898aa", "b4cad4"],
}
pal = np.array([[int(h[i:i+2], 16) for i in (0, 2, 4)] for r in ramps.values() for h in r], dtype=np.float32)
def to_oklab(rgb):
    c = rgb / 255.0; c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    l = 0.4122214708*c[...,0] + 0.5363325363*c[...,1] + 0.0514459929*c[...,2]
    m = 0.2119034982*c[...,0] + 0.6806995451*c[...,1] + 0.1073969566*c[...,2]
    s = 0.0883024619*c[...,0] + 0.2817188376*c[...,1] + 0.6299787005*c[...,2]
    l, m, s = np.cbrt(l), np.cbrt(m), np.cbrt(s)
    return np.stack([0.2104542553*l + 0.7936177850*m - 0.0040720468*s, 1.9779984951*l - 2.4285922050*m + 0.4505937099*s, 0.0259040371*l + 0.7827717662*m - 0.8086757660*s], -1)
P = to_oklab(pal)
im = np.asarray(Image.open(os.path.join(out, name + "_bg.png")).convert("RGB"), dtype=np.float32)
L = to_oklab(im); H, W = L.shape[:2]
d = ((L[:, :, None, :] - P[None, None, :, :]) ** 2).sum(-1)
i1 = d.argmin(-1); d1 = np.take_along_axis(d, i1[..., None], -1)[..., 0]
d2m = d.copy(); np.put_along_axis(d2m, i1[..., None], np.inf, -1); i2 = d2m.argmin(-1); d2 = np.take_along_axis(d2m, i2[..., None], -1)[..., 0]
bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], dtype=np.float32) / 16.0
th = np.tile(bayer, (H // 4 + 1, W // 4 + 1))[:H, :W]
ratio = np.sqrt(d1) / (np.sqrt(d1) + np.sqrt(d2) + 1e-9)
idx = np.where((ratio * 0.7 > th) & (np.sqrt(d2) < 0.05), i2, i1)
small = Image.fromarray(pal[idx].astype(np.uint8)); small.save(os.path.join(out, name + "_snap.png"))
spr = "C:/Users/kubok/OneDrive/Desktop/Agent/toriscollection/toris_app/assets/sprites/chibi/"
birds = [("mejiro", 860, 300), ("hiyodori", 760, 560), ("shijukara", 400, 1150), ("suzume", 840, 1160), ("kawasemi", 520, 930)]
big = small.resize((W * K, H * K), Image.NEAREST).convert("RGBA")
for sid, x, y in birds:
    s = Image.open(spr + sid + ".png").convert("RGBA"); s = s.resize((s.width * K, s.height * K), Image.NEAREST)
    big.alpha_composite(s, ((x - s.width // 2) // K * K, (y - s.height) // K * K))
big.convert("RGB").save(os.path.join(out, name + "_pal_birds.png")); print(name, "colours used:", len(small.getcolors(4096)))
