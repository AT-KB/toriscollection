"""Render a garden still (scanned CC0 assets, HDRI light, AO, depth of field) in a headless browser on the GPU,
then paste the crisp chibi pixel birds on top at integer dot sizes. Only the birds' shadows are drawn in 3D.
usage: py -3 tools/garden_render/render.py <out_dir> <name> [query-string] [--page=satoyama.html] [--tiers=6.2,9.5] [--to-app]
Needs: playwright (chromium), Pillow, and tools/garden_render/assets/ filled by fetch_assets.py. See README.md."""
import asyncio, base64, functools, http.server, io, json, os, sys, threading, time
from PIL import Image, ImageStat

sp, name = sys.argv[1], sys.argv[2]
os.makedirs(sp, exist_ok=True)
HERE = os.path.dirname(os.path.abspath(__file__))
SPRITES = os.path.join(HERE, "..", "..", "toris_app", "assets", "sprites", "chibi")
query = sys.argv[3] if len(sys.argv) > 3 else ""
root = HERE
WANT = ["hiyodori", "mejiro", "shijukara", "enaga", "jou_bitaki", "suzume", "kawasemi", "aosagi", "hakusekirei"]
sprites = {}
for k in WANT:
    f = os.path.join(SPRITES, k + ".png")
    if not os.path.exists(f): continue
    im = Image.open(f).convert("RGBA"); src = "data:image/png;base64," + base64.b64encode(open(f, "rb").read()).decode()
    a = im.getchannel("A"); bottom = max(y for y in range(im.height) if any(a.getpixel((x, y)) > 0 for x in range(im.width)))
    sprites[k] = {"src": src, "foot": im.height - 1 - bottom, "img": im}

H = functools.partial(http.server.SimpleHTTPRequestHandler, directory=root)
H.log_message = lambda *a: None
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)   # any free port
threading.Thread(target=srv.serve_forever, daemon=True).start()

async def main():
    from playwright.async_api import async_playwright
    async with async_playwright() as p:
        gpu = "--swiftshader" not in sys.argv
        args = ["--ignore-gpu-blocklist", "--enable-gpu", "--use-angle=d3d11"] if gpu else ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"]
        # GARDEN_CHROMIUM: another Chromium to use. GARDEN_CDN: a node_modules folder with the page's libraries, for a machine without jsdelivr
        b = await p.chromium.launch(args=args, executable_path=os.environ.get("GARDEN_CHROMIUM") or None)
        pg = await b.new_page(viewport={"width": 540, "height": 960})
        await pg.add_init_script("window.__SPRITES = " + json.dumps({k: {"src": v["src"], "foot": v["foot"]} for k, v in sprites.items()}))
        cdn = os.environ.get("GARDEN_CDN")
        if cdn:
            async def local(route):   # https://cdn.jsdelivr.net/npm/<package>@<version>/<file> -> <cdn>/<package>/<file>
                pkg, rel = route.request.url.split("/npm/", 1)[1].split("/", 1)
                await route.fulfill(path=os.path.join(cdn, pkg.split("@")[0], rel), content_type="text/javascript", headers={"access-control-allow-origin": "*"})
            await pg.route("https://cdn.jsdelivr.net/npm/**", local)
        pg.on("pageerror", lambda e: print("page error", str(e)[:300], flush=True))
        t0 = time.time()
        page = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--page=")), "scene.html")
        await pg.goto(f"http://127.0.0.1:{srv.server_port}/{page}" + (("?" + query) if query else ""))
        await pg.wait_for_function("window.__result !== undefined", timeout=1_500_000, polling=2000)
        res = await pg.evaluate("window.__result")
        await b.close()
        return res, time.time() - t0

res, secs = asyncio.run(main())
srv.shutdown()
print("seconds", round(secs), "\n" + "\n".join(res.get("log", [])))
if "error" in res:
    print("ERROR", res["error"]); sys.exit(1)
raw = Image.open(io.BytesIO(base64.b64decode(res["jpg"].split(",", 1)[1]))).convert("RGB")
OW, OH = res.get("w", 1080), res.get("h", 1920)
base = raw.resize((OW, OH), Image.LANCZOS)
base.save(os.path.join(sp, f"{name}_bg.png"))
if res.get("mask"):   # mask=1: the planted plants white on black (plants.js plantMask), at the picture's size
    Image.open(io.BytesIO(base64.b64decode(res["mask"].split(",", 1)[1]))).convert("L").resize((OW, OH), Image.LANCZOS).save(os.path.join(sp, f"{name}_mask.png"))

if res.get("depth"):   # depth=1: the garden's distance at every pixel (depth.js), at the working size
    open(os.path.join(sp, f"{name}_depth.png"), "wb").write(base64.b64decode(res["depth"].split(",", 1)[1]))
if "pale=1" in query.split("&"):   # the garden drawn back, so the planted plants stand out (CEO 2026-12-30「背景の草とかグレーでわかりやすい」).
    # Only the app's picture: <name>_bg.png above stays as drawn (cutouts.py measures the plants on it).
    import numpy as np
    from PIL import ImageEnhance
    a = np.asarray(ImageEnhance.Color(base).enhance(0.86), np.float32); y = (np.arange(OH) / OH)[:, None, None]
    k = 0.10 + 0.22 * np.clip((y - 0.311) / 0.244, 0, 1)   # 10 % paper white over the sky, 32 % over the ground
    base = Image.fromarray(np.clip(a * (1 - k) + np.array([243, 247, 234], np.float32) * k, 0, 255).round().astype(np.uint8), "RGB")

def paste(out, sid, x, y, dot, shadow=None):
    s = sprites[sid]; im = s["img"]
    big = im.resize((im.width * dot, im.height * dot), Image.NEAREST)
    if shadow is not None:   # the app's simple shadow: a soft dark ellipse at the feet, pushed away from the sun
        from PIL import ImageDraw, ImageFilter
        lay = Image.new("RGBA", out.size, (0, 0, 0, 0)); g = ImageDraw.Draw(lay)
        cx, cy = x + shadow[0] * 0.5, y + shadow[1] * 0.5; rx = big.width * 0.34 + abs(shadow[0]) * 0.3; ry = max(3, big.width * 0.09)
        g.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=(20, 26, 18, 92)); out.alpha_composite(lay.filter(ImageFilter.GaussianBlur(dot * 0.9)))
    out.alpha_composite(big, (round(x - big.width / 2), round(y - (im.height - s["foot"]) * dot)))

app = res.get("app")
if app:
    # tiers by distance: near (b1) 6 px a dot, middle (b2) 5, far (b3) 4 — at 1080 px wide, as in the trial renders
    near, mid = [float(v) for v in next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--tiers=")), "6.2,9.5").split(",")]
    # the largest sprite is 25 dots wide (and the heron 28 tall): drop places where it would stick out of the picture
    def inside(pc): d = pc["dot"]; return pc["x"] - 12.5 * d >= 0 and pc["x"] + 12.5 * d <= OW and pc["y"] - 28 * d >= 0 and pc["y"] <= OH
    KIND = {"branch": "branch", "shrub": "shrub", "stump": "flat", "stone": "flat", "log": "flat", "table": "flat", "bench": "flat",
            "ground": "ground", "lawn": "ground", "water": "water", "feeder": "feeder"}
    for pc in app["perches"]:
        pc["tier"], pc["dot"] = ("b1", 6) if pc["d"] < near else ("b2", 5) if pc["d"] < mid else ("b3", 4)
        pc["what"] = pc["kind"]; pc["kind"] = KIND[pc["what"]]
    app["perches"] = [pc for pc in app["perches"] if inside(pc)]
    base.save(os.path.join(sp, f"{name}.jpg"), quality=88, optimize=True, progressive=True)
    anchors = app.get("anchors", {})
    for a in anchors.values():   # dot 0: by distance, like a bird
        if not a.get("dot"): a["dot"] = 6 if a["d"] < near else 5 if a["d"] < mid else 4
    mean = [round(c) for c in ImageStat.Stat(base).mean]   # the app fills the frame with this while the picture loads
    meta = {"image": f"{name}.jpg", "w": OW, "h": OH, "air": app["air"], "bg": "#%02x%02x%02x" % tuple(mean[:3]),
            "perches": sorted(app["perches"], key=lambda p: (p["tier"], p["kind"], p["x"])), "anchors": anchors}
    json.dump(meta, open(os.path.join(sp, f"{name}.json"), "w"), indent=1)
    counts = {}
    for pc in meta["perches"]: counts.setdefault(pc["tier"], {}).setdefault(pc["kind"], 0); counts[pc["tier"]][pc["kind"]] += 1
    print("perches by tier/kind", json.dumps(counts, sort_keys=True))
    # how many of the largest birds (25x22 dots; the heron is 25x28) fit in each tier without touching (greedy, 1 dot apart)
    def fit(tier, wd, ht, kinds=None):
        boxes = []
        for pc in sorted((q for q in meta["perches"] if q["tier"] == tier and (kinds is None or q["kind"] in kinds)), key=lambda q: q["x"]):
            dd = pc["dot"]; b = (pc["x"] - wd * dd / 2 - dd, pc["y"] - ht * dd - dd, pc["x"] + wd * dd / 2 + dd, pc["y"] + dd)
            if all(b[2] <= o[0] or o[2] <= b[0] or b[3] <= o[1] or o[3] <= b[1] for o in boxes): boxes.append(b)
        return len(boxes)
    for t in ("b1", "b2", "b3"):
        print(t, "large birds that fit:", fit(t, 25, 22), " up high (branch/shrub/flat):", fit(t, 25, 22, {"branch", "shrub", "flat", "feeder"}),
              " on the ground:", fit(t, 25, 22, {"ground", "flat"}))
    # birds move only to nearby places (CEO 12/06): how far apart are places in the garden (metres, from "g")?
    # the longest link of the minimum spanning tree = the smallest "nearby" radius that still lets a bird reach every place in small hops
    P = [q for q in meta["perches"] if "g" in q]
    if P:
        import math
        dist = lambda a, b: math.dist(a["g"], b["g"])
        def mst_max(ps):
            if len(ps) < 2: return 0.0
            best = {i: dist(ps[0], ps[i]) for i in range(1, len(ps))}; worst = 0.0
            while best:
                i = min(best, key=best.get); worst = max(worst, best.pop(i))
                for j in best: best[j] = min(best[j], dist(ps[i], ps[j]))
            return worst
        print("graph: all places, smallest radius that connects them all: %.2f m" % mst_max(P))
        for t in ("b1", "b2", "b3"):
            print("graph:", t, "within the tier: %.2f m" % mst_max([q for q in P if q["tier"] == t]))
        br = [q for q in P if q["kind"] == "branch"]
        print("graph: inside the tree(s): %d places, radius %.2f m" % (len(br), mst_max(br)))
        print("distances by kind:", {k: (round(min(q["d"] for q in P if q["kind"] == k), 1), round(max(q["d"] for q in P if q["kind"] == k), 1)) for k in sorted({q["kind"] for q in P})})
    # a preview with a few birds where the app would put them (only for looking)
    out = base.convert("RGBA"); used = []; placed = []
    plan = [("b1", "feeder", "hiyodori"), ("b1", "feeder", "mejiro"), ("b2", "flat", "shijukara"), ("b3", "shrub", "enaga"), ("b2", "ground", "suzume")] if any(p["kind"] == "feeder" for p in meta["perches"]) else [("b3", "branch", "hiyodori"), ("b3", "branch", "mejiro"), ("b2", "flat", "kawasemi"), ("b2", "shrub", "enaga"),
            ("b1", "flat", "shijukara"), ("b1", "ground", "suzume"), ("b2", "ground", "hakusekirei"), ("b2", "water", "aosagi"), ("b1", "shrub", "jou_bitaki")]
    for tier, kind, sid in plan:
        if sid not in sprites: continue
        c = [p for p in meta["perches"] if p["tier"] == tier and p["kind"] == kind and all(abs(p["x"] - q["x"]) > 140 or abs(p["y"] - q["y"]) > 120 for q in used)]
        if not c: c = [p for p in meta["perches"] if p["kind"] == kind and all(abs(p["x"] - q["x"]) > 140 or abs(p["y"] - q["y"]) > 120 for q in used)]
        if not c: continue
        p = c[len(c) // 2]; used.append(p); placed.append((p, sid))
    for p, sid in sorted(placed, key=lambda t: -t[0]["d"]):          # far birds first
        paste(out, sid, p["x"], p["y"], p["dot"], p["shadow"] if p["surface"] else None)
    out.convert("RGB").save(os.path.join(sp, f"{name}_preview.png"))
    from PIL import ImageDraw   # a map of every place, for tuning: colour by tier, letter by kind
    mp = base.convert("RGB"); g = ImageDraw.Draw(mp); TC = {"b1": (255, 80, 60), "b2": (255, 210, 40), "b3": (80, 200, 255)}
    for pc in meta["perches"]:
        x, y = pc["x"], pc["y"]; g.ellipse((x - 7, y - 7, x + 7, y + 7), outline=TC[pc["tier"]], width=3); g.text((x + 8, y - 8), pc["kind"][0].upper(), fill=TC[pc["tier"]])
    for k, a in anchors.items():
        g.rectangle((a["x"] - 9, a["y"] - 9, a["x"] + 9, a["y"] + 9), outline=(255, 255, 255), width=3); g.text((a["x"] + 11, a["y"] - 8), k, fill=(255, 255, 255))
    mp.save(os.path.join(sp, f"{name}_perchmap.png"))
    if "--to-app" in sys.argv:   # write straight into the app (toris_app/assets/garden/<name>.jpg + .json)
        dst = os.path.join(HERE, "..", "..", "toris_app", "assets", "garden"); os.makedirs(dst, exist_ok=True)
        base.save(os.path.join(dst, f"{name}.jpg"), quality=88, optimize=True, progressive=True)
        page = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--page=")), "scene.html")
        app_meta = dict(meta, source=f"tools/garden_render/{page} via render.py (Poly Haven CC0 assets)", query=query)
        json.dump(app_meta, open(os.path.join(dst, f"{name}.json"), "w"), indent=1)
        print("wrote into the app:", os.path.normpath(dst))
    print("saved app", name, base.size, len(meta["perches"]), "perches")
    sys.exit(0)

out = base.convert("RGBA")
for pc in sorted(res["perches"], key=lambda o: -o["d"]):          # far birds first
    paste(out, pc["id"], pc["x"], pc["y"], pc["dot"])
out.convert("RGB").save(os.path.join(sp, f"{name}.png"))
json.dump(res["perches"], open(os.path.join(sp, f"{name}_perches.json"), "w"))
print("saved", name, base.size)
