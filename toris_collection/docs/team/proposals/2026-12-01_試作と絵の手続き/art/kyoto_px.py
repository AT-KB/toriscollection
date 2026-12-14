"""Kyoto: a Japanese house garden in pixel art, matching the Charlotte backyard (1 dot = 2 px).

  far     — the Higashiyama hills, a five-storey pagoda, town roofs
  house   — a wooden house with a tiled roof, shoji screens and an engawa (veranda) at the left edge
  tree    — a big zelkova (keyaki); its three tiers sit where the app seats birds (same as the oak)
  lantern — a stone lantern (scenery only; it changes nothing in the garden's calculation)
"""
import sys, json, io, base64, random, math
sys.path.insert(0, __file__.rsplit("\\", 1)[0])
from backyard_px import Canvas, hx, sh

def far(rng):
    c = Canvas(260, 46)
    for x in range(260):
        h1 = 22 + 7 * math.sin(x * 0.022 + 0.6) + 3 * math.sin(x * 0.07 + 1.1)   # Higashiyama
        for y in range(int(46 - h1 - 8), 46): c.put(x, y, hx("#7E9E8E"))
        h2 = 11 + 3 * math.sin(x * 0.05 + 2.0)
        for y in range(int(46 - h2), 46): c.put(x, y, sh(hx("#6F9A6A"), 1.0 if (x // 3 + y // 2) % 6 else 0.93))
    for i in range(16):   # town roofs below the hills
        x0 = rng.randint(0, 250); w = rng.randint(6, 12); y0 = 46 - rng.randint(4, 8)
        c.rect(x0, y0, x0 + w, 46, hx("#C9C2B4")); c.rect(x0 - 1, y0 - 2, x0 + w + 1, y0, hx("#5A6068"))
    px_, base = 196, 34   # five-storey pagoda
    c.rect(px_ + 4, 2, px_ + 5, 8, hx("#C8A04A"))
    for k in range(5):
        y = 8 + k * 5; w = 6 + k * 1.5
        c.rect(px_ + 4.5 - w, y, px_ + 4.5 + w, y + 2, hx("#4E5258"))
        c.rect(px_ + 2, y + 2, px_ + 7, y + 5, hx("#8A4A34"))
    return c.image(outline=False)

def house(rng):
    c = Canvas(64, 100)
    wood, dark, shoji, line, roof = hx("#8A6A48"), hx("#5E452E"), hx("#F4F0E2"), hx("#C8BEA6"), hx("#4E545C")
    c.rect(0, 40, 46, 92, wood)
    for x in (0, 14, 30, 44): c.rect(x, 40, x + 2, 92, dark)                    # posts
    for x0 in (2, 16, 32):                                                       # shoji panels
        c.rect(x0, 46, x0 + 12, 86, shoji)
        for y in range(52, 86, 7): c.rect(x0, y, x0 + 12, y + 1, line)
        for x in range(x0 + 4, x0 + 12, 4): c.rect(x, 46, x + 1, 86, line)
    for i in range(26):                                                          # tiled roof, eaves to the right
        y = 14 + i
        c.rect(0, y, 34 + i, y + 1, sh(roof, 1.0 if i % 3 else 0.82))
    c.rect(0, 38, 62, 41, sh(roof, 0.7))
    c.rect(0, 88, 60, 92, hx("#A68660")); c.rect(0, 88, 60, 89, hx("#C2A07A"))  # engawa
    for x in (4, 22, 40, 56): c.rect(x, 92, x + 2, 99, dark)
    c.rect(50, 95, 60, 99, hx("#9A9890"))                                         # stepping stone
    return c.image()

def tree(rng):
    W, H = 150, 100
    c = Canvas(W, H); tx = 75
    leaves = ["#4E8A3E", "#5E9A45", "#3F7A3A", "#6EA84E"]
    for i in range(48):
        a, r = rng.uniform(0, math.tau), math.sqrt(rng.random())
        c.blob(tx + math.cos(a) * r * 60, 26 + math.sin(a) * r * 17, rng.uniform(8, 13), rng.uniform(6, 9), rng.choice(leaves), rng, rough=0.3)
    bark = hx("#7A7064")   # keyaki bark is grey-brown
    for y in range(18, 99):
        w = 4 + (y - 18) * 0.035 + (3 if y > 92 else 0)
        for x in range(int(tx - w), int(tx + w) + 1): c.put(x, y, sh(bark, 1.12 if x < tx - w * 0.4 else (0.82 if x > tx + w * 0.4 else 1.0)))
    for (top, reach, th) in ((39, 47, 3), (57, 54, 4), (75, 61, 6)):
        for side in (-1, 1):
            for t in range(4, reach + 1):
                for k in range(th): c.put(tx + side * t, top + k + (t / reach) * (1 if th > 3 else 0), sh(bark, 1.15 if k == 0 else (0.85 if k == th - 1 else 1.0)))
            for i in range(3):
                c.blob(tx + side * (reach - rng.uniform(2, 10)), top - rng.uniform(1, 3), rng.uniform(2.5, 4), 2.2, rng.choice(leaves), rng)
    return c.image()

def lantern(rng):
    c = Canvas(14, 30); st = hx("#A8A49A")
    c.rect(5, 18, 9, 30, st); c.rect(3, 26, 11, 30, sh(st, 0.9))
    c.rect(3, 12, 11, 18, st); c.rect(5, 13, 9, 16, hx("#3A3A36"))
    for i in range(4): c.rect(1 + i, 8 + i, 13 - i, 9 + i, sh(st, 0.85))
    c.rect(6, 5, 8, 8, st)
    return c.image()

if __name__ == "__main__":
    out = sys.argv[1]; rng = random.Random(11)
    parts = {"far": far(rng), "house": house(rng), "tree": tree(rng), "lantern": lantern(rng)}
    data = {}
    for k, im in parts.items():
        buf = io.BytesIO(); im.save(buf, "PNG"); data[k] = "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode()
    json.dump(data, open(f"{out}/kyoto_px.json", "w"))
    from PIL import Image
    S = 3; scene = Image.new("RGBA", (190, 130), (196, 222, 238, 255))
    scene.alpha_composite(parts["far"].crop((0, 0, 190, 46)), (0, 99 - 46 + 6))
    scene.alpha_composite(Image.new("RGBA", (190, 31), (120, 160, 84, 255)), (0, 99))
    scene.alpha_composite(parts["tree"], (int(0.55 * 190) - 75, 0))
    scene.alpha_composite(parts["house"], (0, 0))
    scene.alpha_composite(parts["lantern"], (56, 99 - 30 + 10))
    scene.resize((190 * S, 130 * S), Image.NEAREST).save(f"{out}/kyoto_px_preview.png"); print("ok")
