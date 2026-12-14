"""Charlotte: a big American countryside backyard in pixel art (1 dot = 2 px in the garden).

Layers (autumn, for late November):
  far     — rolling pasture, a forest line in fall colour, a small red barn and silo
  house   — white clapboard farmhouse with a front porch (the right part shows at the left edge)
  oak     — the big yard tree; its three branch tiers sit exactly where the app seats birds
            (tops at 30/44/58 % of the 260 px scene = dot rows 39/57/75; reach 94/108/122 px from the trunk)
  feeder  — a wooden hopper feeder on a pole
  squirrel_a / squirrel_b — Eastern Gray Squirrel eating spilled seed (two frames)
Same rules as the birds and plants: few colours, light from the upper left, selective outline.
"""
import sys, json, io, base64, random, math
from PIL import Image

def hx(c): return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))
def sh(c, k): return tuple(max(0, min(255, int(v * k))) for v in c)

class Canvas:
    def __init__(s, w, h): s.w, s.h, s.px = w, h, {}
    def put(s, x, y, c):
        x, y = int(x), int(y)
        if 0 <= x < s.w and 0 <= y < s.h: s.px[(x, y)] = c if len(c) == 3 else c[:3]
    def rect(s, x0, y0, x1, y1, c):
        for y in range(int(y0), int(y1)):
            for x in range(int(x0), int(x1)): s.put(x, y, c)
    def blob(s, cx, cy, rx, ry, base, rng, rough=0.25, light=True):
        b = hx(base) if isinstance(base, str) else base
        for y in range(int(cy - ry - 1), int(cy + ry + 2)):
            for x in range(int(cx - rx - 1), int(cx + rx + 2)):
                d = ((x + .5 - cx) / rx) ** 2 + ((y + .5 - cy) / ry) ** 2
                if d <= 1 - (rng.random() * rough if d > 0.6 else 0):
                    k = 1.0
                    if light:
                        lit = -(x + .5 - cx) / rx * 0.6 - (y + .5 - cy) / ry * 0.8
                        k = 1.16 if lit > 0.5 else (0.8 if lit < -0.45 else 1.0)
                        if rng.random() < 0.1: k *= 0.9
                    s.put(x, y, sh(b, k))
    def image(s, outline=True):
        im = Image.new("RGBA", (s.w, s.h), (0, 0, 0, 0)); p = im.load()
        for (x, y), c in s.px.items(): p[x, y] = c + (255,)
        if outline:
            solid = set(s.px)
            for y in range(s.h):
                for x in range(s.w):
                    if (x, y) in solid: continue
                    nb = [s.px[(x + dx, y + dy)] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if (x + dx, y + dy) in solid]
                    if nb:
                        r = sum(c[0] for c in nb) / len(nb); g = sum(c[1] for c in nb) / len(nb); b = sum(c[2] for c in nb) / len(nb)
                        p[x, y] = (int(r * .45 + 11), int(g * .45 + 10), int(b * .45 + 9), 255)
        return im

def far(rng):
    c = Canvas(260, 44)
    for x in range(260):   # far hills, then the pasture
        h1 = 18 + 6 * math.sin(x * 0.03 + 1.2) + 3 * math.sin(x * 0.083)
        for y in range(int(44 - h1 - 10), 44): c.put(x, y, hx("#8FAF8A"))
        h2 = 12 + 4 * math.sin(x * 0.045 + 0.4) + 2 * math.sin(x * 0.13)
        for y in range(int(44 - h2), 44): c.put(x, y, sh(hx("#8DB060"), 1.0 if (x // 3 + y // 2) % 7 else 0.94))
    fall = ["#D9822B", "#C8502A", "#E0B23A", "#A8452E", "#7E9A44", "#B86A2E"]
    for i in range(70):   # forest line in fall colour
        x = rng.uniform(0, 260); y = 44 - 13 - 4 * math.sin(x * 0.045 + 0.4) + rng.uniform(-2, 1)
        c.blob(x, y, rng.uniform(2.5, 4.5), rng.uniform(2.5, 4), rng.choice(fall), rng, rough=0.3)
    bx, by = 168, 28   # red barn with white trim, and a silo
    c.rect(bx, by, bx + 14, by + 9, hx("#B23A2E")); c.rect(bx - 1, by - 4, bx + 15, by, hx("#7A2A24"))
    for i in range(5): c.rect(bx + 7 - i - 1, by - 4 - i, bx + 7 + i + 1, by - 3 - i, hx("#7A2A24"))
    c.rect(bx + 5, by + 3, bx + 9, by + 9, hx("#F2EEE6")); c.rect(bx + 6, by + 4, bx + 8, by + 9, hx("#8A2E26"))
    c.rect(bx + 16, by - 6, bx + 20, by + 9, hx("#A8A8A2")); c.rect(bx + 16, by - 8, bx + 20, by - 6, hx("#8A8A86"))
    return c.image(outline=False)

def house(rng):
    c = Canvas(64, 100)
    wall, line, roof, trim = hx("#F1ECE2"), hx("#D8D0C0"), hx("#5B6470"), hx("#FFFFFF")
    c.rect(0, 34, 50, 99, wall)
    for y in range(36, 99, 3): c.rect(0, y, 50, y + 1, line)                 # clapboard
    for i in range(22):                                                        # roof slope down to the right
        c.rect(0, 14 + i, 30 + i, 15 + i, sh(roof, 1.0 if (i // 2) % 2 else 0.9))
    c.rect(30, 36, 54, 37, trim)
    c.rect(6, 6, 13, 22, hx("#9A4A3A")); c.rect(5, 5, 14, 7, hx("#7A3A2E"))   # brick chimney
    for wx in (6, 26):                                                         # windows with dark shutters
        c.rect(wx - 3, 46, wx, 62, hx("#2F4A3A")); c.rect(wx + 10, 46, wx + 13, 62, hx("#2F4A3A"))
        c.rect(wx, 46, wx + 10, 62, hx("#9CC4D2")); c.rect(wx, 53, wx + 10, 54, trim); c.rect(wx + 4, 46, wx + 5, 62, trim)
    c.rect(36, 60, 46, 99, hx("#6A4A34")); c.rect(37, 61, 45, 98, hx("#7E5A40")); c.put(43, 80, hx("#E0C070"))   # door
    c.rect(28, 50, 64, 54, hx("#E8E2D6")); c.rect(28, 54, 64, 55, hx("#B8AE9C"))  # porch roof
    for px_ in (30, 48, 62): c.rect(px_, 55, px_ + 2, 96, trim)               # posts
    for x in range(30, 64, 3): c.rect(x, 84, x + 1, 95, trim)                 # railing
    c.rect(30, 84, 64, 85, trim)
    c.rect(26, 95, 64, 99, hx("#A8865E")); c.rect(26, 95, 64, 96, hx("#C29C70"))  # porch floor
    return c.image()

def oak(rng, season="au"):
    W, H = 150, 100
    c = Canvas(W, H); tx = 75
    leaves = {"au": ["#B5652E", "#C9822F", "#9A4E2A", "#D7A03A"], "su": ["#4E8A3E", "#5E9A45", "#3F7A3A", "#6EA84E"]}[season]
    for i in range(46):   # crown behind the branches
        a, r = rng.uniform(0, math.tau), math.sqrt(rng.random())
        c.blob(tx + math.cos(a) * r * 58, 28 + math.sin(a) * r * 18, rng.uniform(9, 14), rng.uniform(7, 10), rng.choice(leaves), rng, rough=0.3)
    bark = hx("#6E5440")
    for y in range(20, 99):   # trunk widening to the ground
        w = 4 + (y - 20) * 0.035 + (3 if y > 92 else 0)
        for x in range(int(tx - w), int(tx + w) + 1): c.put(x, y, sh(bark, 1.12 if x < tx - w * 0.4 else (0.82 if x > tx + w * 0.4 else 1.0)))
    for (top, reach, th) in ((39, 47, 3), (57, 54, 4), (75, 61, 6)):   # the three tiers the birds use
        for side in (-1, 1):
            for t in range(4, reach + 1):
                y = top + (t / reach) * (1 if th > 3 else 0)
                for k in range(th): c.put(tx + side * t, y + k, sh(bark, 1.15 if k == 0 else (0.85 if k == th - 1 else 1.0)))
            for i in range(3):   # a few leaves hanging at the tips
                c.blob(tx + side * (reach - rng.uniform(2, 10)), top - rng.uniform(1, 3), rng.uniform(2.5, 4), 2.2, rng.choice(leaves), rng)
    return c.image()

def feeder(rng):
    c = Canvas(16, 46)
    c.rect(7, 14, 9, 46, hx("#5A4A3A"))                                       # pole
    c.rect(2, 12, 14, 14, hx("#8A6A4A"))                                       # tray
    c.rect(3, 5, 13, 12, hx("#B89A70")); c.rect(5, 7, 11, 11, hx("#D8C8A0"))   # hopper, window of seed
    for i in range(6): c.put(5 + i, 9 + (i % 2), hx("#7A5A3A"))
    for i in range(5): c.rect(2 + i, 4 - i, 14 - i, 5 - i, hx("#6E5236"))      # roof
    return c.image()

SQ = {  # 16x14, facing right. g=grey b=dark back w=belly t=tail e=eye n=nose/ear p=paws/nut
 "a": ["................",
       "..tt............",
       ".tttt...........",
       ".ttbtt......bb..",
       "ttbbbtt....bbbb.",
       "ttbtbbt...bbbebn",
       ".ttbbbt..bbbbbb.",
       "..ttbbtt.bgggwp.",
       "...ttbbbbgggwwp.",
       "....tbbbbggwww..",
       ".....bbbbggwww..",
       "......bbggggww..",
       "......gg.g..gg..",
       "................"],
 "b": ["................",
       "...tt...........",
       "..tttt..........",
       "..ttbtt.........",
       ".ttbbbtt........",
       ".ttbtbbt....bb..",
       "..ttbbbt...bbbb.",
       "...ttbbtt.bbbebn",
       "....ttbbbbbbbbb.",
       ".....tbbbbgggwp.",
       "......bbbbggwwp.",
       "......bbbggwww..",
       "......gg.g..gg..",
       "................"],
}
SQC = {"g": "#8E8A86", "b": "#6E6A66", "w": "#ECE6DA", "t": "#9A9590", "e": "#1E1C1C", "n": "#5A4E4A", "p": "#8A6A4A"}
def squirrel(frame):
    rows = SQ[frame]; c = Canvas(16, 14)
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".": c.put(x, y, hx(SQC[ch]))
    return c.image()

def hawk():
    """Cooper's Hawk soaring, seen from below: short rounded wings, long banded tail."""
    c = Canvas(26, 12)
    wing, tip, body, bar, tail = hx("#7A7268"), hx("#4E4842"), hx("#E6DCCB"), hx("#B0643C"), hx("#8A8278")
    for x in range(0, 26):   # wings, slightly bent
        span = abs(x - 12.5)
        y0 = 4 + (1 if span > 9 else 0) - (1 if 3 < span < 8 else 0)
        for y in range(int(y0), int(y0 + (3 if span < 10 else 2))): c.put(x, y, tip if span > 10 else wing)
    for y in range(2, 9):
        for x in range(11, 15): c.put(x, y, bar if (y % 2 == 0 and 4 <= y <= 7) else body)
    c.rect(11, 1, 15, 3, hx("#5A524C"))                   # head
    for y in range(9, 12):
        for x in range(11, 15): c.put(x, y, tail if y != 10 else tip)
    return c.image()

if __name__ == "__main__":
    out = sys.argv[1]; rng = random.Random(7)
    parts = {"far": far(rng), "house": house(rng), "oak": oak(rng, "au"), "feeder": feeder(rng),
             "squirrel_a": squirrel("a"), "squirrel_b": squirrel("b"), "hawk": hawk()}
    data = {}
    for k, im in parts.items():
        buf = io.BytesIO(); im.save(buf, "PNG"); data[k] = "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode()
    json.dump(data, open(f"{out}/backyard_px.json", "w"))
    # quick composite for review, 180x130 dots at 3x
    S = 3; scene = Image.new("RGBA", (190, 130), (196, 222, 238, 255))
    scene.alpha_composite(parts["far"].crop((0, 0, 190, 44)), (0, 99 - 44 + 4))
    lawn = Image.new("RGBA", (190, 31), (120, 160, 84, 255)); scene.alpha_composite(lawn, (0, 99))
    scene.alpha_composite(parts["oak"], (int(0.55 * 190) - 75, 0))
    scene.alpha_composite(parts["house"], (0, 0))
    scene.alpha_composite(parts["feeder"], (52, 99 - 46 + 8))
    scene.alpha_composite(parts["squirrel_a"], (44, 99 + 2))
    scene.resize((190 * S, 130 * S), Image.NEAREST).save(f"{out}/backyard_px_preview.png"); print("ok")
