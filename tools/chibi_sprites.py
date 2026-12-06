"""庭の鳥の**ちびドット**(全43種)を作る。出力は `toris_app/assets/sprites/chibi/{id}.png`。

CEO 2026-11-29「全部オーケー」「全部いいよ進めて」— ドット絵の戦略 C
(`toris_collection/docs/team/proposals/2026-11-29_ドット絵の戦略.md`)。
**庭ではかわいく(ちびドット)、図鑑では本物に(大きい絵+写真)。**

## 由来
手続きは PJ管理部長が試作で描いたもの(一時フォルダの `chibi2.py`、2026-11-29)を
**そのまま**移した。描き方(配色・見分けどころ・枠の大きさ)は1つも変えていない。
変えたのは、書き出し先と、下の `--check` / `--sheet` だけ。

## 決まりごと(戦略 §3・仕様 §1-2 / §10)
- 共通の体の作り(小さい鳥 18×16 ドット・2頭身・右向き)。大きい鳥は同じ作りを
  k 倍した一回り大きい枠(中くらい k=1.2 → 22×19、大きい k=1.4 → 25×22。
  アオサギは縦長 25×28)。**大きさの順番は本物に合わせる**。
- 色は1羽4〜6色+ふち。ふちは黒にせず、**隣の色を暗くした色**。
- **見分けどころは大げさに。無い模様は足さない**(原則4)。
- 足元の影は描き込まない(コードで描く。時刻で向きと濃さが変わるため)。
  **いちばん下の行が足(指)**。庭はこの行を枝にそろえる(`tree_scene.dart`)。
- アルファは 0 か 255 だけ(半透明の画素は無い)。

## 庭での大きさ(`toris_app/lib/garden/chibi.dart`)
1ドット = round(2 × 端末の倍率) **物理px**(Pixel 6a は5px)。拡大は整数倍・最近傍だけ。

## 使い方(同じ入力から、いつも同じ出力)
    py -3 tools/chibi_sprites.py                 # 全43種を書き出す
    py -3 tools/chibi_sprites.py mejiro enaga    # 指定した種だけ
    py -3 tools/chibi_sprites.py --check         # 今のファイルが道具の出力と一致するか(画素で比べる)
    py -3 tools/chibi_sprites.py --sheet out.png # 書かずに、全種の見本帳を作る(目で見る用)

**描き直したら**: `--sheet` で見る → 道具を回す → `py -3 tools/migration_audit.py`
(監査のテスト段が `--check` を回す。鳥を足したのに描き忘れる/描き直したのに
書き出し忘れる、を捕まえる)。
"""
import argparse
import json
import os
import sys

from PIL import Image, ImageDraw

def hx(c): return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) + (255,)
def in_c(X, Y, cx, cy, r): return (X + .5 - cx) ** 2 + (Y + .5 - cy) ** 2 <= r * r
def in_e(X, Y, cx, cy, rx, ry): return ((X + .5 - cx) / rx) ** 2 + ((Y + .5 - cy) / ry) ** 2 <= 1
def in_p(X, Y, pts):
    px, py, c = X + .5, Y + .5, False
    for i in range(len(pts)):
        x1, y1 = pts[i]; x2, y2 = pts[(i + 1) % len(pts)]
        if (y1 > py) != (y2 > py) and px < (x2 - x1) * (py - y1) / (y2 - y1) + x1: c = not c
    return c

# predicate helpers
def box(x0, x1, y0, y1, *regs): return lambda X, Y, r, x, y: (not regs or r in regs) and x0 <= X <= x1 and y0 <= Y <= y1
def circ(cx, cy, rad, *regs): return lambda X, Y, r, x, y: (not regs or r in regs) and (X - cx) ** 2 + (Y - cy) ** 2 <= rad * rad
def anyof(*fs): return lambda *a: any(f(*a) for f in fs)
def andf(f, g): return lambda *a: f(*a) and g(*a)
def notf(f): return lambda *a: not f(*a)
def check(f, par=0): return lambda X, Y, r, x, y: f(X, Y, r, x, y) and (x + y) % 2 == par
def rowsel(f, mod, rem): return lambda X, Y, r, x, y: f(X, Y, r, x, y) and y % mod == rem
def colsel(f, mod, rem): return lambda X, Y, r, x, y: f(X, Y, r, x, y) and x % mod == rem
def reg(*regs): return lambda X, Y, r, x, y: r in regs
def at(*pts): return lambda X, Y, r, x, y: (round(X), round(Y)) in pts

BASE = dict(head=(10.9, 6.2, 4.7), body=(8.9, 10.8, 5.1, 3.5),
            tail=[(4.8, 9.8), (2.0, 12.2), (2.8, 13.2), (5.6, 12.0)],
            bill=[(15.2, 6.0), (17.0, 6.7), (15.2, 7.4)], wing=(8.4, 10.4, 3.6, 2.4),
            eye=[(13, 5), (13, 6)], legs=(8, 11), belly=(9.1, 8.5))
LONG_TAIL = [(4.8, 9.6), (0.2, 11.0), (0.2, 12.4), (5.4, 12.0)]
FORK_TAIL = [(4.8, 9.8), (0.0, 13.6), (1.6, 13.0), (2.0, 12.0), (0.2, 11.6), (5.6, 11.4)]
COCKED = [(5.2, 9.6), (2.2, 4.6), (3.8, 4.0), (6.4, 9.0)]
CREST = [(9.2, 2.6), (7.2, -0.2), (9.6, 0.4), (12.0, 2.2)]
SMALL_CREST = [(9.6, 2.2), (8.4, 0.6), (10.2, 1.0), (11.6, 1.8)]
THICK_BILL = [(14.8, 5.4), (17.2, 6.6), (14.8, 7.9)]
LONG_BILL = [(14.8, 5.6), (18.0, 6.5), (14.8, 7.3)]
NEEDLE = [(14.6, 6.2), (17.9, 6.6), (14.6, 7.0)]

def make(sp):
    k = sp.get("k", 1.0)
    W0, H0 = sp.get("grid", (18, 16))
    W, H = round(W0 * k), round(H0 * k)
    g = {**BASE, **{key: sp[key] for key in BASE if key in sp}}
    head, body, tail, bill, wing = g["head"], g["body"], g["tail"], g["bill"], g["wing"]
    crest, extra = sp.get("crest"), sp.get("extra", [])
    regions = {}
    for y in range(H):
        for x in range(W):
            X, Y = (x + .5) / k - .5, (y + .5) / k - .5
            r = None
            if in_p(X, Y, tail): r = "tail"
            if in_e(X, Y, *body): r = "body"
            for pts, name in extra:
                if in_p(X, Y, pts): r = name
            if crest and in_p(X, Y, crest): r = "crest"
            if in_c(X, Y, *head): r = "head"
            if in_p(X, Y, bill) and r is None: r = "bill"
            if r: regions[(x, y)] = (r, X, Y)
    c = sp["c"]
    col = {}
    for (x, y), (r, X, Y) in regions.items():
        cc = c.get(r, c["body"])
        if r == "body":
            if in_e(X, Y, *wing): cc = c.get("wing", cc)
            elif X >= g["belly"][0] and Y >= g["belly"][1]: cc = c.get("belly", cc)
        col[(x, y)] = cc
    for pred, cc in sp.get("marks", []):
        for (x, y), (r, X, Y) in regions.items():
            if pred(X, Y, r, x, y): col[(x, y)] = cc
    to_px = lambda X, Y: (round((X + .5) * k - .5), round((Y + .5) * k - .5))
    for e in sp.get("eye", g["eye"]): col[to_px(*e)] = c.get("eye", "#221F1C")
    for e in sp.get("iris", []): col[to_px(*e)] = c["iris"]
    for e in sp.get("hilite", []): col[to_px(*e)] = "#FFFFFF"
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0)); px = im.load()
    for (x, y), cc in col.items():
        if 0 <= x < W and 0 <= y < H: px[x, y] = hx(cc)
    solid = set(col)
    for y in range(H):
        for x in range(W):
            if (x, y) in solid: continue
            nb = [hx(col[(x + dx, y + dy)]) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if (x + dx, y + dy) in solid]
            if nb:
                rr = sum(q[0] for q in nb) / len(nb); gg = sum(q[1] for q in nb) / len(nb); bb = sum(q[2] for q in nb) / len(nb)
                f = 0.42 if (rr + gg + bb) / 3 > 70 else 0.75
                px[x, y] = (int(rr * f + 22 * (1 - f)), int(gg * f + 18 * (1 - f)), int(bb * f + 16 * (1 - f)), 255)
    leg = hx(c.get("legs", "#5A5650"))
    top = sp.get("leg_top", int((body[1] + body[3]) * k) - 1)
    for lx in sp.get("legs", g["legs"]):
        x = round((lx + .5) * k - .5)
        for y in range(top, H): px[x, y] = leg
        px[min(x + 1, W - 1), H - 1] = leg
    return im

K = 1.2   # medium: thrushes, doves, jays, bulbul
L = 1.4   # large: crow, Pileated
SPECIES = {
 # ---------------- Kyoto ----------------
 "mejiro": {"c": {"body": "#8EA93A", "head": "#97B53E", "wing": "#6D8A2C", "tail": "#5E7A27", "belly": "#ECEADA", "bill": "#3E3A34", "legs": "#57534C"},
            "marks": [(box(10, 99, 8, 99, "head"), "#E8D44A"), (box(11, 99, 0, 9, "body"), "#E8D44A"),
                      (andf(box(12, 14, 4, 7, "head"), notf(at((13, 5), (13, 6)))), "#FFFFFF")]},
 "suzume": {"c": {"body": "#9C7650", "head": "#F2EFE6", "wing": "#6E4F33", "tail": "#6E4F33", "belly": "#DCD7CC", "bill": "#3A3632", "legs": "#B48A72"},
            "marks": [(anyof(box(0, 99, 0, 4, "head"), box(0, 9, 0, 7, "head")), "#9A5530"), (at((11, 7), (12, 7), (11, 8)), "#2A2522"),
                      (box(13, 99, 8, 10, "head", "body"), "#2A2522"), (box(6, 10, 9, 9, "body"), "#F2EFE6")]},
 "enaga": {"c": {"body": "#F4EEEE", "head": "#F7F5F3", "wing": "#2A2628", "tail": "#2A2628", "belly": "#EFDDE1", "bill": "#2A2628", "legs": "#3A3537"},
           "head": (11.0, 6.6, 4.7), "body": (9.2, 10.7, 5.2, 3.7), "bill": [(15.4, 6.4), (16.6, 6.9), (15.4, 7.4)],
           "tail": [(5.4, 9.6), (0.0, 10.7), (0.0, 11.9), (5.6, 11.7)], "wing": (8.8, 9.8, 3.4, 2.1),
           "marks": [(box(7, 12, 4, 5, "head"), "#2A2628"), (box(7, 10, 8, 8, "body"), "#CF93A6"), (box(0, 3, 11, 11, "tail"), "#F4EEEE")],
           "eye": [(14, 6), (14, 7)]},
 "shijukara": {"c": {"body": "#7C8A97", "head": "#27272A", "wing": "#6F7C88", "tail": "#5F6B77", "belly": "#E7E6E0", "bill": "#1E1E20", "legs": "#6B6B70"},
               "marks": [(circ(11.0, 8.3, 2.1, "head"), "#F6F6F2"), (box(0, 10, 0, 8, "body"), "#A7B246"),
                         (box(6, 10, 10, 10, "body"), "#F2F2EE"), (box(12, 13, 9, 99, "body", "head"), "#27272A")], "hilite": [(13, 5)]},
 "yamagara": {"c": {"body": "#C8622F", "head": "#F1E2C0", "wing": "#6E7B88", "tail": "#5E6B78", "belly": "#C8622F", "bill": "#2A2624", "legs": "#5A5652"},
              "marks": [(box(0, 99, 0, 3, "head"), "#26242A"), (box(8, 11, 0, 5, "head"), "#26242A"),
                        (box(11, 99, 8.5, 99, "head"), "#26242A"), (box(6, 8, 4, 6, "head"), "#F1E2C0")], "hilite": [(13, 5)]},
 "kogera": {"c": {"body": "#7A6652", "head": "#8A7A68", "wing": "#6A5442", "tail": "#5A4636", "belly": "#E6DFD0", "bill": "#4A4440", "legs": "#6A6460"},
            "marks": [(box(9, 99, 4, 4, "head"), "#F2EEE6"), (box(10, 99, 7, 8, "head"), "#F2EEE6"),
                      (rowsel(reg("body") if False else (lambda X, Y, r, x, y: r == "body" and X < 9.1), 2, 0), "#F2EEE6"),
                      (check(box(9, 99, 9, 99, "body"), 0), "#C9BFAE")]},
 "uguisu": {"c": {"body": "#8C9350", "head": "#8F9654", "wing": "#7A8146", "tail": "#737A42", "belly": "#D8D7BE", "bill": "#5A5040", "legs": "#B09A80"},
            "tail": [(4.8, 9.6), (0.6, 12.0), (1.4, 13.0), (5.6, 12.0)],
            "marks": [(box(10, 99, 4, 4, "head"), "#E3E2C8"), (box(10, 12, 6, 6, "head"), "#5E6236"), (box(10, 99, 8, 99, "head"), "#D8D7BE")]},
 "kibitaki": {"c": {"body": "#1F1E22", "head": "#1F1E22", "wing": "#1F1E22", "tail": "#1F1E22", "belly": "#F5D84A", "bill": "#1A1A1C", "legs": "#3A3A3E"},
              "marks": [(box(9, 99, 4, 4, "head"), "#F2D23C"), (box(11, 99, 8, 99, "head"), "#F0A021"), (box(9.5, 99, 8, 10, "body"), "#F0A021"),
                        (box(7, 9, 10, 10, "body"), "#F5F5F0"), (box(3, 5, 9, 10, "tail", "body"), "#F5D84A")], "hilite": [(13, 5)]},
 "jou_bitaki": {"c": {"body": "#3A3433", "head": "#252224", "wing": "#2A2626", "tail": "#D9692C", "belly": "#E07A35", "bill": "#1A1818", "legs": "#2A2626"},
                "marks": [(box(0, 99, 0, 4, "head"), "#B7B7B4"), (box(0, 8, 0, 6, "head"), "#B7B7B4"),
                          (box(8, 9, 10, 11, "body"), "#F5F5F2"), (box(1, 3, 12, 13, "tail"), "#5A3020")], "hilite": [(13, 5)]},
 "aoji": {"c": {"body": "#8A6A42", "head": "#7D8A5C", "wing": "#6E5434", "tail": "#5A4228", "belly": "#E6CF4C", "bill": "#C8A890", "legs": "#C0A080"},
          "marks": [(box(12, 99, 5, 7, "head"), "#2C2C26"), (box(11, 99, 8, 99, "head"), "#E6CF4C"),
                    (check(box(0, 9, 0, 99, "body"), 1), "#5A4228"), (box(0, 2, 12, 13, "tail"), "#F0EEE6")]},
 "kawarahiwa": {"c": {"body": "#8C7445", "head": "#8E8A55", "wing": "#2A2622", "tail": "#2A2622", "belly": "#B5A55A", "bill": "#E3C9A8", "legs": "#C8A890"},
                "bill": THICK_BILL, "marks": [(box(7, 10, 10, 11, "body"), "#F0D040"), (box(3, 5, 10, 11, "tail"), "#F0D040"), (box(10, 99, 8, 99, "head"), "#B5A55A")]},
 "uso": {"c": {"body": "#9EA2A8", "head": "#9EA2A8", "wing": "#252428", "tail": "#252428", "belly": "#B9BCC1", "bill": "#1E1E20", "legs": "#4A4448"},
         "bill": [(15.0, 5.6), (16.6, 6.6), (15.0, 7.6)],
         "marks": [(box(0, 99, 0, 4.5, "head"), "#1E1E22"), (box(13, 99, 5, 7, "head"), "#1E1E22"),
                   (box(11, 99, 7, 99, "head"), "#E58A8F"), (box(7, 9, 9, 9, "body"), "#C9CCD0"), (box(4, 5, 10, 11, "body", "tail"), "#F4F4F4")], "hilite": [(13, 5)]},
 "hibari": {"c": {"body": "#B39A6A", "head": "#B9A070", "wing": "#9A8058", "tail": "#7A6444", "belly": "#EEE6D4", "bill": "#9A8A70", "legs": "#C8A88A", "crest": "#B9A070"},
            "crest": SMALL_CREST,
            "marks": [(check(box(0, 99, 0, 5, "head", "crest"), 1), "#6E5A3A"), (check(reg("body", "tail"), 0), "#6E5A3A"),
                      (check(box(10, 99, 9, 10, "body"), 1), "#8A7454"), (box(0, 2, 12, 13, "tail"), "#F2EEE4"), (box(10, 99, 4, 4, "head"), "#EDE3CC")]},
 "hakusekirei": {"c": {"body": "#7A7D82", "head": "#F5F5F5", "wing": "#232326", "tail": "#232326", "belly": "#F5F5F5", "bill": "#1E1E20", "legs": "#2A2A2C"},
                 "tail": LONG_TAIL,
                 "marks": [(box(0, 99, 0, 3.5, "head"), "#232326"), (box(0, 8.5, 0, 9, "head"), "#232326"), (box(10, 99, 5.5, 6, "head"), "#232326"),
                           (box(9.5, 99, 9, 10, "body", "head"), "#232326"), (box(6, 9, 10, 11, "body"), "#F5F5F5"), (box(0, 4, 12, 12, "tail"), "#F5F5F5")]},
 "isohiyodori": {"k": K, "c": {"body": "#3E5FA2", "head": "#4466AA", "wing": "#2A3558", "tail": "#2A3558", "belly": "#A8502E", "bill": "#1E1E22", "legs": "#2A2A2E"},
                 "marks": [(box(9.5, 99, 10.5, 99, "body"), "#A8502E")]},
 "shime": {"c": {"body": "#8C5E3A", "head": "#C08050", "wing": "#2A2A3A", "tail": "#4A3A30", "belly": "#D8B49A", "bill": "#B8BCC4", "legs": "#C8A08A"},
           "bill": [(14.4, 4.8), (17.4, 6.6), (14.4, 8.4)],
           "marks": [(box(13, 99, 5, 6, "head"), "#23201E"), (box(12, 99, 8, 99, "head"), "#23201E"), (box(6, 8.5, 5, 9, "head"), "#9A9DA4"),
                     (box(7, 9, 9, 9, "body"), "#F2F2EE"), (box(1, 3, 12, 12, "tail"), "#F2F2EE")], "hilite": [(13, 5)]},
 "shirohara": {"k": K, "c": {"body": "#7A6450", "head": "#6E6A66", "wing": "#6A5442", "tail": "#5A4636", "belly": "#EDE9E2", "bill": "#C9A84A", "legs": "#C8A890"},
               "marks": [(box(10, 99, 8.5, 99, "head"), "#A89580"), (box(9, 10.5, 9, 11.5, "body"), "#A89580"), (box(0, 2.5, 12, 13, "tail"), "#F2EEE6")]},
 "hiyodori": {"k": K, "c": {"body": "#7E8288", "head": "#6A6E74", "wing": "#62666C", "tail": "#55595F", "belly": "#9A9EA4", "bill": "#1E1E22", "legs": "#3A3A3E"},
              "tail": [(4.8, 9.4), (0.2, 12.0), (1.0, 13.2), (5.6, 12.0)], "bill": LONG_BILL,
              "marks": [(circ(11.0, 7.6, 1.6, "head"), "#8A5A3A"), (check(box(9.5, 99, 9.5, 99, "body"), 0), "#C8CCD0"), (box(0, 99, 0, 3, "head"), "#55595F")]},
 "kijibato": {"k": K, "head": (11.2, 6.6, 4.2), "body": (8.6, 10.6, 5.6, 3.7),
              "c": {"body": "#A98270", "head": "#A89A94", "wing": "#6A4A3A", "tail": "#5A5A60", "belly": "#B89A88", "bill": "#4A4040", "legs": "#C86A6A", "iris": "#E07A30"},
              "tail": [(4.4, 9.6), (0.2, 11.8), (0.8, 12.8), (5.0, 12.0)], "bill": [(15.0, 6.6), (16.6, 7.1), (15.0, 7.6)],
              "marks": [(check(reg("body") if False else (lambda X, Y, r, x, y: r == "body" and in_e(X, Y, 8.4, 10.4, 3.6, 2.4)), 0), "#C08A60"),
                        (box(7, 9, 7.5, 9.5, "head"), "#3A3A44"), (rowsel(box(7, 9, 7.5, 9.5, "head"), 2, 0), "#8A9AB0"), (box(0, 1.5, 12, 13, "tail"), "#C8C8CC")],
              "eye": [(13, 6)], "iris": [(13, 5)]},
 "mozu": {"c": {"body": "#8E8E8C", "head": "#B0652F", "wing": "#2A2624", "tail": "#3A3230", "belly": "#E2B07E", "bill": "#1E1C1C", "legs": "#3A3636"},
          "tail": [(4.8, 9.6), (0.4, 12.2), (1.2, 13.2), (5.6, 12.0)], "bill": [(15.0, 6.0), (17.0, 6.6), (16.4, 7.4), (15.0, 7.4)],
          "marks": [(box(10, 99, 5, 6.5, "head"), "#1F1C1C"), (box(10, 99, 4, 4, "head"), "#F3EEE4"), (box(10, 99, 8, 99, "head"), "#F3EEE4"),
                    (box(7, 8, 10, 10, "body"), "#F5F5F2")], "hilite": [(13, 5)]},
 "aosagi": {"k": L, "grid": (18, 20), "head": (12.6, 4.6, 2.6), "body": (8.6, 11.2, 5.0, 3.4),
            "extra": [([(10.6, 5.0), (13.4, 5.6), (11.4, 11.0), (8.6, 10.0)], "neck")],
            "c": {"body": "#8E9AA6", "head": "#E8ECEE", "neck": "#DDE2E6", "wing": "#7A8794", "tail": "#7A8794", "belly": "#C8D0D6", "bill": "#E0B84A", "legs": "#B09A5A"},
            "bill": [(14.8, 4.0), (18.0, 4.8), (14.8, 5.4)], "tail": [(4.0, 10.6), (2.0, 12.6), (4.4, 12.6)],
            "marks": [(box(10, 13.5, 3.2, 4.0, "head"), "#26282C"), (check(box(11, 13, 6, 10, "neck"), 0), "#4A4E56"), (box(4, 8, 12, 13.5, "body"), "#4A505A")],
            "crest": [(10.4, 3.6), (7.4, 4.6), (10.4, 4.4)], "eye": [(13, 4)], "legs": (8, 10), "leg_top": 20},
 "hashibuto": {"k": L, "head": (11.0, 6.0, 4.9), "c": {"body": "#22232A", "head": "#24252C", "wing": "#2E3550", "tail": "#22232A", "belly": "#22232A", "bill": "#18181C", "legs": "#18181C"},
               "bill": [(14.6, 4.6), (17.6, 6.2), (14.6, 7.8)], "marks": [(rowsel(box(5, 10, 8, 11, "body"), 2, 1), "#3A4A6A")], "hilite": [(13, 5)]},
 "tsubame": {"c": {"body": "#1F2B4E", "head": "#1F2B4E", "wing": "#1A2340", "tail": "#1A2340", "belly": "#F3F1EC", "bill": "#18181C", "legs": "#2A2A2E"},
             "tail": FORK_TAIL, "wing": (7.8, 10.2, 4.4, 2.0),
             "marks": [(box(12.5, 99, 5.5, 9, "head"), "#C0392B"), (box(9.5, 99, 9.5, 99, "body"), "#F3F1EC")], "hilite": [(13, 5)]},
 "kawasemi": {"head": (10.8, 6.4, 5.0), "c": {"body": "#1E86B8", "head": "#1E86B8", "wing": "#1B6E98", "tail": "#1B6E98", "belly": "#E07B39", "bill": "#1E1E22", "legs": "#E04A2A"},
              "bill": [(14.4, 5.4), (18.0, 6.4), (14.4, 7.4)],
              "marks": [(box(11, 13.5, 7, 8.5, "head"), "#E07B39"), (box(8.5, 10.5, 7.5, 9, "head"), "#F5F5F0"), (box(12, 99, 9, 99, "head"), "#F5F5F0"),
                        (box(9.5, 99, 9.5, 99, "body"), "#E07B39"), (rowsel(box(0, 99, 0, 3, "head"), 2, 0), "#4FB8D8"), (box(4, 7, 9, 9, "body"), "#4FD2E8")],
              "hilite": [(13, 5)]},
 "ikaru": {"c": {"body": "#9DA0A8", "head": "#9DA0A8", "wing": "#22222A", "tail": "#22222A", "belly": "#B7B9BE", "bill": "#F1C431", "legs": "#B8A090"},
           "bill": [(14.2, 4.6), (17.6, 6.6), (14.2, 8.6)],
           "marks": [(box(9, 99, 0, 99, "head"), "#1E1E24"), (box(9, 10.5, 6, 99, "head"), "#9DA0A8"), (box(7, 8, 10, 10, "body"), "#F2F2F0")], "hilite": [(13, 5)]},
 "kakesu": {"k": K, "c": {"body": "#A87C70", "head": "#B8908A", "wing": "#2A2628", "tail": "#1E1C1E", "belly": "#C8A49A", "bill": "#2A2628", "legs": "#9A8A80", "eye": "#F0F0F0", "iris": "#2A2628"},
            "marks": [(check(box(0, 99, 0, 4, "head"), 0), "#F2F2F2"), (check(box(0, 99, 0, 4, "head"), 1), "#2A2628"),
                      (box(12.5, 13.5, 7, 9, "head"), "#1E1C1E"), (box(13.5, 99, 7.5, 99, "head"), "#F2F2F2"),
                      (colsel(box(7, 10, 9, 10, "body"), 2, 0), "#3A6FD0"), (colsel(box(7, 10, 9, 10, "body"), 2, 1), "#F2F2F2")],
            "eye": [(13, 5)], "iris": [(13, 6)]},
 # ---------------- Charlotte ----------------
 "northern_cardinal": {"c": {"body": "#D3312B", "head": "#DA3A31", "crest": "#DA3A31", "wing": "#A82320", "tail": "#A82320", "belly": "#D3312B", "bill": "#F07B3E", "legs": "#8A5A50"},
                       "crest": [(9.2, 2.6), (7.4, -0.2), (9.8, 0.4), (12.0, 2.2)], "bill": [(14.8, 5.4), (17.2, 6.6), (14.8, 7.9)],
                       "marks": [(box(13, 99, 5, 9, "head"), "#1F1A1A")], "hilite": [(13, 5)]},
 "carolina_wren": {"c": {"body": "#A9632F", "head": "#A9632F", "wing": "#7E4823", "tail": "#7E4823", "belly": "#E3B27B", "bill": "#4A3A30", "legs": "#B08A70"},
                   "tail": COCKED, "bill": [(14.6, 5.9), (17.2, 7.0), (14.6, 7.4)],
                   "marks": [(box(8, 14, 4, 4, "head"), "#F5EEE2"), (box(11, 99, 8, 99, "head"), "#F0D2A8"),
                             (colsel(box(6, 10, 9, 9, "body"), 2, 0), "#5A3218"), (colsel(box(6, 10, 11, 11, "body"), 2, 0), "#5A3218"), (check(reg("tail"), 0), "#5A3218")]},
 "blue_jay": {"k": K, "c": {"body": "#4A84D4", "head": "#4A84D4", "crest": "#4A84D4", "wing": "#3D74C2", "tail": "#3D74C2", "belly": "#F0F1F3", "bill": "#1E1E24", "legs": "#3A3A40"},
              "crest": [(9.2, 2.6), (7.2, -0.2), (9.6, 0.4), (12.0, 2.2)],
              "marks": [(box(11, 99, 6, 99, "head"), "#F3F4F6"), (anyof(box(10, 14.5, 8.6, 9.4, "head", "body"), box(9.6, 10.4, 6.6, 9.4, "head")), "#1E1E24"),
                        (colsel(box(5, 10, 11, 11.4, "body"), 2, 1), "#1E1E24"), (colsel(box(5, 10, 12, 12.4, "body"), 2, 0), "#F3F4F6"), (box(0, 99, 12, 12.6, "tail"), "#1E1E24")]},
 "tufted_titmouse": {"c": {"body": "#8E97A3", "head": "#9099A6", "crest": "#9099A6", "wing": "#7D8693", "tail": "#7D8693", "belly": "#EDEDED", "bill": "#2C2C30", "legs": "#5A5A60"},
                     "crest": [(9.4, 2.6), (7.8, 0.0), (10.0, 0.4), (12.0, 2.2)],
                     "marks": [(box(10, 99, 7, 99, "head"), "#F1F1F1"), (at((14, 4), (15, 4), (14, 5)), "#26262A"), (box(0, 9, 11, 99, "body"), "#D8915A")],
                     "eye": [(12, 5), (13, 5), (12, 6), (13, 6)], "hilite": [(13, 5)]},
 "american_goldfinch": {"c": {"body": "#F2D33A", "head": "#F4D840", "wing": "#1E1E1E", "tail": "#1E1E1E", "belly": "#F2D33A", "bill": "#F0A070", "legs": "#C8A890"},
                        "bill": [(15.0, 5.8), (16.8, 6.7), (15.0, 7.6)],
                        "marks": [(box(10.5, 99, 0, 4.5, "head"), "#1E1E1E"), (box(7, 9, 9, 9, "body"), "#F4F4F0"), (box(7, 9, 11, 11, "body"), "#F4F4F0")]},
 "american_robin": {"k": K, "c": {"body": "#6E6258", "head": "#3A3634", "wing": "#5E544C", "tail": "#2E2A28", "belly": "#D2642A", "bill": "#E8B830", "legs": "#8A7A6A"},
                    "marks": [(box(10, 99, 8.5, 99, "head"), "#D2642A"), (box(9.5, 99, 9, 99, "body"), "#D2642A"),
                              (at((13, 4), (13, 7)), "#F4F0E8"), (box(13, 14, 8.5, 9, "head"), "#F4F0E8")]},
 "brown_thrasher": {"k": K, "c": {"body": "#A45A2A", "head": "#A45A2A", "wing": "#8A4A22", "tail": "#A45A2A", "belly": "#EADBC0", "bill": "#3A3030", "legs": "#9A8070", "iris": "#E8C040"},
                    "tail": [(4.8, 9.4), (0.0, 11.0), (0.4, 12.4), (5.4, 12.2)], "bill": [(14.8, 6.0), (17.8, 7.2), (14.8, 7.4)],
                    "marks": [(box(7, 10, 9, 9, "body"), "#F2EEE4"), (box(7, 10, 11, 11, "body"), "#F2EEE4"),
                              (check(box(9.5, 99, 9.5, 99, "body"), 1), "#6A3A1C"), (check(box(11, 99, 8.5, 99, "head"), 1), "#6A3A1C")],
                    "eye": [(13, 6)], "iris": [(13, 5)]},
 "carolina_chickadee": {"c": {"body": "#8E9297", "head": "#232326", "wing": "#7A7E84", "tail": "#6E7278", "belly": "#F0EEEA", "bill": "#1E1E20", "legs": "#4A4A50"},
                        "marks": [(circ(11.0, 8.0, 2.3, "head"), "#F6F6F4"), (box(12, 99, 8.6, 99, "head"), "#232326"),
                                  (box(9.5, 11, 10.5, 99, "body"), "#E3CBA8"), (box(6, 10, 9, 9, "body"), "#C8CCD0")], "hilite": [(13, 5)]},
 "cedar_waxwing": {"c": {"body": "#B79A70", "head": "#BFA276", "crest": "#BFA276", "wing": "#8C8C8E", "tail": "#7A7A7C", "belly": "#E8D46A", "bill": "#1E1E20", "legs": "#3A3A3E"},
                   "crest": [(9.0, 3.0), (5.4, 1.4), (6.4, 1.0), (11.6, 2.0)],
                   "marks": [(box(10, 99, 5, 6.4, "head"), "#1E1E20"), (box(10, 99, 4.4, 4.6, "head"), "#F4F0E6"), (box(12, 99, 8.5, 99, "head"), "#1E1E20"),
                             (at((7, 10), (8, 10)), "#D23A2A"), (box(0, 2, 12, 13, "tail"), "#F2D33A")], "hilite": [(13, 5)]},
 "downy_woodpecker": {"c": {"body": "#F6F6F4", "head": "#F6F6F4", "wing": "#1E1E20", "tail": "#1E1E20", "belly": "#F6F6F4", "bill": "#2A2A2C", "legs": "#3A3A3E"},
                      "marks": [(box(0, 99, 0, 3.5, "head"), "#1E1E20"), (box(9, 99, 5, 6, "head"), "#1E1E20"), (box(11, 99, 8, 8.4, "head"), "#1E1E20"),
                                (box(6.5, 8.2, 4, 5.5, "head"), "#D23A2A"), (check(reg("wing") if False else (lambda X, Y, r, x, y: r == "body" and in_e(X, Y, 8.4, 10.4, 3.6, 2.4)), 0), "#F6F6F4")],
                      "hilite": [(13, 5)]},
 "eastern_bluebird": {"c": {"body": "#3E6CC8", "head": "#4472CE", "wing": "#3460B8", "tail": "#2E56A8", "belly": "#F2F0EC", "bill": "#1E1E22", "legs": "#3A3A3E"},
                      "marks": [(box(11, 99, 8.5, 99, "head"), "#D27A3E"), (box(9.5, 99, 9, 11, "body"), "#D27A3E")]},
 "house_finch": {"c": {"body": "#8A6A50", "head": "#9A7458", "wing": "#6E523C", "tail": "#5E4634", "belly": "#E8E0D6", "bill": "#B8A898", "legs": "#B09080"},
                 "bill": THICK_BILL,
                 "marks": [(box(11, 99, 2.5, 4.5, "head"), "#D24A42"), (box(11, 99, 8, 99, "head"), "#D24A42"), (box(9.5, 99, 9, 10.5, "body"), "#D24A42"),
                           (check(box(9.5, 99, 11, 99, "body"), 0), "#8A6A50"), (check(box(0, 9, 0, 99, "body"), 1), "#5E4634"), (box(4, 5, 10, 11, "body", "tail"), "#D24A42")]},
 "mourning_dove": {"k": K, "head": (11.4, 6.8, 4.0), "body": (8.6, 10.6, 5.6, 3.6),
                   "c": {"body": "#B5A285", "head": "#B8A88E", "wing": "#A8967A", "tail": "#9A8A70", "belly": "#D8C6A8", "bill": "#2A2624", "legs": "#C86A6A"},
                   "tail": [(4.4, 9.8), (0.0, 12.2), (0.4, 12.8), (5.0, 11.8)], "bill": [(15.2, 6.8), (16.6, 7.2), (15.2, 7.6)],
                   "marks": [(at((12, 8)), "#2A2420"), (at((7, 9), (9, 10), (6, 11)), "#2A2420"), (box(0, 1.5, 12, 13, "tail"), "#F2EEE6"), (box(12, 14, 5, 5, "head"), "#7AA6D8")],
                   "eye": [(13, 6)]},
 "pileated_woodpecker": {"k": L, "c": {"body": "#1E1E20", "head": "#1E1E20", "crest": "#D42A24", "wing": "#1E1E20", "tail": "#1E1E20", "belly": "#2A2A2C", "bill": "#4A4848", "legs": "#4A4A4E"},
                         "crest": [(8.4, 3.6), (5.0, 1.2), (8.6, 0.2), (12.4, 1.8)], "bill": [(14.8, 5.6), (17.6, 6.6), (14.8, 7.4)],
                         "marks": [(box(0, 99, 0, 3.4, "head"), "#D42A24"), (box(9, 99, 4.2, 4.8, "head"), "#F4F4F0"), (box(8, 13.5, 7, 7.8, "head"), "#F4F4F0"),
                                   (box(13.5, 99, 7, 8, "head"), "#D42A24"), (box(8, 9.4, 7.6, 10.4, "head", "body"), "#F4F4F0")], "hilite": [(13, 5)]},
 "red_bellied_woodpecker": {"k": K, "c": {"body": "#E3DCCB", "head": "#E3DCCB", "wing": "#1E1E20", "tail": "#1E1E20", "belly": "#E3DCCB", "bill": "#2A2A2C", "legs": "#4A4A4E"},
                            "marks": [(box(0, 99, 0, 4, "head"), "#D2402E"), (box(0, 8.5, 0, 7, "head"), "#D2402E"),
                                      (rowsel(lambda X, Y, r, x, y: r == "body" and X < 9.1, 2, 0), "#1E1E20"), (rowsel(lambda X, Y, r, x, y: r == "body" and in_e(X, Y, 8.4, 10.4, 3.6, 2.4), 2, 1), "#F4F4F0"),
                                      (box(10.5, 12, 12, 13, "body"), "#E59A8A")]},
 "ruby_throated_hummingbird": {"head": (11.2, 6.6, 4.2), "body": (9.2, 10.6, 4.2, 3.0),
                               "c": {"body": "#3E8A4A", "head": "#3E8A4A", "wing": "#5A5450", "tail": "#2E3A2E", "belly": "#E8E8E4", "bill": "#1E1E20", "legs": "#2A2A2C"},
                               "bill": NEEDLE, "wing": (7.4, 9.6, 4.0, 1.6), "tail": [(5.6, 10.6), (3.0, 12.4), (4.4, 12.8), (6.4, 11.8)],
                               "marks": [(box(11, 99, 8, 99, "head"), "#C42838"), (box(9.5, 99, 10, 99, "body"), "#E8E8E4")], "hilite": [(13, 5)]},
 "song_sparrow": {"c": {"body": "#8A6A4A", "head": "#9A9286", "wing": "#7A5A3A", "tail": "#6A4E34", "belly": "#EEE8DE", "bill": "#6A5A50", "legs": "#C8A890"},
                  "tail": [(4.8, 9.6), (0.6, 12.0), (1.4, 13.0), (5.6, 12.0)],
                  "marks": [(box(9, 12, 0, 3.6, "head"), "#8A5A3A"), (box(11, 99, 6.6, 7.2, "head"), "#8A5A3A"), (box(12.5, 13.5, 8, 9, "head"), "#5A3A22"),
                            (check(box(9.5, 99, 9, 99, "body"), 0), "#7A4E30"), (at((12, 10), (12, 11), (13, 10)), "#5A3A22"), (check(box(0, 9, 0, 99, "body"), 1), "#5A3A22")]},
}
assert len(SPECIES) == 43, len(SPECIES)


ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT_DIR = os.path.join(ROOT, "toris_app", "assets", "sprites", "chibi")
BIRDS_JSON = os.path.join(ROOT, "toris_app", "assets", "data", "birds.json")


def _birds():
    with open(BIRDS_JSON, encoding="utf-8") as f:
        return json.load(f)


def _same(a, b):
    """画素で比べる(PNG のバイト列ではない)。"""
    return a.size == b.size and a.convert("RGBA").tobytes() == b.convert("RGBA").tobytes()


def _sheet(ids, out_path, birds):
    """全種の見本帳。土地ごと・ID 順に、5倍の最近傍で、庭の空の色の地に並べる。"""
    S, cols, cw, chh = 5, 9, 26 * 5 + 10, 28 * 5 + 22
    order = sorted(ids, key=lambda s: (birds[s]["biome_pref"][0], s))
    rows = (len(order) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cw, rows * chh), (226, 236, 214, 255))
    d = ImageDraw.Draw(sheet)
    for i, name in enumerate(order):
        im = make(SPECIES[name])
        cx, cy = (i % cols) * cw, (i // cols) * chh
        big = im.resize((im.width * S, im.height * S), Image.NEAREST)
        sheet.alpha_composite(big, (cx + (cw - big.width) // 2, cy + 4 + (28 * S - big.height)))
        d.text((cx + 4, cy + chh - 16), name[:22], fill=(40, 60, 40, 255))
    sheet.save(out_path)
    return sheet.size


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("ids", nargs="*", help="作る種(省略で全43種)")
    ap.add_argument("--check", action="store_true",
                    help="書かずに、今のファイルが道具の出力と一致するかだけ見る")
    ap.add_argument("--sheet", metavar="PNG", help="書かずに、全種の見本帳を作る")
    args = ap.parse_args(argv)

    birds = _birds()
    # 種データとちびドットの手続きが、1対1であること(鳥を足したら描く)。
    no_art = sorted(set(birds) - set(SPECIES))
    no_bird = sorted(set(SPECIES) - set(birds))
    if no_art or no_bird:
        if no_art:
            print(f"ちびドットの手続きが無い鳥: {', '.join(no_art)}")
        if no_bird:
            print(f"種データに無い鳥の手続き: {', '.join(no_bird)}")
        return 1
    ids = args.ids or sorted(SPECIES)
    unknown = [i for i in ids if i not in SPECIES]
    if unknown:
        print(f"手続きが無い: {', '.join(unknown)}")
        return 1

    if args.sheet:
        size = _sheet(ids, args.sheet, birds)
        print(f"見本帳: {args.sheet}  {size[0]}x{size[1]}  {len(ids)}種")
        return 0

    if args.check:
        bad = []
        for bid in ids:
            p = os.path.join(OUT_DIR, f"{bid}.png")
            if not os.path.exists(p):
                bad.append(f"{bid}(ファイルが無い)")
                continue
            with Image.open(p) as cur:
                if not _same(cur, make(SPECIES[bid])):
                    bad.append(bid)
        extra = []
        if not args.ids and os.path.isdir(OUT_DIR):
            extra = sorted(f for f in os.listdir(OUT_DIR)
                           if f.endswith(".png") and f[:-4] not in SPECIES)
        if bad or extra:
            if bad:
                print(f"道具の出力と違う: {len(bad)}/{len(ids)} 種 — {', '.join(bad)}")
            if extra:
                print(f"手続きの無いファイルがある: {', '.join(extra)}")
            print("  py -3 tools/chibi_sprites.py で作り直すこと")
            return 1
        print(f"一致: {len(ids)} 種(道具で作ったちびドットのまま)")
        return 0

    os.makedirs(OUT_DIR, exist_ok=True)
    for bid in ids:
        im = make(SPECIES[bid])
        im.save(os.path.join(OUT_DIR, f"{bid}.png"), "PNG", optimize=True)
        print(f"  {bid:28s} {im.width}x{im.height}")
    print(f"書き出し: {len(ids)} 種 → {os.path.relpath(OUT_DIR, ROOT)}")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    raise SystemExit(main())
