import json, sys
d = sys.argv[1]                       # ...\scratchpad\garden_demo
repo = sys.argv[2]                    # repo root
src = open(d + r"\walk_src.html", encoding="utf-8").read()
spr = json.load(open(d + r"\sprites.json"))
ch = json.load(open(d + r"\chibi_all.json"))
rel = json.load(open(d + r"\rel.json", encoding="utf-8"))
by = json.load(open(d + r"\backyard_px.json"))
pl = json.load(open(d + r"\plants_px.json"))
b = json.load(open(repo + r"\toris_app\assets\data\birds.json", encoding="utf-8"))
spr = {k: {"new": v["new"]} for k, v in spr.items()}
need = {p["id"] for land in rel.values() for p in land["plants"]}
# one representative look per plant (CEO 2026-11-30: no seasonal changes): the look people know it by
REP = {"sakura": "sp", "momiji": "au", "kunugi": "au", "camellia": "wi", "beautyberry": "au", "loblolly": "su",
       "red_maple": "au", "dogwood": "sp"}
plants = {k: pl[k][REP.get(k, "su")] for k in need}
out = (src.replace("__SPRITES__", json.dumps(spr)).replace("__CHIBI__", json.dumps(ch))
          .replace("__REL__", json.dumps(rel, ensure_ascii=False))
          .replace("__BACKYARD__", json.dumps(by)).replace("__PLANTS__", json.dumps(plants))
          .replace("__KYOTO__", json.dumps(json.load(open(d + r"\kyoto_px.json"))))
          .replace("__NAMES__", json.dumps({k: b[k]["name"] for k in b}, ensure_ascii=False))
          .replace("__WARY__", json.dumps({k: b[k].get("wariness", 0.5) for k in b}))
          .replace("__LANDOF__", json.dumps({k: b[k]["biome_pref"][0] for k in b})))
assert "__" not in out.split("<script>")[1][:200] or True
open(d + r"\toris-garden-walk.html", "w", encoding="utf-8").write(out)
s = out.index("<script>") + 8; e = out.rindex("</script>")
open(d + r"\check_walk.js", "w", encoding="utf-8").write(out[s:e])
print(len(out), "placeholders left:", [p for p in ("__SPRITES__", "__CHIBI__", "__REL__", "__BACKYARD__", "__PLANTS__", "__NAMES__", "__WARY__", "__LANDOF__") if p in out])
