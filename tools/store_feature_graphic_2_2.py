import sys
from PIL import Image, ImageDraw, ImageFont
src, outdir = sys.argv[1], sys.argv[2]
W, H = 1024, 500
PAPER = (246, 248, 240); INK = (31, 59, 36); SUB = (70, 100, 66)
g = Image.open(src).convert("RGB"); assert g.size == (1080, 2400)
# 実画面の庭の部分だけ(カキ・エゴノキ・ナンテン・鳥)。拡大縮小だけで、絵は描き足さない。
scene = g.crop((500, 800, 1080, 1340)).resize((537, 500), Image.LANCZOS)  # カキ・ナンテンと鳥
def make(lang, title, lines, fname, ftitle, fsub, tsize, ssize):
    im = Image.new("RGB", (W, H), PAPER)
    x0 = W - scene.width
    im.paste(scene, (x0, 0))
    # 左へ紙の色に溶かす(境目をやわらげるだけ)
    fade = Image.new("L", (scene.width, H), 0); d = ImageDraw.Draw(fade)
    for x in range(160):
        d.line([(x, 0), (x, H)], fill=int(255 * (1 - x / 160) ** 1.6))
    im.paste(Image.new("RGB", (scene.width, H), PAPER), (x0, 0), fade)
    d = ImageDraw.Draw(im)
    ft = ImageFont.truetype(ftitle, tsize); fs = ImageFont.truetype(fsub, ssize)
    y = 150
    d.text((60, y), title, font=ft, fill=INK); y += tsize + 34
    for ln in lines:
        d.text((62, y), ln, font=fs, fill=SUB); y += int(ssize * 1.5)
    im.save(f"{outdir}/{fname}", "PNG")
    print(fname, im.size)
JB = "C:/Windows/Fonts/YuGothB.ttc"; JM = "C:/Windows/Fonts/YuGothM.ttc"
make("ja", "Toris Collection", ["庭を育てると、鳥が来る。", "本物の声で、鳴いてくれる。"],
     "feature_graphic_ja_1024x500.png", "C:/Windows/Fonts/segoeuib.ttf", JM, 56, 30)
make("en", "Toris Collection", ["Grow a garden. The birds come —", "singing in their real voices."],
     "feature_graphic_en_1024x500.png", "C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/segoeui.ttf", 56, 27)
