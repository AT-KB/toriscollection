"""Download the CC0 assets (Poly Haven) the garden renders use into tools/garden_render/assets/.
usage: py -3 tools/garden_render/fetch_assets.py   (no arguments: fetches the standard set below)"""
import json, os, sys, urllib.request
UA = {"User-Agent": "asset-fetch/1.0"}
def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=180).read()
HERE = os.path.dirname(os.path.abspath(__file__))
STANDARD = ["model:island_tree_01:1k", "model:moss_01:1k", "model:grass_medium_01:1k", "model:fern_02:1k", "model:rock_moss_set_01:1k",
            "model:rock_moss_set_02:1k", "model:shrub_03:1k", "model:tree_stump_01:1k", "hdri:kloofendal_48d_partly_cloudy_puresky:2k",
            "hdri:qwantani_dusk_2_puresky:2k", "tex:leafy_grass:2k", "tex:gravel:2k", "tex:forest_ground_04:2k", "tex:clay_plaster:2k",
            "tex:grey_roof_tiles:2k", "tex:mossy_rock:2k",
            # 2026-12-02 app pictures: a second tree shape, bushes, a fallen log, the Charlotte backyard (lawn, table, bench, feeder wood)
            "model:island_tree_02:1k", "model:shrub_01:1k", "model:shrub_02:1k", "model:shrub_04:1k", "model:dead_tree_trunk_02:1k",
            "model:tree_stump_02:1k", "model:grass_bermuda_01:1k", "model:wooden_picnic_table:1k", "model:painted_wooden_bench:1k",
            "model:boulder_01:1k", "model:rock_07:1k", "hdri:qwantani_mid_morning_puresky:2k",
            "tex:brown_planks_04:2k", "tex:bark_brown_02:2k", "tex:old_planks_02:2k", "model:fir_sapling:1k"]
out = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith(("model:", "hdri:", "tex:")) else os.path.join(HERE, "assets")
specs = [a for a in sys.argv[1:] if a.startswith(("model:", "hdri:", "tex:"))] or STANDARD
os.makedirs(out, exist_ok=True)
for spec in specs:
    kind, aid, res = spec.split(":")
    j = json.loads(get(f"https://api.polyhaven.com/files/{aid}"))
    if kind == "model":
        g = j["gltf"][res]["gltf"]
        tot = g["size"] + sum(v["size"] for v in g.get("include", {}).values())
        if tot > 90e6: print("skip", aid, round(tot / 1e6), "MB"); continue
        d = os.path.join(out, aid); os.makedirs(d, exist_ok=True)
        open(os.path.join(d, os.path.basename(g["url"])), "wb").write(get(g["url"]))
        for rel, v in g.get("include", {}).items():
            p = os.path.join(d, rel); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, "wb").write(get(v["url"]))
        for k, v in j.items():   # foliage cut-outs are a separate alpha map in Poly Haven's packs
            if "alpha" in k.lower() and isinstance(v, dict):
                open(os.path.join(d, "textures", f"{aid}_{k.lower()}_1k.jpg"), "wb").write(get(v["1k"]["jpg"]["url"]))
        print("model", aid, round(tot / 1e6, 1), "MB")
    elif kind == "hdri":
        u = j["hdri"][res]["hdr"]["url"]; p = os.path.join(out, f"{aid}_{res}.hdr"); open(p, "wb").write(get(u)); print("hdri", aid, os.path.getsize(p) // 1000, "KB")
    elif kind == "tex":
        d = os.path.join(out, "tex"); os.makedirs(d, exist_ok=True)
        for k, short in (("Diffuse", "diff"), ("nor_gl", "nor"), ("Rough", "rough")):
            if k in j: p = os.path.join(d, f"{aid}_{short}_{res}.jpg"); open(p, "wb").write(get(j[k][res]["jpg"]["url"]))
        print("tex", aid)
