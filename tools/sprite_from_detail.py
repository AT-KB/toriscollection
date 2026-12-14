"""図鑑の大きい絵(`{id}_detail.png`、1024px)から、庭の小さい絵(`{id}.png`、64px)を作る。

CEO 2026-11-29 承認の「庭の見た目」A(鳥の絵の作り直し)。

## なぜ要るか
庭の64px絵25種は、**6つの型の色違い**だった(アルファの形の md5 が6種類しかない)。
メジロもエナガもショウジョウコウカンチョウも、同じ丸い体に色を塗っただけで、
木の上では見分けがつかなかった。一方、図鑑の大きい絵はデザインガイド
(`toris_collection/SPRITE_DESIGN_GUIDE.md`)どおりに描けている。
**小さい絵は描き起こさず、大きい絵から機械で作る。** 部長の試作
(2026-11-29 の `pixelize()`)で、メジロの目の輪・エナガの長い尾・
ショウジョウコウカンチョウの黒い顔と冠羽がはっきり出たので、それを道具にした。

## 手順(同じ入力から、いつも同じ出力)
 1. 白い四角の背景(24種のうち15種)は、**ふちから**塗りつぶして透過にする。
    ふちに触れている白だけを消すので、鳥の中の白(頬・腹・目の輪)は残る。
    大きい絵の**腹が透明に抜けている**種(`FILL_HOLES`)は、その穴を腹の色で埋める。
 2. 不透明な部分で切り抜く。枠は**粗く縮めてから**測る — 大きい絵の中には
    薄い補助線が残っているもの(Blue Jay)があり、そのまま測ると枠が画面いっぱいになる。
 3. 面積平均(BOX)で縮小する。長いほうの辺を 64 − 余白3×2 = 58 に合わせる。
 4. アルファを **2値化**(縮小後の濃さ 110 より上を残す)。体から離れた小さな汚れは
    縮める前(体の 0.5% 未満の塊)と後(2画素以下の離れ小島)の両方で落とす。
    体にわずかに触れていて落ちない汚れは、見て確かめたものだけ `ERASE` で消す。
 5. 不透明な画素だけで **24色に減色**。メディアンカットで20色 → 残り4色は
    **いちばん外れている色**に使う → 1回だけ平均に寄せる(ディザなし)。
    メディアンカットだけだと面積の大きい色が優先され、小さくても目立つ色
    (セジロコゲラの頭の赤、イカルの黄色いくちばし)が灰色に呑まれた。
 6. **足元をそろえる**。いちばん下の不透明な行を、作り直す前の絵と同じ行に置く
    (`tools/sprite_feet.json`)。枝にとまる位置は `tree_scene.dart` の
    `top = branchTop - size + branchH` で決まっていて、絵の中で足がどの行にあるかで
    見た目の高さが変わる。行をそろえれば、**とまる位置は1ピクセルも変わらない。**
    表に無い種(これから絵が来る種)は `_default`。
    横は真ん中。

大きい絵が無い種(コゲラ)は触らない。今の絵のまま。

## 使い方
    py -3 tools/sprite_from_detail.py                 # 大きい絵がある全種を作り直す
    py -3 tools/sprite_from_detail.py mejiro enaga    # 指定した種だけ
    py -3 tools/sprite_from_detail.py --check         # 今のファイルが道具の出力と一致するか
    py -3 tools/sprite_from_detail.py --sheet out.png # 書かずに、今の絵と新しい絵の見比べ表を作る

**新しい大きい絵を置いたら**: `--sheet` で見比べ表を作って目で見る → 道具を回す →
`py -3 tools/migration_audit.py`。`--check` の比較は画素で行う(PNG のバイト列ではない)。
"""
import argparse
import json
import os
import sys
from collections import deque

import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SPRITES = os.path.join(ROOT, "toris_app", "assets", "sprites")
FEET = os.path.join(ROOT, "tools", "sprite_feet.json")

SIZE = 64          # 庭の絵の大きさ
PAD = 3            # 左右と上の余白(下は足元の行で決まる)
COLORS = 24        # 減色の上限
EXTRA = 4          # そのうち「外れている色」に回す数
OUTLIER = 40       # これより近い色しか残っていなければ、外れ色はもう足さない(RGB の距離)
ALPHA_CUT = 110    # 縮小後、これより濃い画素だけを残す(2値化)
SPECK = 3          # これより小さい離れ小島(8近傍でつながる画素の数)は落とす
ISLAND = 0.005     # 大きい絵で、体の 0.5% 未満の離れた塊は汚れとして消す
WHITE = 240        # 白い四角の背景とみなす明るさ(RGB のいちばん暗い値)
COARSE = 8         # 切り抜きの枠を測るときの粗さ(細い線・薄い汚れを無視する)

# 大きい絵の中で、**体の一部が透明に抜けている**種。穴を、穴のふちの明るい色で埋める。
# どの種にも掛けると、脚と腹のあいだ(本当に何も無い所)まで埋まるので、
# 見て確かめた種だけをここに書く。
FILL_HOLES = {
    "tufted_titmouse": "大きい絵の白い腹が透明に抜けている(背景を消したときに腹の白まで"
                       "消えたらしい。細い輪郭線だけが残っている)。2026-11-29 に目で確かめた",
}
HOLE_CLOSE = 2     # 輪郭線の切れ目をつなぐ幅(px)。3 以上にすると脚のあいだまで閉じた
HOLE_MIN = 1000    # これより小さい穴(指のあいだ等)は埋めない(px、1024 の絵で)

# 大きい絵の汚れで、**体とわずかに触れていて**離れ小島として落とせないもの。
# 消す四角(x0, y0, x1, y1。1024 の絵の座標、終わりは含まない)。見て確かめたものだけ。
ERASE = {
    "tufted_titmouse": [
        ((482, 820, 514, 850),
         "左足の指の下の灰色の四角(24px ほど)。指の輪郭と1画素で触れていて、"
         "離れ小島の判定では落ちなかった。2026-11-29 に目で確かめた"),
    ],
}


def detail_ids():
    """大きい絵がある種。"""
    return sorted(f[:-len("_detail.png")] for f in os.listdir(SPRITES)
                  if f.endswith("_detail.png"))


def load_feet():
    """種 → 足元の行。`_default` は表に無い種の行。"""
    with open(FEET, encoding="utf-8") as f:
        raw = json.load(f)
    default = int(raw["_default"])
    feet = {k: int(v) for k, v in raw.items() if not k.startswith("_")}
    return feet, default


def _runs(row):
    """1行の True の連なり → [(始まり, 終わり+1), ...]。"""
    d = np.diff(np.concatenate(([0], row.astype(np.int8), [0])))
    return list(zip(np.nonzero(d == 1)[0].tolist(), np.nonzero(d == -1)[0].tolist()))


def _flood_from_border(mask):
    """[mask] のうち、画像のふちとつながっている部分(4近傍)。

    1画素ずつ追うと 100万画素で数秒かかるので、**行ごとの連なり**を単位に辿る。
    """
    h, w = mask.shape
    runs = [_runs(mask[y]) for y in range(h)]
    seen = [[False] * len(r) for r in runs]
    q = deque()
    for y in range(h):
        for i, (a, b) in enumerate(runs[y]):
            if y in (0, h - 1) or a == 0 or b == w:
                seen[y][i] = True
                q.append((y, i))
    out = np.zeros_like(mask, dtype=bool)
    while q:
        y, i = q.popleft()
        a, b = runs[y][i]
        out[y, a:b] = True
        for ny in (y - 1, y + 1):
            if 0 <= ny < h:
                for j, (c, d) in enumerate(runs[ny]):
                    if not seen[ny][j] and c < b and d > a:
                        seen[ny][j] = True
                        q.append((ny, j))
    return out


def _clear_white_square(a):
    """白い四角の背景を透過にする。背景が透過の絵はそのまま返す。"""
    rgb, alpha = a[..., :3], a[..., 3]
    white = (rgb.min(axis=2) > WHITE) & (alpha > 0)
    border = np.concatenate([white[0], white[-1], white[:, 0], white[:, -1]])
    if border.mean() < 0.5:
        return a
    a = a.copy()
    a[_flood_from_border(white), 3] = 0
    return a


def _dilate(m, r):
    """正方形 (2r+1)x(2r+1) で太らせる。"""
    out = m.copy()
    for d in range(1, r + 1):
        out[d:, :] |= m[:-d, :]
        out[:-d, :] |= m[d:, :]
    m2 = out.copy()
    for d in range(1, r + 1):
        out[:, d:] |= m2[:, :-d]
        out[:, :-d] |= m2[:, d:]
    return out


def _regions(mask):
    """[mask] の連結成分(4近傍)を、行ごとの連なりの組で返す。"""
    h = mask.shape[0]
    runs = [_runs(mask[y]) for y in range(h)]
    seen = [[False] * len(r) for r in runs]
    out = []
    for y0 in range(h):
        for i0 in range(len(runs[y0])):
            if seen[y0][i0]:
                continue
            seen[y0][i0] = True
            q, comp = deque([(y0, i0)]), []
            while q:
                y, i = q.popleft()
                a, b = runs[y][i]
                comp.append((y, a, b))
                for ny in (y - 1, y + 1):
                    if 0 <= ny < h:
                        for j, (c, d) in enumerate(runs[ny]):
                            if not seen[ny][j] and c < b and d > a:
                                seen[ny][j] = True
                                q.append((ny, j))
            out.append(comp)
    return out


def _fill_holes(a):
    """体の中の透明な穴を、穴のふちの明るい色で埋める(`FILL_HOLES` の種だけ)。"""
    body = a[..., 3] > 32
    closed = ~_dilate(~_dilate(body, HOLE_CLOSE), HOLE_CLOSE)
    holes = ~closed & ~_flood_from_border(~closed)
    fill = np.zeros_like(holes)
    for comp in _regions(holes):
        if sum(b - x for _, x, b in comp) >= HOLE_MIN:
            for y, x, b in comp:
                fill[y, x:b] = True
    if not fill.any():
        return a
    ring = _dilate(fill, 4) & body & (a[..., :3].min(axis=2) > 170)
    color = (np.median(a[..., :3][ring], axis=0).round().astype(np.uint8)
             if ring.any() else np.array([240, 240, 240], np.uint8))
    a = a.copy()
    a[fill, :3] = color
    a[fill, 3] = 255
    return a


def _drop_islands(a):
    """大きい絵の、体から離れた小さな汚れ(エボシガラの足もとの灰色の四角など)を消す。

    体の一部(指・爪)は脚で体とつながっているので消えない。いちばん大きい塊の
    [ISLAND] 未満の、離れた塊だけを透明にする。
    """
    body = a[..., 3] > 32
    regions = _regions(body)
    if len(regions) < 2:
        return a
    areas = [sum(b - x for _, x, b in comp) for comp in regions]
    limit = max(areas) * ISLAND
    a = a.copy()
    for comp, area in zip(regions, areas):
        if area < limit:
            for y, x, b in comp:
                a[y, x:b, 3] = 0
    return a


def _drop_specks(mask):
    """8近傍でつながる画素が [SPECK] 未満の離れ小島を落とす(64px の絵で)。"""
    h, w = mask.shape
    keep = mask.copy()
    seen = np.zeros_like(mask)
    for y in range(h):
        for x in range(w):
            if not mask[y, x] or seen[y, x]:
                continue
            seen[y, x] = True
            q, comp = deque([(y, x)]), []
            while q:
                cy, cx = q.popleft()
                comp.append((cy, cx))
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        ny, nx = cy + dy, cx + dx
                        if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            q.append((ny, nx))
            if len(comp) < SPECK:
                for cy, cx in comp:
                    keep[cy, cx] = False
    return keep


def _palette(px):
    """不透明な画素 (N,3) → (パレット (K,3), 各画素の番号 (N,))。K ≤ COLORS。"""
    strip = Image.fromarray(px.reshape(1, -1, 3), "RGB").quantize(
        colors=COLORS - EXTRA, method=Image.Quantize.MEDIANCUT,
        dither=Image.Dither.NONE)
    full = np.array(strip.getpalette(), dtype=np.int64).reshape(-1, 3)
    pal = full[np.unique(np.array(strip).reshape(-1))]
    p = px.astype(np.int64)

    def nearest(pl):
        d = ((p[:, None, :] - pl[None, :, :]) ** 2).sum(-1)
        return d.min(1), d.argmin(1)

    for _ in range(EXTRA):
        dist, _lab = nearest(pal)
        i = int(dist.argmax())
        if dist[i] <= OUTLIER ** 2:
            break
        pal = np.vstack([pal, p[i]])
    # 1回だけ、各色を「その色に割り当たった画素の平均」に寄せる。
    _d, lab = nearest(pal)
    pal = np.array([np.round(p[lab == k].mean(0)) if (lab == k).any() else pal[k]
                    for k in range(len(pal))], dtype=np.int64)
    _d, lab = nearest(pal)
    return pal.astype(np.uint8), lab


def _content_box(a):
    """鳥が描かれている枠(x0, y0, x1, y1)。粗く縮めてから測る。"""
    h, w = a.shape[:2]
    small = Image.fromarray(a[..., 3]).resize(
        (max(1, w // COARSE), max(1, h // COARSE)), Image.BOX)
    ys, xs = np.nonzero(np.array(small) > ALPHA_CUT)
    if len(ys) == 0:
        raise ValueError("不透明な部分が無い")
    sx, sy = w / small.size[0], h / small.size[1]
    return (int(xs.min() * sx), int(ys.min() * sy),
            min(w, int(np.ceil((xs.max() + 1) * sx))),
            min(h, int(np.ceil((ys.max() + 1) * sy))))


def pixelize(path, foot, fill_holes=False, erase=()):
    """大きい絵 → 64x64 RGBA の配列。足元(いちばん下の不透明な行)は [foot]。"""
    a = np.array(Image.open(path).convert("RGBA"))
    a = _clear_white_square(a)
    if fill_holes:
        a = _fill_holes(a)
    for (x0, y0, x1, y1), _why in erase:
        a[y0:y1, x0:x1, 3] = 0
    a = _drop_islands(a)
    x0, y0, x1, y1 = _content_box(a)
    im = Image.fromarray(a).crop((x0, y0, x1, y1))
    w, h = im.size
    # 横は余白の内側、縦は「上の余白 〜 足元の行」に収める。
    s = min((SIZE - 2 * PAD) / w, (foot + 1 - PAD) / h)
    # RGBA の縮小は Pillow が内部で乗算済みアルファにしてくれる
    # (透明な画素の色が縁に混ざらない)。
    im = im.resize((max(1, round(w * s)), max(1, round(h * s))), Image.BOX)
    sa = np.array(im)
    mask = _drop_specks(sa[..., 3] > ALPHA_CUT)
    ys, xs = np.nonzero(mask)
    if len(ys) == 0:
        raise ValueError("縮めたら何も残らなかった")
    sa, mask = (sa[ys.min():ys.max() + 1, xs.min():xs.max() + 1],
                mask[ys.min():ys.max() + 1, xs.min():xs.max() + 1])

    # 減色は**不透明な画素だけ**で行う(透明な所の色をパレットに混ぜない)。
    pal, lab = _palette(sa[..., :3][mask])
    rgb = sa[..., :3].copy()
    rgb[mask] = pal[lab]

    hh, ww = mask.shape
    top = foot - hh + 1
    left = (SIZE - ww) // 2
    if top < 0 or left < 0:
        raise ValueError(f"64px に収まらない({ww}x{hh}、足元 {foot})")
    out = np.zeros((SIZE, SIZE, 4), np.uint8)
    out[top:top + hh, left:left + ww, :3] = np.where(mask[..., None], rgb, 0)
    out[top:top + hh, left:left + ww, 3] = mask * 255
    return out


def build(bird_id, feet, default):
    return pixelize(os.path.join(SPRITES, f"{bird_id}_detail.png"),
                    feet.get(bird_id, default),
                    fill_holes=bird_id in FILL_HOLES,
                    erase=ERASE.get(bird_id, ()))


def _current(bird_id):
    p = os.path.join(SPRITES, f"{bird_id}.png")
    return np.array(Image.open(p).convert("RGBA")) if os.path.exists(p) else None


def _sheet(ids, feet, default, out_path):
    """今の絵と新しい絵の見比べ表。**空と葉の2色の地**に並べる(白いふちが見えるように)。"""
    zoom, cell = 3, SIZE * 3
    grounds = [(227, 239, 244), (156, 191, 138)]     # 庭の空 / 葉(tree_scene.dart)
    label_h = 18
    cols = 2 * len(grounds) + 1                       # 今×2地 / 新×2地 / 大きい絵
    im = Image.new("RGB", (cols * (cell + 8) + 8, len(ids) * (cell + label_h + 8) + 8),
                   (250, 250, 246))
    d = ImageDraw.Draw(im)
    for r, bid in enumerate(ids):
        y = 8 + r * (cell + label_h + 8)
        d.text((8, y), bid, fill=(40, 60, 40))
        y += label_h
        cur = _current(bid)
        new = build(bid, feet, default)
        for c, (arr, ground) in enumerate(
                [(cur, g) for g in grounds] + [(new, g) for g in grounds]):
            x = 8 + c * (cell + 8)
            tile = Image.new("RGBA", (cell, cell), ground + (255,))
            if arr is not None:
                sp = Image.fromarray(arr, "RGBA").resize((cell, cell), Image.NEAREST)
                tile.alpha_composite(sp)
            im.paste(tile.convert("RGB"), (x, y))
        big = Image.open(os.path.join(SPRITES, f"{bid}_detail.png")).convert("RGBA")
        big.thumbnail((cell, cell))
        x = 8 + (cols - 1) * (cell + 8)
        tile = Image.new("RGBA", (cell, cell), (255, 255, 255, 255))
        tile.alpha_composite(big, ((cell - big.size[0]) // 2, (cell - big.size[1]) // 2))
        im.paste(tile.convert("RGB"), (x, y))
    im.save(out_path)
    return im.size


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("ids", nargs="*", help="作る種(省略で大きい絵がある全種)")
    ap.add_argument("--check", action="store_true",
                    help="書かずに、今のファイルが道具の出力と一致するかだけ見る")
    ap.add_argument("--sheet", metavar="PNG",
                    help="書かずに、今の絵と新しい絵の見比べ表を作る")
    args = ap.parse_args(argv)

    have = detail_ids()
    ids = args.ids or have
    missing = [i for i in ids if i not in have]
    if missing:
        print(f"大きい絵(_detail.png)が無い: {', '.join(missing)}")
        return 1
    feet, default = load_feet()

    if args.sheet:
        size = _sheet(ids, feet, default, args.sheet)
        print(f"見比べ表: {args.sheet}  {size[0]}x{size[1]}  {len(ids)}種")
        return 0

    bad = []
    for bid in ids:
        new = build(bid, feet, default)
        if args.check:
            cur = _current(bid)
            if cur is None or cur.shape != new.shape or not np.array_equal(cur, new):
                bad.append(bid)
            continue
        Image.fromarray(new, "RGBA").save(
            os.path.join(SPRITES, f"{bid}.png"), "PNG", optimize=True)
        n = len({tuple(p) for p in new[new[..., 3] > 0][:, :3].tolist()})
        print(f"  {bid:28s} 足元 {feet.get(bid, default)}  {n}色")

    if args.check:
        if bad:
            print(f"道具の出力と違う: {len(bad)}/{len(ids)} 種 — {', '.join(bad)}")
            print("  py -3 tools/sprite_from_detail.py で作り直すこと")
            return 1
        print(f"一致: {len(ids)} 種(大きい絵から作った絵のまま)")
        return 0
    others = sorted(f[:-4] for f in os.listdir(SPRITES)
                    if f.endswith(".png") and not f.endswith("_detail.png")
                    and f[:-4] not in have)
    if others and not args.ids:
        print(f"大きい絵が無いので触っていない: {', '.join(others)}")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    raise SystemExit(main())
