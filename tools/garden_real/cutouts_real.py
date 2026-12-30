"""本物寄りの植物(plants_real.js)を、京都の庭の4か所ぶん切り抜く。cutouts.py が目録に入れる。

usage: python tools/garden_real/cutouts_real.py <out_dir> <庭の距離の絵 satoyama_depth.png> [kind,kind@spot,...]
<out_dir> は cutouts.py と同じ所。先に cutouts.py が base.json を書いていること(鳥の場所が絵の中に収まるかの幅を使う)。
書くもの: <kind>_<spot>.webp(ふだんの姿)、<kind>_<spot>_<姿>.webp(季節の姿)、<kind>_<spot>_mask.png、<kind>_<spot>_real.json。
どの姿も同じ四角(x0,y0,w,h)で書くので、アプリは絵だけ替えればよい。影も絵に入っている(grounded)。
"""
import json, os, subprocess, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SPOTS = {1: (-1.9, -6.38), 2: (1.58, 1.35), 3: (0.39, -3.69), 4: (-1.3, 4.6)}   # satoyama.html の①〜④
# 場所ごとの大きさ(k)と向き。手前④は庭を隠さないよう小さく、奥の低い木は見えるよう大きく。
SIZE = {"kaki": (1.1, .84, 1.1, .6), "momiji": (1.12, .84, 1.12, .62), "pine": (1.15, .95, 1.12, .66), "nanten": (1.7, 1.15, 1.5, .92)}
ROT = {"kaki": (.3, .3, .3, .3), "momiji": (.6, .6, .6, .6), "pine": (1.05, 1.05, 1.05, 1.05), "nanten": (1.0, 1.0, 1.0, 1.0)}
LOW = {"nanten"}
# 最初がふだんの姿。あとは季節の姿(アプリの SeasonState の名前)
STATES = {"kaki": ["fruit", "green", "bud", "dormant", "fruitBare"], "momiji": ["green", "bud", "colour", "dormant"],
          "nanten": ["fruit", "green", "bloom"], "pine": ["green"]}
TIERS = (6.2, 11.5)


def small(p):
    """描いた大きさから 1080x1350 へ。透明な縁の色がにじまないよう、alpha を掛けてから縮める。"""
    a = np.asarray(Image.open(p).convert("RGBA")).astype("float32").copy(); al = a[..., 3:] / 255; a[..., :3] *= al
    o = np.stack([np.asarray(Image.fromarray(a[..., i]).resize((1080, 1350), Image.LANCZOS)) for i in range(4)], -1)
    A = np.clip(o[..., 3:], 0, 255); o[..., :3] = np.where(A > .5, o[..., :3] * 255 / np.maximum(A, .5), 0); o[..., 3:] = A
    return o.clip(0, 255).round().astype(np.uint8)


def main():
    out, depth = (os.path.abspath(p) for p in sys.argv[1:3])
    items = sys.argv[3].split(",") if len(sys.argv) > 3 else list(STATES)
    todo = [(k, int(s) if s else n) for k, _, s in (i.partition("@") for i in items) for n in ([int(s)] if s else SPOTS)]
    jobs = [{"name": f"{k}_{s}_{st}", "depth": depth, "plants": [{"kind": k, "form": "low" if k in LOW else "tree", "x": SPOTS[s][0], "z": SPOTS[s][1],
             "k": SIZE[k][s - 1], "rot": ROT[k][s - 1], "opt": {"state": st}}]} for k, s in todo for st in STATES[k]]
    raw = os.path.join(out, "real"); os.makedirs(raw, exist_ok=True)
    lst = os.path.join(raw, "jobs.json"); json.dump(jobs, open(lst, "w"))
    subprocess.run(["node", os.path.join(HERE, "shot.js"), lst, raw], check=True)
    for k, s in todo:
        im = {st: small(os.path.join(raw, f"{k}_{s}_{st}_all.png")) for st in STATES[k]}
        amax = np.max([a[..., 3] for a in im.values()], axis=0); ys, xs = np.nonzero(amax > 8)
        x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
        first, files = STATES[k][0], {}
        for st, a in im.items():
            fn = f"{k}_{s}.webp" if st == first else f"{k}_{s}_{st}.webp"; files[st] = fn
            Image.fromarray(a[y0:y1, x0:x1], "RGBA").save(os.path.join(out, fn), quality=88, method=6)
        Image.fromarray(small(os.path.join(raw, f"{k}_{s}_{first}_plant.png"))[..., 3]).save(os.path.join(out, f"{k}_{s}_mask.png"))
        ps = []
        for p in json.load(open(os.path.join(raw, f"{k}_{s}_{first}_real.json")))[0]["perches"]:
            t, dot = ("b1", 6) if p["d"] < TIERS[0] else ("b2", 5) if p["d"] < TIERS[1] else ("b3", 4)
            if p["x"] - 12.5 * dot < 0 or p["x"] + 12.5 * dot > 1080 or p["y"] - 28 * dot < 0: continue
            what = "shrub" if k in LOW else "branch"
            ps.append(dict(p, kind=what, surface=False, shadow=[0, 0], plant=k, spot=s, tier=t, dot=dot, what=what))
        json.dump({"image": f"{k}_{s}.webp", "x0": x0, "y0": y0, "w": x1 - x0, "h": y1 - y0, "d": min(p["d"] for p in ps), "perches": ps,
                   "states": files, "grounded": True}, open(os.path.join(out, f"{k}_{s}_real.json"), "w"), ensure_ascii=False)
        print(f"{k}_{s}: {x1 - x0}x{y1 - y0} at {x0},{y0}  places {len(ps)}  {sum(os.path.getsize(os.path.join(out, f)) for f in files.values()) // 1024} KB")


if __name__ == "__main__": main()
