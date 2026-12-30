"""
plant_cutouts_to_app.py - bring the planted-plant cut-outs into the app (CEO 2026-12-13「植える植物わどこだ」→「いいね続けて」).

tools/garden_render/cutouts.py (PJ管理部長) draws, for each land, every kind of plant on each of its four planting spots and
writes <kind>_<spot>.webp and the index plants_<land>.json into an output folder (with many working files beside them).
This copies only what the app needs into toris_app/assets/garden/plants/<land>/ (the index, byte for byte, and the cut-outs the
index names), removes cut-outs there that the index no longer names, and checks, before it writes anything:

  - every plant of the land (toris_app/assets/data/plants.json) has a form and a cut-out on every spot of spot_order;
  - every named cut-out exists;
  - the index was made from the same picture as the app's garden picture (assets/garden/<scene>.json): same size, and the same
    render query (the parameters, in any order; `plants=` is not looked at). Otherwise the cut-outs would not line up;
  - every `hides` place is one of the garden picture's own places (same foot point to 0.05 px, same kind).

It also brings covers_<land>.json beside the index: which places on a plant stand behind a plant on another spot (the place is
farther away than the front plant, and a 12 x 16-dot window above its feet is more than a quarter inside the front plant).
The app does not use those places while the front plant stands, so a bird is never drawn over a plant it stands behind (seen
12/13: Kyoto's cherry and plum on spot 4 cover the places of eight kinds on spot 1). cutouts.py writes it from the plants' masks
(12/13 PJ管理部長: the cut-outs now carry the shadow as alpha too, so their alpha is not the plant); only when the source folder
has none is it derived here from the cut-outs' alpha (alpha > 128), as before.

usage: py -3 tools/plant_cutouts_to_app.py <cutouts_dir_kyoto> <cutouts_dir_charlotte> [--check]   ("-" for a land: leave it as it is)
  --check: only check (the source folders against the app's garden pictures), copy nothing.
Prints the size of what goes into the app. Exit 1 if a check fails (nothing is copied then).
"""
import json
import os
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP = os.path.join(ROOT, "toris_app")
SCENE_OF = {"kyoto": "satoyama", "charlotte": "backyard"}


def query_params(q):
    out = {}
    for part in (q or "").split("&"):
        if not part or part.startswith("plants="):
            continue
        k, _, v = part.partition("=")
        out[k] = v
    return out


def check_land(land, src):
    """Problems (a list of strings) for one land's cut-out folder, and the index."""
    problems = []
    idx_path = os.path.join(src, "plants_" + land + ".json")
    if not os.path.exists(idx_path):
        return ["%s: no index %s" % (land, idx_path)], None
    idx = json.load(open(idx_path, encoding="utf-8"))
    scene = json.load(open(os.path.join(APP, "assets", "garden", SCENE_OF[land] + ".json"), encoding="utf-8"))
    plants = json.load(open(os.path.join(APP, "assets", "data", "plants.json"), encoding="utf-8"))
    kinds = sorted(k for k, v in plants.items() if land in (v.get("biome") or []))
    if (idx.get("w"), idx.get("h")) != (scene.get("w"), scene.get("h")):
        problems.append("%s: index size %sx%s, picture %sx%s" % (land, idx.get("w"), idx.get("h"), scene.get("w"), scene.get("h")))
    qi, qs = query_params(idx.get("query")), query_params(scene.get("query"))
    if qi != qs:
        diff = sorted(set(qi.items()) ^ set(qs.items()))
        problems.append("%s: the cut-outs were not drawn from the app's picture (query differs: %s)" % (land, diff))
    spots = sorted({s for order in idx.get("spot_order", {}).values() for s in order})
    if spots != [1, 2, 3, 4]:
        problems.append("%s: spot_order should name spots 1-4, has %s" % (land, spots))
    for form in ("tree", "low"):
        if sorted(idx.get("spot_order", {}).get(form, [])) != [1, 2, 3, 4]:
            problems.append("%s: spot_order[%s] is not an order of 1-4" % (land, form))
    own = [(p["x"], p["y"], p["kind"]) for p in scene["perches"]]
    for k in kinds:
        if idx.get("form", {}).get(k) not in ("tree", "low"):
            problems.append("%s: %s has no form" % (land, k))
        for s in spots:
            e = idx.get("plants", {}).get(k, {}).get(str(s))
            if e is None:
                problems.append("%s: no cut-out for %s on spot %s" % (land, k, s))
                continue
            if not os.path.exists(os.path.join(src, e["image"])):
                problems.append("%s: missing file %s" % (land, e["image"]))
            for f in (e.get("states") or {}).values():
                if not os.path.exists(os.path.join(src, f)):
                    problems.append("%s: missing file %s" % (land, f))
            for p in e.get("perches", []):
                if p.get("plant") != k or p.get("spot") != s or "g" not in p:
                    problems.append("%s: %s_%s has a place without plant/spot/g" % (land, k, s))
                    break
            for hx, hy, hk in e.get("hides", []):
                n = sum(1 for (x, y, kind) in own if abs(x - hx) <= 0.05 and abs(y - hy) <= 0.05 and kind == hk)
                if n != 1:
                    problems.append("%s: %s_%s hides (%s, %s, %s), which is %d of the picture's places" % (land, k, s, hx, hy, hk, n))
    extra = sorted(set(idx.get("plants", {})) - set(kinds))
    if extra:
        problems.append("%s: index has kinds the land does not have: %s" % (land, extra))
    return problems, idx


def covers_of(src, idx):
    """{"<kind>@<spot>": {"<kind>@<spot>": [place index, ...]}}: the places on the second plant that the first one covers."""
    import numpy as np
    from PIL import Image
    H, W = idx["h"], idx["w"]
    alpha = {}
    for k, spots in idx["plants"].items():
        for s, e in spots.items():
            a = np.asarray(Image.open(os.path.join(src, e["image"])).convert("RGBA"))[:, :, 3]
            full = np.zeros((H, W), np.uint8)
            full[e["y0"]:e["y0"] + a.shape[0], e["x0"]:e["x0"] + a.shape[1]] = a
            alpha[(k, s)] = full
    out = {}
    for (k, s), full in sorted(alpha.items()):
        e = idx["plants"][k][s]
        for (k2, s2) in sorted(alpha):
            if s2 == s:
                continue
            hit = []
            for i, p in enumerate(idx["plants"][k2][s2]["perches"]):
                if p["d"] <= e["d"]:
                    continue
                bx0, bx1 = int(p["x"] - 6 * p["dot"]), int(p["x"] + 6 * p["dot"])
                by0, by1 = int(p["y"] - 16 * p["dot"]), int(p["y"])
                win = full[max(0, by0):max(0, by1), max(0, bx0):max(0, bx1)]
                if win.size and (win > 128).mean() > 0.25:
                    hit.append(i)
            if hit:
                out.setdefault("%s@%s" % (k, s), {})["%s@%s" % (k2, s2)] = hit
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    only_check = "--check" in sys.argv
    if len(args) != 2:
        sys.exit(__doc__)
    srcs = {land: os.path.abspath(a) for land, a in zip(("kyoto", "charlotte"), args) if a != "-"}   # "-": leave that land as it is
    problems, idxs = [], {}
    for land, src in srcs.items():
        p, idx = check_land(land, src)
        problems += p
        idxs[land] = idx
    if problems:
        print("NOT copied. %d problem(s):" % len(problems))
        for p in problems[:60]:
            print("  " + p)
        sys.exit(1)
    total = 0
    for land, src in srcs.items():
        idx = idxs[land]
        names = sorted({f for spots in idx["plants"].values() for e in spots.values() for f in [e["image"], *(e.get("states") or {}).values()]})
        size = sum(os.path.getsize(os.path.join(src, n)) for n in names)
        isize = os.path.getsize(os.path.join(src, "plants_" + land + ".json"))
        total += size + isize
        cpath = os.path.join(src, "covers_" + land + ".json")
        covers = json.load(open(cpath, encoding="utf-8"))["covers"] if os.path.exists(cpath) else covers_of(src, idx)
        n_cov = sum(len(v) for m in covers.values() for v in m.values())
        print("%s: %d cut-outs %.0f KB + index %.0f KB; %d places covered by a plant on another spot (%s)" % (
            land, len(names), size / 1024, isize / 1024, n_cov,
            ", ".join(sorted({a + " over " + b for a, m in covers.items() for b in m}))[:300] or "none"))
        if only_check:
            continue
        dst = os.path.join(APP, "assets", "garden", "plants", land)
        os.makedirs(dst, exist_ok=True)
        for f in os.listdir(dst):
            if f.endswith(".webp") and f not in names:
                os.remove(os.path.join(dst, f))
        for n in names:
            shutil.copyfile(os.path.join(src, n), os.path.join(dst, n))
        shutil.copyfile(os.path.join(src, "plants_" + land + ".json"), os.path.join(dst, "plants_" + land + ".json"))
        if os.path.exists(cpath):
            shutil.copyfile(cpath, os.path.join(dst, "covers_" + land + ".json"))
        else:
            rule = ("places on a plant (second key) that a plant on another spot (first key) stands in front of: farther than the "
                    "front plant and a 12x16-dot window above the feet more than 25% covered by its cut-out (alpha > 128). "
                    "Written by tools/plant_cutouts_to_app.py from the cut-outs; the app does not use them while the front plant stands.")
            with open(os.path.join(dst, "covers_" + land + ".json"), "w", encoding="utf-8") as f:
                json.dump({"rule": rule, "covers": covers}, f, ensure_ascii=False, indent=1)
        total += os.path.getsize(os.path.join(dst, "covers_" + land + ".json"))
    print("total %.2f MB%s" % (total / 1024 / 1024, " (checked only)" if only_check else " copied into " + os.path.join(APP, "assets", "garden", "plants")))


if __name__ == "__main__":
    main()
