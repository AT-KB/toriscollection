"""庭に出る**鳥でない仲間**のちびドット(リス・タカ)。出力は `toris_app/assets/sprites/animals/{id}.png`。

`feeder_chain`(開放型の餌台 → リスが来る → リスがタカを呼ぶ)のとき、シャーロットの裏庭の絵の上に出す
(`toris_collection/docs/team/proposals/2026-12-02_庭の絵をアプリに入れる_設計.md` §5)。
前は絵文字(🐿️・🦅)だったが、写実の絵の上では浮くので、鳥と同じちびドットにする。

- タカ = クーパーハイタカ(Cooper's Hawk)。北米の裏庭の餌台で小鳥を狙う代表。鳥のちびドットと同じ体の作り
  (`tools/chibi_sprites.py` の `make`)で、大きい鳥の枠(25×22)。青みの灰色の背、黒っぽい頭、
  胸に赤茶の横じま、長い尾に帯、黄色い脚とくちばしの付け根、橙の目。
- リス = トウブハイイロリス(Eastern Gray Squirrel)。座って種を持つ形。灰色、白い腹、
  ふちの白っぽいふさふさの尾を背中に立てる。枠 24×22。
- 決まりは鳥と同じ: 右向き・2頭身・ふちは黒にせず隣の色を暗くした色・アルファは 0 か 255・
  **いちばん下の行が足**。

鳥の一覧(`chibi_sprites.py --check`)は「鳥でないファイル」があると落ちるので、フォルダを分けている。

    py -3 tools/chibi_animals.py                 # 2つとも書き出す
    py -3 tools/chibi_animals.py --check         # 今のファイルが道具の出力と一致するか
    py -3 tools/chibi_animals.py --sheet out.png # 書かずに、鳥と並べた見本を作る(大きさの見比べ用)
"""
import argparse
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from chibi_sprites import (L, LONG_TAIL, SPECIES, andf, box, colsel, hx, in_c, in_e, in_p, make, reg)  # noqa: E402

OUT_DIR = os.path.join(HERE, "..", "toris_app", "assets", "sprites", "animals")

HAWK = {"k": L, "tail": LONG_TAIL,
        "head": (11.0, 6.1, 4.3), "body": (8.9, 11.0, 5.4, 3.7), "belly": (8.4, 8.0), "wing": (7.6, 10.6, 3.9, 2.6),
        "bill": [(14.6, 5.2), (16.7, 5.5), (17.3, 6.4), (16.8, 7.4), (14.6, 7.3)],
        "c": {"body": "#6E7B8F", "head": "#8F98A6", "wing": "#5A677C", "tail": "#6E7B8F", "belly": "#F4EBDF",
              "bill": "#33353A", "legs": "#E8BA3A", "eye": "#2A1E18", "iris": "#E8782A"},
        "eye": [(13.0, 5.05), (13.0, 5.8)], "iris": [(13.0, 5.05)],
        "marks": [(box(0, 99, 0, 3.9, "head"), "#2F3644"),                                        # dark cap
                  (box(0, 11.4, 0, 99, "head"), "#5F6B7E"),                                         # nape, like the back
                  (lambda X, Y, r, x, y: r == "body" and X >= 8.4 and Y >= 8.0 and y % 2 == 1, "#C96E3A"),   # barred breast
                  (colsel(reg("tail"), 3, 0), "#2C323C"),                                           # banded tail
                  (andf(reg("bill"), lambda X, Y, r, x, y: X < 15.5), "#E8BA3A")]}                  # yellow cere


def make_squirrel():
    """座って種を持つトウブハイイロリス。24×22、右向き、いちばん下の行が足。"""
    W, H = 24, 22
    tail_path = [(8.6, 18.4, 2.9), (6.0, 16.2, 3.4), (4.6, 12.8, 3.7), (4.6, 9.0, 3.7), (6.0, 5.6, 3.4), (8.4, 3.5, 2.8), (10.6, 3.2, 2.0), (11.9, 4.2, 1.4)]
    C = {"tail": "#7F7A73", "fringe": "#DCD8D0", "tailshade": "#5E5A55", "body": "#9E9387", "flank": "#A48C70",
         "belly": "#F3EFE7", "head": "#A79F94", "muzzle": "#E4DFD6", "ear": "#8C847A", "earin": "#D9AFA6",
         "paw": "#B3ACA2", "seed": "#4E3E30", "seedline": "#D8C9A2", "haunch": "#948A7E", "foot": "#7B7369",
         "eye": "#1E1B19", "nose": "#7A4E4A"}
    reg_ = {}
    for y in range(H):
        for x in range(W):
            X, Y = x + .5, y + .5
            r = None
            dmin = min(((X - px) ** 2 + (Y - py) ** 2) ** .5 - pr for px, py, pr in tail_path)
            if dmin <= 0:
                r = "fringe" if (dmin > -1.1 and X < 10.5) else "tail"
            if in_e(X, Y, 13.0, 15.4, 4.8, 5.4):
                r = "belly" if (X >= 14.2 and Y >= 11.8) else ("flank" if X < 11.2 and Y > 13.0 else "body")
            if in_e(X, Y, 12.0, 19.0, 3.1, 2.2):
                r = "haunch"
            if in_c(X, Y, 16.4, 8.0, 4.4):
                r = "muzzle" if (X >= 17.9 and Y >= 8.4) else "head"
            if in_p(X, Y, [(13.4, 5.4), (14.0, 2.2), (16.0, 4.6)]):
                r = "ear"
            if in_e(X, Y, 18.6, 12.8, 1.6, 1.1):
                r = "paw"
            if in_e(X, Y, 19.9, 11.6, 1.1, 1.3):
                r = "seed"
            if r:
                reg_[(x, y)] = r
    col = {p: C[r] for p, r in reg_.items()}
    for (x, y), r in reg_.items():               # the tail where it meets the back is in shadow, so the two read apart
        if r in ("tail", "fringe") and any(reg_.get((x + dx, y + dy)) in ("body", "flank", "haunch", "head", "ear") for dx, dy in ((1, 0), (0, 1), (1, 1), (0, -1))):
            col[(x, y)] = C["tailshade"]
    col[(14, 3)] = C["earin"]
    col[(19, 11)] = C["seedline"]
    for x in range(12, 17):                      # the bottom row is the feet
        col[(x, H - 1)] = C["foot"]
    for p in [(17, 6), (18, 6), (17, 7), (18, 7)]:   # a big glossy eye
        col[p] = C["eye"]
    col[(17, 6)] = "#FFFFFF"
    col[(20, 8)] = C["nose"]
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    px = im.load()
    for (x, y), cc in col.items():
        px[x, y] = hx(cc)
    solid = set(col)
    for y in range(H):                           # the rim: the neighbour's colour, darkened (never black)
        for x in range(W):
            if (x, y) in solid:
                continue
            nb = [hx(col[(x + dx, y + dy)]) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if (x + dx, y + dy) in solid]
            if nb:
                rr = sum(q[0] for q in nb) / len(nb); gg = sum(q[1] for q in nb) / len(nb); bb = sum(q[2] for q in nb) / len(nb)
                f = 0.42 if (rr + gg + bb) / 3 > 70 else 0.75
                px[x, y] = (int(rr * f + 22 * (1 - f)), int(gg * f + 18 * (1 - f)), int(bb * f + 16 * (1 - f)), 255)
    bbox = im.getbbox()                          # the rim may add a row below the feet: keep the feet as the bottom row
    if bbox and bbox[3] < H:
        im = im.crop((0, 0, W, bbox[3]))
    return im


ANIMALS = {"hawk": lambda: make(HAWK), "squirrel": make_squirrel}


def _same(a, b):
    return a.size == b.size and a.convert("RGBA").tobytes() == b.convert("RGBA").tobytes()


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--sheet", metavar="PNG")
    a = ap.parse_args(argv)
    if a.sheet:
        S = 6
        items = [(k, f()) for k, f in ANIMALS.items()] + [(b, make(SPECIES[b])) for b in ("blue_jay", "northern_cardinal", "carolina_chickadee", "mourning_dove")]
        sheet = Image.new("RGBA", (len(items) * 30 * S, 34 * S), (226, 236, 214, 255))
        d = ImageDraw.Draw(sheet)
        for i, (k, im) in enumerate(items):
            big = im.resize((im.width * S, im.height * S), Image.NEAREST)
            sheet.alpha_composite(big, (i * 30 * S + (30 * S - big.width) // 2, 30 * S - big.height))
            d.text((i * 30 * S + 6, 31 * S), f"{k} {im.width}x{im.height}", fill=(40, 60, 40, 255))
        sheet.save(a.sheet)
        print("見本:", a.sheet)
        return 0
    os.makedirs(OUT_DIR, exist_ok=True)
    bad = []
    for k, f in ANIMALS.items():
        p = os.path.join(OUT_DIR, f"{k}.png")
        im = f()
        if a.check:
            if not os.path.exists(p):
                bad.append(f"{k}(ファイルが無い)")
            else:
                with Image.open(p) as cur:
                    if not _same(cur, im):
                        bad.append(k)
        else:
            im.save(p)
            print("書いた:", p, im.size)
    if a.check:
        if bad:
            print("道具の出力と違う:", ", ".join(bad), " — py -3 tools/chibi_animals.py で作り直すこと")
            return 1
        print(f"一致: {len(ANIMALS)} 種(リス・タカ)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
