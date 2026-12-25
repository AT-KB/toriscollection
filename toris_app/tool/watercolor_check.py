"""案B「水彩ボケ絵本庭」の判定テスト(issue #49)。

問い: 背景を一段引いても、**鳥は読めるまま**か。
  ① グレースケールでも鳥が背景から読めるか(輝度の差)
  ② 1/4に縮小しても鳥が分かるか
やり方: 庭の絵(1080x1350)の鳥の止まれる場所ごとに、ちびドットの鳥を置いた合成を
  [なし] そのまま / [案B] 背景だけ 彩度0.74・明度圧縮0.84・1/3で読み込んで引き伸ばす(アプリの scene_layers.dart と同じ数)
の2通り作り、鳥の輝度と、鳥のまわりの背景の輝度の差(0〜255)を測る。鳥には何も掛けない。
読める = 差の中央値が 24 以上(約10%)。1/4縮小は、合成を面積平均で 1/4 にしてから同じ測り方。
実行: python tool/watercolor_check.py   (PIL と numpy が要る)
"""
import json
import statistics
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
import os
SAT, SQUEEZE, SOFT = 0.74, 0.84, 3
TARGET = float(os.environ.get('TARGET', 190))
BIRDS = ['suzume', 'aoji', 'mejiro', 'american_robin', 'northern_cardinal', 'blue_jay']
THRESH = 24.0


def lum(a):  # Rec.601
    return a[..., 0] * 0.299 + a[..., 1] * 0.587 + a[..., 2] * 0.114


def watercolor(img):
    w, h = img.size
    small = img.resize((round(w / SOFT), round(h / SOFT)), Image.BILINEAR)
    soft = np.asarray(small.resize((w, h), Image.BILINEAR), dtype=np.float64)
    y = lum(soft)[..., None]
    out = SQUEEZE * (y + SAT * (soft - y)) + (1 - SQUEEZE) * TARGET
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def contrast(bg, sprite, foot, dot, shrink):
    sw, sh = sprite.size
    big = sprite.resize((sw * dot, sh * dot), Image.NEAREST)
    comp = bg.copy()
    x0, y0 = int(foot[0] - big.size[0] / 2), int(foot[1] - big.size[1])
    comp.paste(big, (x0, y0), big)
    mask = Image.new('L', comp.size, 0)
    mask.paste(big.split()[3].point(lambda v: 255 if v > 0 else 0), (x0, y0))
    if shrink > 1:
        size = (comp.size[0] // shrink, comp.size[1] // shrink)
        comp = comp.resize(size, Image.BOX)
        mask = mask.resize(size, Image.BOX)
    m = np.asarray(mask, dtype=np.float64) / 255.0
    L = lum(np.asarray(comp.convert('RGB'), dtype=np.float64))
    inside = m > 0.99
    if inside.sum() < 4:
        return None
    ys, xs = np.nonzero(inside)
    pad = max(2, 8 // shrink)
    y0b, y1b, x0b, x1b = max(0, ys.min() - pad), ys.max() + pad, max(0, xs.min() - pad), xs.max() + pad
    ring = np.zeros_like(inside)
    ring[y0b:y1b + 1, x0b:x1b + 1] = True
    ring &= (m < 0.01)
    if ring.sum() < 4:
        return None
    return abs(float(np.median(L[inside])) - float(np.median(L[ring])))


def main():
    rows = []
    for scene in ['satoyama', 'backyard']:
        meta = json.load(open(ROOT / 'assets/garden' / f'{scene}.json'))
        base = Image.open(ROOT / 'assets/garden' / meta['image']).convert('RGB')
        wc = watercolor(base)
        sprites = [Image.open(ROOT / 'assets/sprites/chibi' / f'{b}.png').convert('RGBA') for b in BIRDS
                   if (ROOT / 'assets/sprites/chibi' / f'{b}.png').exists()]
        per = meta['perches']
        picks = per[::max(1, len(per) // 40)]
        for shrink in (1, 4):
            for name, bg in (('なし', base), ('案B', wc)):
                v = []
                for p in picks:
                    for sp in sprites:
                        c = contrast(bg, sp, (p['x'], p['y']), p['dot'], shrink)
                        if c is not None:
                            v.append(c)
                ok = sum(1 for c in v if c >= THRESH) / len(v)
                rows.append((scene, shrink, name, statistics.median(v), ok, len(v)))
    print('絵\t縮小\t背景\t輝度差の中央値\t読める割合(>= %d)\t件数' % THRESH)
    for s, k, n, m, ok, c in rows:
        print(f'{s}\t1/{k}\t{n}\t{m:.1f}\t{ok * 100:.0f}%\t{c}')


if __name__ == '__main__':
    sys.exit(main())
