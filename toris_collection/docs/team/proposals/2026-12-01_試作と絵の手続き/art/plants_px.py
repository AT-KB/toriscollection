"""Pixel plants for the garden: 32 species x 4 seasons, same rules as the chibi birds
(one dot = 2 px in the garden, selective outline, a few colours, light from the upper left).

Each species = a form (tree / conifer / cedar / shrub / grass / paddy / sunflower / poke) + colours by season.
Season keys: sp (Mar-May) su (Jun-Aug) au (Sep-Nov) wi (Dec-Feb).
Flowers and fruit only appear in the season they really appear (general phenology; to be checked like the
insect data before shipping).
"""
import sys, json, io, base64, random, math
from PIL import Image, ImageDraw

def hx(c): return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))
def shade(c, k): return tuple(max(0, min(255, int(v * k))) for v in c)

GREEN, DGREEN, YGREEN = "#5E9A45", "#3F7A3A", "#7DB04E"
EVER = {s: GREEN for s in ("sp", "su", "au", "wi")}

# form, size (w,h dots), leaves per season (None = bare), flowers {season: colour}, fruit {season: colour}
P = {
 # ---- Kyoto ----
 "sakura":   dict(form="tree", wh=(22, 26), leaf={"sp": "#F4B8C8", "su": GREEN, "au": "#D98A3A", "wi": None}, flower={"sp": "#FFE1EA"}),
 "ume":      dict(form="tree", wh=(20, 24), leaf={"sp": YGREEN, "su": GREEN, "au": "#9AA84A", "wi": None}, flower={"wi": "#FFF4F6"}, fruit={"su": "#C8D45A"}, twig_flowers=True),
 "kobushi":  dict(form="tree", wh=(20, 26), leaf={"sp": YGREEN, "su": GREEN, "au": "#C9A24A", "wi": None}, flower={"sp": "#FFFFFF"}, fruit={"au": "#C8504A"}),
 "kaki":     dict(form="tree", wh=(22, 26), leaf={"sp": YGREEN, "su": GREEN, "au": "#D4702E", "wi": None}, fruit={"au": "#F08A1E", "wi": "#E07A1A"}),
 "momiji":   dict(form="tree", wh=(22, 24), leaf={"sp": "#8CC255", "su": GREEN, "au": "#D2382A", "wi": None}),
 "kunugi":   dict(form="tree", wh=(24, 28), leaf={"sp": YGREEN, "su": DGREEN, "au": "#B5893A", "wi": "#9A7A4A"}, fruit={"au": "#7A5230"}),
 "enoki":    dict(form="tree", wh=(24, 28), leaf={"sp": YGREEN, "su": GREEN, "au": "#D8B848", "wi": None}, fruit={"au": "#E0782A"}),
 "egonoki":  dict(form="tree", wh=(20, 24), leaf={"sp": YGREEN, "su": GREEN, "au": "#C8B04A", "wi": None}, flower={"sp": "#FFFFFF"}, fruit={"su": "#D8D8C8"}),
 "kuwa":     dict(form="tree", wh=(20, 22), leaf={"sp": YGREEN, "su": GREEN, "au": "#C8B84A", "wi": None}, fruit={"su": "#4A2A4A"}),
 "pine":     dict(form="conifer", wh=(20, 28), leaf=EVER | {"su": "#3F7A3A"}, trunk="#9A5A3A"),
 "camellia": dict(form="shrub", wh=(18, 18), leaf={s: "#2F6A36" for s in ("sp", "su", "au", "wi")}, flower={"wi": "#D8283A", "sp": "#D8283A"}),
 "sazanka":  dict(form="shrub", wh=(18, 18), leaf={s: "#356E3A" for s in ("sp", "su", "au", "wi")}, flower={"au": "#F2A0B8", "wi": "#F2A0B8"}),
 "nanten":   dict(form="shrub", wh=(14, 20), leaf={"sp": "#4E8A40", "su": "#4E8A40", "au": "#B2483A", "wi": "#A8402F"}, flower={"su": "#FFFFFF"}, fruit={"au": "#E0282A", "wi": "#E0282A"}),
 "murasaki_shikibu": dict(form="shrub", wh=(18, 16), leaf={"sp": YGREEN, "su": GREEN, "au": "#C8B04A", "wi": None}, flower={"su": "#E8A0D0"}, fruit={"au": "#9A4ACF", "wi": "#8A44B8"}),
 "noibara":  dict(form="shrub", wh=(18, 14), leaf={"sp": GREEN, "su": GREEN, "au": "#9A8A3A", "wi": None}, flower={"sp": "#FFFFFF"}, fruit={"au": "#D23A2A", "wi": "#C0342A"}),
 "susuki":   dict(form="grass", wh=(16, 22), leaf={"sp": "#7DB04E", "su": "#6EA048", "au": "#C8B46A", "wi": "#B8A27A"}, flower={"au": "#E8DCC0", "wi": "#D8CFB8"}),
 "rice":     dict(form="paddy", wh=(22, 12), leaf={"sp": "#7DC0D8", "su": "#6CB048", "au": "#E0B840", "wi": "#9A8A5A"}),
 # ---- Charlotte ----
 "dogwood":  dict(form="tree", wh=(20, 24), leaf={"sp": YGREEN, "su": GREEN, "au": "#B8322A", "wi": None}, flower={"sp": "#FFFFFF"}, fruit={"au": "#E0282A"}),
 "redbud":   dict(form="tree", wh=(20, 24), leaf={"sp": "#D468B8", "su": GREEN, "au": "#D8B848", "wi": None}, flower={"sp": "#E07ACB"}),
 "magnolia": dict(form="tree", wh=(22, 26), leaf={s: "#2E6A3A" for s in ("sp", "su", "au", "wi")}, flower={"su": "#FFFFFF"}, fruit={"au": "#C8303A"}),
 "tulip_tree": dict(form="tree", wh=(24, 30), leaf={"sp": YGREEN, "su": GREEN, "au": "#E0C030", "wi": None}, flower={"sp": "#F0A040"}),
 "sourwood": dict(form="tree", wh=(20, 24), leaf={"sp": YGREEN, "su": GREEN, "au": "#C0282A", "wi": None}, flower={"su": "#FFFFFF"}),
 "sweetbay": dict(form="tree", wh=(20, 24), leaf={s: "#4E8A5A" for s in ("sp", "su", "au", "wi")}, flower={"su": "#FFFFFF"}, fruit={"au": "#D02A3A"}),
 "service_berry": dict(form="tree", wh=(20, 22), leaf={"sp": YGREEN, "su": GREEN, "au": "#D8602A", "wi": None}, flower={"sp": "#FFFFFF"}, fruit={"su": "#5A2A5A"}),
 "white_oak": dict(form="tree", wh=(26, 30), leaf={"sp": YGREEN, "su": DGREEN, "au": "#A0502A", "wi": "#8A6A4A"}, fruit={"au": "#8A5A2A"}),
 "red_maple": dict(form="tree", wh=(22, 28), leaf={"sp": "#B8484A", "su": GREEN, "au": "#D8282A", "wi": None}, flower={"wi": "#C0282A"}),
 "loblolly": dict(form="conifer", wh=(20, 30), leaf=EVER | {"su": "#3F7A3A"}, trunk="#8A5A3A"),
 "red_cedar": dict(form="cedar", wh=(14, 28), leaf={s: "#2E5A3A" for s in ("sp", "su", "au", "wi")}, fruit={"au": "#6A8AB8", "wi": "#6A8AB8"}),
 "beautyberry": dict(form="shrub", wh=(18, 16), leaf={"sp": YGREEN, "su": GREEN, "au": "#B8B04A", "wi": None}, flower={"su": "#F0A8D8"}, fruit={"au": "#B040C8", "wi": "#9A3AB0"}),
 "buttonbush": dict(form="shrub", wh=(18, 18), leaf={"sp": YGREEN, "su": GREEN, "au": "#B8A040", "wi": None}, flower={"su": "#FFFFFF"}, fruit={"au": "#8A5A3A"}, flower_size=2),
 "pokeweed": dict(form="poke", wh=(16, 22), leaf={"sp": YGREEN, "su": GREEN, "au": "#8AA040", "wi": None}, flower={"su": "#F0E8E0"}, fruit={"au": "#2A1A3A"}),
 "sunflower": dict(form="sunflower", wh=(12, 26), leaf={"sp": YGREEN, "su": GREEN, "au": "#8A8A3A", "wi": None}, flower={"su": "#F2C21E", "au": "#5A3A1A"}),
}

def bark(form): return hx("#6E5440")

# crown shapes: oaks and hackberry spread wide, the tulip tree is tall, cherries and plums open like a vase
SHAPE = {"kunugi": "spread", "enoki": "spread", "white_oak": "spread", "kaki": "round", "tulip_tree": "tall",
         "sweetbay": "tall", "magnolia": "tall", "sakura": "vase", "ume": "vase", "dogwood": "spread", "redbud": "vase",
         "momiji": "spread", "red_maple": "round", "sourwood": "tall", "service_berry": "vase", "kobushi": "round"}

def make(pid, season, rng):
    sp = P[pid]; W, H = sp["wh"]
    px = {}
    leafc = sp["leaf"].get(season)
    flowerc = sp.get("flower", {}).get(season)
    fruitc = sp.get("fruit", {}).get(season)
    trunk = hx(sp.get("trunk", "#6E5440"))
    def put(x, y, c):
        if 0 <= x < W and 0 <= y < H: px[(x, y)] = c
    def blob(cx, cy, rx, ry, base, dens=1.0):
        b = hx(base)
        for y in range(H):
            for x in range(W):
                d = ((x + .5 - cx) / rx) ** 2 + ((y + .5 - cy) / ry) ** 2
                if d <= 1 - rng.random() * 0.28 * (1 if d > 0.55 else 0):
                    if dens < 1 and rng.random() > dens: continue
                    lx, ly = (x + .5 - cx) / rx, (y + .5 - cy) / ry
                    lit = -lx * 0.6 - ly * 0.8          # light from the upper left
                    k = 1.18 if lit > 0.55 else (0.78 if lit < -0.45 else 1.0)
                    if rng.random() < 0.12: k *= 0.88
                    put(x, y, shade(b, k))
    f = sp["form"]
    if f == "tree":
        shape = SHAPE.get(pid, "round")
        tw = 2 if W < 24 else 3; th = int(H * (0.5 if shape == "vase" else 0.42))
        for y in range(H - th, H):
            for x in range(W // 2 - tw // 2, W // 2 - tw // 2 + tw): put(x, y, shade(trunk, 1.1 if x == W // 2 - tw // 2 else 0.85))
        cx, cy, rx, ry = W / 2, H * 0.36, W * 0.46, H * 0.34
        if shape == "spread": cy, rx, ry = H * 0.4, W * 0.5, H * 0.28
        if shape == "tall": rx, ry = W * 0.36, H * 0.4
        if shape == "vase": cy, ry = H * 0.3, H * 0.28
        if leafc:
            # several clumps instead of one ball: wider for spreading trees, stacked for tall ones
            clumps = {"spread": [(-0.55, 0.15), (0.55, 0.12), (0, -0.25), (-0.25, -0.05), (0.3, -0.08)],
                      "tall": [(0, -0.45), (-0.3, 0.0), (0.3, 0.05), (0, 0.35)],
                      "vase": [(-0.5, -0.1), (0.5, -0.1), (0, -0.35), (-0.15, 0.2), (0.2, 0.2)],
                      "round": [(-0.35, 0.1), (0.35, 0.1), (0, -0.3), (0, 0.2)]}[shape]
            for ox, oy in clumps:
                blob(cx + ox * rx * 0.7 + rng.uniform(-1, 1), cy + oy * ry + rng.uniform(-1, 1), rx * 0.62, ry * 0.66, leafc)
        else:  # bare branches in winter: each limb splits into two, twice
            b = shade(trunk, 0.92)
            def limb(x, y, a, L, d):
                for t in range(int(L)): put(int(round(x + math.cos(a) * t)), int(round(y + math.sin(a) * t)), b)
                if d > 0:
                    nx, ny = x + math.cos(a) * L, y + math.sin(a) * L
                    for da in (-0.45, 0.42): limb(nx, ny, a + da + rng.uniform(-0.15, 0.15), L * 0.68, d - 1)
            x0, y0 = W / 2, H - th
            for a0 in (-math.pi / 2 - 0.55, -math.pi / 2, -math.pi / 2 + 0.5): limb(x0, y0, a0 + rng.uniform(-0.1, 0.1), H * 0.2, 2)
        dots = flowerc or fruitc
        if flowerc and sp.get("twig_flowers") and not leafc:
            for i in range(26): put(int(cx + rng.uniform(-rx, rx)), int(cy + rng.uniform(-ry, ry)), hx(flowerc))
        elif dots:
            n = 14 if flowerc else 9
            for i in range(n):
                a, r = rng.uniform(0, math.tau), math.sqrt(rng.random())
                put(int(cx + math.cos(a) * r * rx * 0.85), int(cy + math.sin(a) * r * ry * 0.85), hx(flowerc or fruitc))
        if flowerc and fruitc:
            for i in range(6): put(int(cx + rng.uniform(-rx, rx) * 0.8), int(cy + rng.uniform(-ry, ry) * 0.8), hx(fruitc))
    elif f in ("conifer", "cedar"):
        for y in range(H - 6, H): put(W // 2, y, trunk); put(W // 2 - 1, y, shade(trunk, 0.85))
        b = hx(leafc)
        if f == "conifer":
            tiers = 4
            for i in range(tiers):
                ty = int(H * 0.08 + i * H * 0.19); hw = 3 + i * 2.2
                for y in range(ty, ty + int(H * 0.22)):
                    w = hw * (y - ty + 1) / (H * 0.22)
                    for x in range(int(W / 2 - w), int(W / 2 + w) + 1):
                        put(x, y, shade(b, 1.15 if x < W / 2 - w * 0.3 else (0.8 if x > W / 2 + w * 0.4 else 1.0)))
        else:
            for y in range(1, H - 4):
                w = (W / 2 - 1) * math.sin(math.pi * min(1, (y + 2) / (H - 2))) ** 0.7
                for x in range(int(W / 2 - w), int(W / 2 + w) + 1):
                    put(x, y, shade(b, 1.15 if x < W / 2 - w * 0.3 else (0.8 if x > W / 2 + w * 0.4 else 1.0)))
            if fruitc:
                for i in range(10): put(int(W / 2 + rng.uniform(-W / 3, W / 3)), int(rng.uniform(4, H - 6)), hx(fruitc))
    elif f == "shrub":
        if leafc:
            blob(W / 2, H * 0.58, W * 0.5, H * 0.44, leafc)
            blob(W / 2 + rng.uniform(-2, 2), H * 0.5, W * 0.38, H * 0.34, leafc)
        else:
            b = shade(trunk, 0.95)
            for i in range(10):
                x0, a, L = W // 2 + rng.randint(-2, 2), -math.pi / 2 + rng.uniform(-0.9, 0.9), rng.uniform(H * 0.5, H * 0.9)
                for t in range(int(L)): put(int(x0 + math.cos(a) * t), int(H - 1 + math.sin(a) * t), b)
        dots, n = (flowerc, 10) if flowerc else (fruitc, 16)
        if dots:
            s = sp.get("flower_size", 1) if flowerc else 1
            for i in range(n):
                x, y = int(W / 2 + rng.uniform(-W * 0.4, W * 0.4)), int(H * 0.55 + rng.uniform(-H * 0.36, H * 0.3))
                for dx in range(s):
                    for dy in range(s): put(x + dx, y + dy, hx(dots))
        if flowerc and fruitc:
            for i in range(8): put(int(W / 2 + rng.uniform(-W * 0.4, W * 0.4)), int(H * 0.55 + rng.uniform(-H * 0.3, H * 0.3)), hx(fruitc))
    elif f == "grass":
        b = hx(leafc)
        for i in range(16):
            x0, a, L = W // 2 + rng.randint(-3, 3), -math.pi / 2 + rng.uniform(-0.75, 0.75), rng.uniform(H * 0.45, H * 0.95)
            for t in range(int(L)): put(int(x0 + math.cos(a) * t), int(H - 1 + math.sin(a) * t), shade(b, 1.1 if i % 3 == 0 else 0.92))
            if flowerc and L > H * 0.7:
                for t in range(int(L) - 4, int(L)): put(int(x0 + math.cos(a) * t) + 1, int(H - 1 + math.sin(a) * t), hx(flowerc))
    elif f == "paddy":   # a small rice paddy: water edge, then stalks
        water = hx("#6AA6C0")
        for x in range(W):
            for y in range(H - 3, H): put(x, y, shade(water, 1.1 if (x + y) % 5 == 0 else 1.0))
        b = hx(leafc)
        if season != "wi":
            for i in range(9):
                x0 = 2 + i * 2.2
                for t in range(int(H * (0.55 if season == "sp" else 0.85))): put(int(x0 + (t > H * 0.6) * (1 if season == "au" else 0)), H - 3 - t, shade(b, 1.08 if i % 2 else 0.92))
        else:
            for i in range(9): put(int(2 + i * 2.2), H - 4, b); put(int(2 + i * 2.2), H - 5, b)
    elif f == "sunflower":
        if leafc:
            st = hx("#4E8A3A")
            for y in range(6, H): put(W // 2, y, st)
            for (x, y) in [(W // 2 - 2, 14), (W // 2 - 1, 14), (W // 2 + 1, 18), (W // 2 + 2, 18), (W // 2 - 3, 15), (W // 2 + 3, 19)]: put(x, y, hx(leafc))
            if flowerc:
                c = hx(flowerc)
                for y in range(0, 9):
                    for x in range(W // 2 - 4, W // 2 + 5):
                        d = (x + .5 - W / 2) ** 2 + (y + .5 - 4.5) ** 2
                        if d < 18: put(x, y, c)
                        if d < 5: put(x, y, hx("#5A3A1A"))
    elif f == "poke":
        if leafc:
            st = hx("#B8287A")
            for y in range(4, H): put(W // 2 + (1 if y < H // 2 else 0), y, st)
            blob(W / 2, H * 0.45, W * 0.48, H * 0.32, leafc)
            dots = flowerc or fruitc
            if dots:
                for k in range(3):
                    x = int(W * (0.25 + k * 0.25))
                    for y in range(int(H * 0.55), int(H * 0.8)): put(x, y, hx(dots)); put(x, y - 1, st) if y % 3 == 0 else None
    # selective outline, like the birds
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0)); pix = im.load()
    for (x, y), c in px.items(): pix[x, y] = c + (255,)
    solid = set(px)
    for y in range(H):
        for x in range(W):
            if (x, y) in solid: continue
            nb = [px[(x + dx, y + dy)] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if (x + dx, y + dy) in solid]
            if nb:
                r = sum(c[0] for c in nb) / len(nb); g = sum(c[1] for c in nb) / len(nb); b = sum(c[2] for c in nb) / len(nb)
                k = 0.45
                pix[x, y] = (int(r * k + 20 * (1 - k)), int(g * k + 18 * (1 - k)), int(b * k + 16 * (1 - k)), 255)
    return im

# One representative look per plant (CEO 2026-11-30: "no seasonal changes, too complex").
# The look people know the plant by: blossoms for cherries and plums, autumn colour for maples, berries for nanten.
REP = {"sakura": "sp", "ume": "wi", "kobushi": "sp", "kaki": "au", "momiji": "au", "kunugi": "au", "enoki": "au",
       "egonoki": "sp", "kuwa": "su", "pine": "su", "camellia": "wi", "sazanka": "au", "nanten": "wi",
       "murasaki_shikibu": "au", "noibara": "sp", "susuki": "au", "rice": "au",
       "dogwood": "sp", "redbud": "sp", "magnolia": "su", "tulip_tree": "sp", "sourwood": "au", "sweetbay": "su",
       "service_berry": "sp", "white_oak": "au", "red_maple": "au", "loblolly": "su", "red_cedar": "wi",
       "beautyberry": "au", "buttonbush": "su", "pokeweed": "au", "sunflower": "su"}
assert set(REP) == set(P), set(P) ^ set(REP)

if __name__ == "__main__" and len(sys.argv) > 2 and sys.argv[1] == "--rep":
    out = sys.argv[2]   # writes {id}.png, one representative look each
    import os; os.makedirs(out, exist_ok=True)
    for pid, s in REP.items(): make(pid, s, random.Random(f"{pid}-{s}")).save(os.path.join(out, f"{pid}.png"))
    print("wrote", len(REP)); sys.exit(0)

if __name__ == "__main__":
    out = sys.argv[1]
    data = {}
    seasons = ("sp", "su", "au", "wi")
    S, CW, CH = 3, 28 * 3, 32 * 3
    kyoto = ["sakura", "ume", "kobushi", "kaki", "momiji", "kunugi", "enoki", "egonoki", "kuwa", "pine", "camellia", "sazanka", "nanten", "murasaki_shikibu", "noibara", "susuki", "rice"]
    char = [p for p in P if p not in kyoto]
    blocks = [kyoto, char]
    ncol = max(len(b) for b in blocks)
    sheet = Image.new("RGBA", (ncol * CW + 16, len(blocks) * 4 * CH + 40), (232, 240, 222, 255))
    for bi, block in enumerate(blocks):
        for ci, pid in enumerate(block):
            data[pid] = {}
            for si, s in enumerate(seasons):
                im = make(pid, s, random.Random(f"{pid}-{s}"))
                buf = io.BytesIO(); im.save(buf, "PNG"); data[pid][s] = "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode()
                big = im.resize((im.width * S, im.height * S), Image.NEAREST)
                x0, y0 = 8 + ci * CW, 8 + (bi * 4 + si) * CH + bi * 16
                sheet.alpha_composite(big, (x0 + (CW - big.width) // 2, y0 + (CH - big.height)))
    json.dump(data, open(f"{out}/plants_px.json", "w"))
    sheet.save(f"{out}/plants_px_sheet.png"); print("ok", len(data), sheet.size)
