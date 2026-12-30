"""
cutouts.py - the planted plants as cut-outs to lay over a garden picture in the app (trial, CEO 12/13「植える植物わどこだ」「続けて」).

For each kind of the land and each of its four planting spots, the garden is drawn twice by render.py, without and with that one
plant, and once more as a white-on-black mask of the plant (mask=1, plants.js plantMask: as much of it as the camera sees).
The cut-out is the plant's own pixels inside the mask, and outside it only the darkening of its shadow (black, as much alpha as
the ground went darker). So, laid far to near, a plant in front darkens a plant behind it where its shadow falls, but never paints
the garden over it (12/13: the old cut-outs, every pixel that changed, let the plum on ④ wipe out the maple on ①; a big plant also
changes the light around it a little, and those pixels are left out now). Laid alone on the garden picture, a cut-out gives the
drawing with the plant back to within the halo of the bloom.

The index json, for each kind and spot, gives:
  - the cut-out file, where it goes (x0, y0), and how far away the plant stands (the app lays far ones first);
  - the places on the plant where a bird can stand (as render.py writes them, with `plant` and `spot`);
  - `hides`: the garden's own places that the plant stands in front of (by the mask, not by the shadow). A bird there would be
    drawn over the plant, so the app does not use them while the plant is there.
It also gives each kind's form (`tree` or `low`) and, per form, the order in which a new plant takes the free spots (`spot_order`).
covers_<land>.json beside it: the places on a plant that a plant on another spot stands in front of (the same rule, by the masks).

usage: py -3 tools/garden_render/cutouts.py <land: kyoto|charlotte> <out_dir> [kind,kind@spot,...] [--spots=1,2,3,4] [--skip-render]
(kind@spot: only that spot for that kind; --resume: draw only what is not drawn yet, e.g. after a stop)
The garden is the one the CEO chose on 12/13 (案B: no big trees, the far woods twice as far; Kyoto with the feeder).
"""
import json, os, subprocess, sys
import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
CAM = "w=1080&h=1350&ss=2&fov=46&cam=[0.2,1.45,9.5]&look=[-0.4,1.6,0]&bokeh=0.001&style=paint&bigtrees=0&far=2"
LANDS = {
    "kyoto": dict(page="satoyama.html", tiers="6.2,11.5", q="mode=app&" + CAM + "&fog=0.0095&feeder=1&hdrmax=30000&feedtop=0.55&stump=0&pale=1",
                  kinds="kaki nanten momiji camellia egonoki enoki kobushi kunugi kuwa murasaki_shikibu noibara pine rice sakura sazanka susuki ume".split()),
    # Charlotte's far tier from 9.5 m (12/13; it was 12.5 with the shade tree): without the trees the far tier was only the strip
    # behind every planting spot, and four plants left no room there for the four largest birds in 80 % of plantings (0 % at 9.5)
    "charlotte": dict(page="backyard.html", tiers="6.2,9.5", q=CAM + "&fog=0.009&tint=7fa85a",
                      kinds="pokeweed dogwood beautyberry sunflower buttonbush loblolly magnolia red_cedar red_maple redbud service_berry sourwood sweetbay tulip_tree white_oak".split()),
}
# which spot a new plant takes (a suggestion for the app): trees from the back, low shrubs and grasses from the front, so a tree
# does not stand in front of the garden while a back spot is free. Spot numbers as on the pages (① to ④).
LOW = {"nanten", "camellia", "murasaki_shikibu", "noibara", "rice", "sazanka", "susuki", "pokeweed", "beautyberry", "sunflower", "buttonbush"}
SPOT_ORDER = {"kyoto": {"tree": [3, 1, 2, 4], "low": [4, 2, 3, 1]}, "charlotte": {"tree": [2, 1, 3, 4], "low": [4, 3, 1, 2]}}
# plants drawn more like real ones (CEO 2026-12-30): tools/garden_real/cutouts_real.py writes their cut-outs, masks and places
# (<kind>_<spot>_real.json) into the same folder before this runs; here they only get their `hides`, and `covers` below
REAL = {"kyoto": {"kaki", "momiji", "nanten", "pine"}, "charlotte": set()}
THRESH = 6      # a pixel belongs to the plant when any channel moved by more than this (out of 255)
GROW = 2        # then the mask grows this many pixels, and its edge is softened, so no fringe is left


def behind(p, d, body):
    """A bird at p (a place, with its tier's dot) would stand behind the plant: farther than it, and a window about the size of a
    bird's body (12 x 16 dots above its feet) more than a quarter inside the plant's mask."""
    if d is None or p["d"] <= d: return False
    bx0, bx1, by0, by1 = int(p["x"] - 6 * p["dot"]), int(p["x"] + 6 * p["dot"]), int(p["y"] - 16 * p["dot"]), int(p["y"])
    win = body[max(0, by0):max(0, by1), max(0, bx0):max(0, bx1)]
    return bool(win.size and (win > 0.5).mean() > 0.25)


def render(out, name, query, land):
    L = LANDS[land]
    cmd = [sys.executable, os.path.join(HERE, "render.py"), out, name, query, "--page=" + L["page"], "--tiers=" + L["tiers"]]
    if "--swiftshader" in sys.argv: cmd.append("--swiftshader")   # no GPU (Kyoto only: hdrmax)
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode != 0 or not os.path.exists(os.path.join(out, name + "_bg.png")):
        sys.exit(f"render failed: {name}\n{r.stdout[-2000:]}\n{r.stderr[-2000:]}")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    land, out = args[0], os.path.abspath(args[1]); os.makedirs(out, exist_ok=True)
    L = LANDS[land]
    kinds = args[2].split(",") if len(args) > 2 else L["kinds"]
    spots = [int(s) for s in next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--spots=")), "1,2,3,4").split(",")]
    skip, resume = "--skip-render" in sys.argv, "--resume" in sys.argv
    done = lambda n, *ext: resume and all(os.path.exists(os.path.join(out, n + e)) for e in ext)
    if not skip and not done("base", "_bg.png", ".json"): render(out, "base", L["q"], land)
    base = np.asarray(Image.open(os.path.join(out, "base_bg.png")).convert("RGB"), np.int16)
    bmeta = json.load(open(os.path.join(out, "base.json"), encoding="utf-8"))
    index = {"land": land, "w": bmeta["w"], "h": bmeta["h"], "query": L["q"], "spot_order": SPOT_ORDER[land],
             "form": {k: ("low" if k in LOW else "tree") for k in L["kinds"]}, "plants": {}}
    for item in kinds:
        kid, _, one = item.partition("@")
        for sp in ([int(one)] if one else spots):
            name = f"{kid}_{sp}"
            if kid in REAL[land]:
                e = json.load(open(os.path.join(out, name + "_real.json"), encoding="utf-8"))
                body = np.asarray(Image.open(os.path.join(out, name + "_mask.png")).convert("L"), np.float32) / 255
                e["hides"] = [[p["x"], p["y"], p["kind"]] for p in bmeta["perches"] if behind(p, e["d"], body)]
                index["plants"].setdefault(kid, {})[str(sp)] = e
                print(f"{name}: real  places {len(e['perches'])}  hides {len(e['hides'])}"); continue
            ids = ["-"] * 4; ids[sp - 1] = kid
            if not skip and not done(name, "_bg.png", ".json", "_mask.png"): render(out, name, L["q"] + "&plants=" + ",".join(ids) + "&mask=1", land)
            img = np.asarray(Image.open(os.path.join(out, name + "_bg.png")).convert("RGB"), np.int16)
            meta = json.load(open(os.path.join(out, name + ".json"), encoding="utf-8"))
            if not os.path.exists(os.path.join(out, name + "_mask.png")): sys.exit(f"no mask for {name}: draw it again (without --skip-render)")
            body = np.asarray(Image.open(os.path.join(out, name + "_mask.png")).convert("L"), np.float32) / 255
            body[body < 0.02] = 0
            moved = (np.abs(img - base).max(axis=2) > THRESH).astype(np.uint8) * 255
            # a few lone pixels far from the plant also move a little (seen 12/13: 3 single pixels for rice on ①). Keep only pixels in
            # 8 px cells that hold at least 3 moved pixels, or next to such a cell. A thin stem still fills its cells.
            C = 8; h, w = moved.shape; Hc, Wc = -(-h // C), -(-w // C)
            pad = np.zeros((Hc * C, Wc * C), bool); pad[:h, :w] = moved > 0
            keep = pad.reshape(Hc, C, Wc, C).sum(axis=(1, 3)) >= 3; near = keep.copy()
            near[1:, :] |= keep[:-1, :]; near[:-1, :] |= keep[1:, :]; near[:, 1:] |= keep[:, :-1]; near[:, :-1] |= keep[:, 1:]
            moved = moved * np.kron(near, np.ones((C, C), bool))[:h, :w].astype(np.uint8)
            # the shadow: where the ground (or whatever is there) went darker, outside the plant and a pixel round it
            fi, fb = img.astype(np.float32), base.astype(np.float32)
            lum = lambda q: q[..., 0] * 0.299 + q[..., 1] * 0.587 + q[..., 2] * 0.114
            r = (lum(fi) + 1) / (lum(fb) + 1)
            off = np.asarray(Image.fromarray(((body > 0) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3))) == 0
            shade = np.where((moved > 0) & off & (r < 0.97), np.clip(1 - r, 0, 0.85), 0).astype(np.float32)
            shade = np.asarray(Image.fromarray((shade * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8)), np.float32) / 255 * off
            alpha = body + (1 - body) * shade
            # the plant's colour, taken off the garden behind it at the soft edge of the mask (laid on the garden it gives the drawing back)
            pre = np.where(body[..., None] > 0, np.clip(fi - (1 - body[..., None]) * fb, 0, 255), 0)
            col = np.clip(pre / np.maximum(alpha[..., None], 1e-3), 0, 255)
            a = np.round(alpha * 255).astype(np.uint8)
            ys, xs = np.nonzero(a > 8)
            if not len(xs): print("nothing drawn for", name); continue
            x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
            rgba = np.dstack([np.round(col[y0:y1, x0:x1]).astype(np.uint8), a[y0:y1, x0:x1]])
            fn = f"{name}.webp"
            # lossy WebP with a lossless alpha: a third of the lossless size, mean difference under 1/255 once laid on the picture
            # (checked 12/13), about what the app's JPEG picture already has
            Image.fromarray(rgba, "RGBA").save(os.path.join(out, fn), quality=92, method=6)
            # the plant's places, in the tiers of LANDS (the drawing may be older than a change of tiers)
            near_t, mid_t = [float(v) for v in L["tiers"].split(",")]
            mine = [dict(p, tier=t, dot=dt) for p in meta["perches"] if p.get("plant") == kid
                    for t, dt in [("b1", 6) if p["d"] < near_t else ("b2", 5) if p["d"] < mid_t else ("b3", 4)]]
            d = min((p["d"] for p in mine), default=None)
            # the garden's own places behind the plant: a bird's body there (about 12 x 16 dots above its feet) would lie on the plant
            hides = [[p["x"], p["y"], p["kind"]] for p in bmeta["perches"] if behind(p, d, body)]
            index["plants"].setdefault(kid, {})[str(sp)] = {"image": fn, "x0": x0, "y0": y0, "w": x1 - x0, "h": y1 - y0, "d": d,
                                                            "perches": mine, "hides": hides}
            print(f"{name}: {x1 - x0}x{y1 - y0} at {x0},{y0}  places {len(mine)}  hides {len(hides)}  {os.path.getsize(os.path.join(out, fn)) // 1024} KB")
    json.dump(index, open(os.path.join(out, f"plants_{land}.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("index", os.path.join(out, f"plants_{land}.json"))
    # places on a plant that a plant on another spot stands in front of (by the masks): the app does not use them while it stands
    covers = {}
    for kf, sf in [(k, s) for k in index["plants"] for s in index["plants"][k]]:
        ef = index["plants"][kf][sf]; mf = np.asarray(Image.open(os.path.join(out, f"{kf}_{sf}_mask.png")).convert("L"), np.float32) / 255
        for kb in index["plants"]:
            for sb, eb in index["plants"][kb].items():
                if sb == sf: continue
                hit = [i for i, p in enumerate(eb["perches"]) if behind(p, ef["d"], mf)]
                if hit: covers.setdefault(f"{kf}@{sf}", {})[f"{kb}@{sb}"] = hit
    rule = ("places on a plant (second key) that a plant on another spot (first key) stands in front of: farther than the front plant "
            "and a 12x16-dot window above the feet more than 25% inside its mask. Written by tools/garden_render/cutouts.py; the app "
            "does not use them while the front plant stands.")
    json.dump({"rule": rule, "covers": covers}, open(os.path.join(out, f"covers_{land}.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("covers", sum(len(v) for m in covers.values() for v in m.values()), "places,", os.path.join(out, f"covers_{land}.json"))


if __name__ == "__main__":
    main()
