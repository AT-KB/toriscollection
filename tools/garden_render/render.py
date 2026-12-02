"""Render a garden still (scanned CC0 assets, HDRI light, AO, depth of field) in a headless browser on the GPU,
then paste the crisp chibi pixel birds on top at integer dot sizes. Only the birds' shadows are drawn in 3D.
usage: py -3 tools/garden_render/render.py <out_dir> <name> [query-string] [--page=satoyama.html]
Needs: playwright (chromium), Pillow, and tools/garden_render/assets/ filled by fetch_assets.py. See README.md."""
import asyncio, base64, functools, http.server, io, json, os, sys, threading, time
from PIL import Image

sp, name = sys.argv[1], sys.argv[2]
os.makedirs(sp, exist_ok=True)
HERE = os.path.dirname(os.path.abspath(__file__))
SPRITES = os.path.join(HERE, "..", "..", "toris_app", "assets", "sprites", "chibi")
query = sys.argv[3] if len(sys.argv) > 3 else ""
root = HERE
WANT = ["hiyodori", "mejiro", "shijukara", "enaga", "jou_bitaki", "suzume", "kawasemi"]
sprites = {}
for k in WANT:
    f = os.path.join(SPRITES, k + ".png")
    if not os.path.exists(f): continue
    im = Image.open(f).convert("RGBA"); src = "data:image/png;base64," + base64.b64encode(open(f, "rb").read()).decode()
    a = im.getchannel("A"); bottom = max(y for y in range(im.height) if any(a.getpixel((x, y)) > 0 for x in range(im.width)))
    sprites[k] = {"src": src, "foot": im.height - 1 - bottom, "img": im}

H = functools.partial(http.server.SimpleHTTPRequestHandler, directory=root)
H.log_message = lambda *a: None
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 8768), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()

async def main():
    from playwright.async_api import async_playwright
    async with async_playwright() as p:
        gpu = "--swiftshader" not in sys.argv
        args = ["--ignore-gpu-blocklist", "--enable-gpu", "--use-angle=d3d11"] if gpu else ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"]
        b = await p.chromium.launch(args=args)
        pg = await b.new_page(viewport={"width": 540, "height": 960})
        await pg.add_init_script("window.__SPRITES = " + json.dumps({k: {"src": v["src"], "foot": v["foot"]} for k, v in sprites.items()}))
        t0 = time.time()
        page = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--page=")), "scene.html")
        await pg.goto(f"http://127.0.0.1:8768/{page}" + (("?" + query) if query else ""))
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
base = raw.resize((1080, 1920), Image.LANCZOS)
base.save(os.path.join(sp, f"{name}_bg.png"))
out = base.convert("RGBA")
for pc in sorted(res["perches"], key=lambda o: -o["d"]):          # far birds first
    s = sprites[pc["id"]]; im, dot = s["img"], pc["dot"]
    big = im.resize((im.width * dot, im.height * dot), Image.NEAREST)
    x = round(pc["x"] - big.width / 2); y = round(pc["y"] - (im.height - s["foot"]) * dot)
    out.alpha_composite(big, (x, y))
out.convert("RGB").save(os.path.join(sp, f"{name}.png"))
json.dump(res["perches"], open(os.path.join(sp, f"{name}_perches.json"), "w"))
print("saved", name, base.size)
