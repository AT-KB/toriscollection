"""X 用のクイズ(画像・動画)。CEO 2026-12-31「今日の一羽とっていいよ、あとクイズとかも作って画像、動画」。

出力: marketing/phase-1/SNS部/素材/sns_2.2.0/quiz_2026-12-31/

 1. シルエットクイズの画像(問題・答えの2枚組、1080×1350)
 2. 食べものクイズの画像(問題・答えの2枚組、1080×1350)
 3. シルエットと声のクイズ動画(縦15秒)。作り(ループ・冒頭から鳴らす・常設の Play の札)は
    `build_quiz15` / `build_daily15` のまま。音の組み方は `build_daily15._run_build` をそのまま使う
 4. 実機の「きょうの一羽」(12/31)の問題画面に、答えの鳥の録音を乗せた縦15秒と、答えの画像(写真なし)

守っていること
 - 鳥の絵はアプリと同じちびドット(整数倍・最近傍)。シルエットはアプリの `kSilhouette`(#55606B)で
   塗る(まだ姿を見ていない鳥を影で出すのと同じ見せ方。植栽のプレビュー・図鑑の「声が聞こえた」。`silhouette.dart`)。
 - 名前・食べもの・録音者は birds.json / plants.json / insects.json / _credits.json から取る。手で書かない。
 - 食べものクイズの外れは、**その植物を食べない・その植物につく虫も食べない**鳥だけ(原則4)。
   答えの鳥がその植物を食べることも、ここで確かめてから描く。
 - 写真は使わない。動画に使える写真は `video_ok` のもの(CC0・PD・CC BY)だけで(`02_SNS部.md`)、
   12/31 の答えのハクセキレイは CC BY-SA(`video_ok: false`)。だから実機の答え合わせの画面(写真が出る)は使わず、
   問題の画面 + 写真なしの答えの画像にした。
 - 「コメントして」とは書かない(`build_quiz15` の決めごと)。

実行:
    py -3 tools/video_build/build_quiz_x.py images
    py -3 tools/video_build/build_quiz_x.py videos
    py -3 tools/video_build/build_quiz_x.py real <実機の録画.mp4>
"""
import hashlib
import json
import os
import shutil
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, ".."))

import build_daily15 as D  # noqa: E402  (字体を日本語に差し替える副作用もこれで入る)
import build_quiz15 as Q  # noqa: E402
import build_concept15 as C  # noqa: E402
import build_feature15 as F  # noqa: E402

ROOT = Q.ROOT
DATA = os.path.join(ROOT, "toris_app", "assets", "data")
BIRD_MP3 = os.path.join(ROOT, "toris_app", "assets", "birds")
OUT = os.path.join(ROOT, "marketing", "phase-1", "SNS部", "素材", "sns_2.2.0", "quiz_2026-12-31")
TMPDIR = os.path.join(HERE, "_quiz_x")

SIL = (0x55, 0x60, 0x6B)  # アプリの kSilhouette
INK = (31, 59, 36)
SUB = (108, 134, 106)
FAINT = (176, 188, 172)
TOPC = (247, 250, 242)
LOWC = (231, 240, 226)
WIN = (214, 232, 204)
WINLINE = (76, 140, 76)
JB, JR = D.JP_BOLD, D.JP_REG


def _load(n):
    with open(os.path.join(DATA, n + ".json"), encoding="utf-8") as f:
        return json.load(f)


BIRDS, PLANTS, INSECTS = _load("birds"), _load("plants"), _load("insects")
KYOTO = sorted(k for k, v in BIRDS.items() if "kyoto" in (v.get("biome_pref") or []))


def name(b):
    return BIRDS[b]["name"]


def _h(s):
    return int(hashlib.md5(s.encode("utf-8")).hexdigest(), 16)


def likes(bid, n=3):
    """好きなもの(実際に食べるもの)。`bird_profile.likes` と同じ順。"""
    out = [PLANTS[p]["name"] for p in BIRDS[bid].get("eats_plants") or [] if p in PLANTS]
    out += [INSECTS[i]["name"] for i in BIRDS[bid].get("eats_insects") or [] if i in INSECTS]
    return out[:n]


def linked_to_plant(bid, pid):
    """その植物を食べる、またはその植物につく虫を食べる(= 庭でその植物に寄ってくる)。"""
    b = BIRDS[bid]
    if pid in (b.get("eats_plants") or []):
        return True
    return any(pid in (INSECTS.get(i, {}).get("eats_plants") or [])
               for i in b.get("eats_insects") or [])


# データ(birds.json)には無いが、実際に寄ることがよく知られている組み合わせ。外れには使わない。
#   スズメはツバキやサクラの花をちぎって蜜をなめる(花を落とす「盗蜜」で知られる)。
NOT_A_DECOY = {("camellia", "suzume"), ("sakura", "suzume")}


def _likes_lines(d, y, bid, skip=None):
    """「○○の好きなもの」を2行で(長い虫の名前で字が小さくならないように)。"""
    items = [x for x in likes(bid, 4) if x != skip][:3]
    if not items:
        return
    _center(d, y, f"{name(bid)}の好きなもの" if skip is None else f"{name(bid)}が、ほかに食べるもの",
            JR, 34, SUB)
    _center(d, y + 52, "・".join(items), JB, 38, INK)


def silhouette(sp):
    im = Image.new("RGBA", sp.size, SIL + (255,))
    im.putalpha(sp.getchannel("A"))
    return im


def dot_for(bid, box_w, box_h, top=20):
    sp = Image.open(os.path.join(D.CHIBI, f"{bid}.png"))
    return max(1, min(top, box_w // sp.width, box_h // sp.height))


def choices_for(answer, pool, n, key):
    """外れ n 羽(決まった順で選ぶ)+ 答え。答えの位置も決まった順。"""
    decoys = sorted((b for b in pool if b != answer), key=lambda b: _h(f"{key}|{answer}|{b}"))[:n]
    ch = decoys[:]
    ch.insert(_h(f"{key}|{answer}|slot") % (n + 1), answer)
    return ch


# ── 画像 ──────────────────────────────────────────────
IW, IH = 1080, 1350


def _canvas():
    im = Image.new("RGBA", (IW, IH))
    d = ImageDraw.Draw(im)
    for y in range(IH):
        k = y / IH
        d.line([(0, y), (IW, y)], fill=tuple(int(TOPC[i] + (LOWC[i] - TOPC[i]) * k) for i in range(3)))
    return im


def _center(d, y, s, path, size, fill, max_w=IW - 128):
    f = C.fit(d, s, path, size, max_w)
    d.text(((IW - d.textlength(s, font=f)) / 2, y), s, font=f, fill=fill)


def _frame(im, kind):
    d = ImageDraw.Draw(im)
    d.text((64, 52), f"TORIS COLLECTION  ·  {kind}", font=ImageFont.truetype(JB, 28),
           fill=(139, 168, 128))
    icon = Image.open(F.ICON).convert("RGBA").resize((60, 60), Image.LANCZOS)
    m = Image.new("L", icon.size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, 59, 59], 14, fill=255)
    im.paste(icon, (64, IH - 104), m)
    d.text((140, IH - 92), "Toris Collection  ·  Google Play で無料", font=ImageFont.truetype(JR, 28),
           fill=SUB)


def _card(im, box, label, text, state, art=None):
    """選択肢の札。state = ask / win / lose。"""
    d = ImageDraw.Draw(im)
    x0, y0, x1, y1 = box
    fill = WIN if state == "win" else (255, 255, 255)
    d.rounded_rectangle(box, 28, fill=fill, outline=WINLINE if state == "win" else (222, 230, 216),
                        width=6 if state == "win" else 2)
    col = FAINT if state == "lose" else INK
    d.text((x0 + 22, y0 + 16), label, font=ImageFont.truetype(JB, 30),
           fill=WINLINE if state == "win" else SUB)
    ty = y1 - 74
    if art is not None:
        a = art if state != "lose" else art.copy()
        if state == "lose":
            a.putalpha(a.getchannel("A").point(lambda v: v * 35 // 100))
        im.alpha_composite(a, ((x0 + x1 - a.width) // 2, y0 + 56 + (ty - y0 - 64 - a.height) // 2))
    f = C.fit(d, text, JB, 44, x1 - x0 - 36)
    d.text(((x0 + x1 - d.textlength(text, font=f)) / 2, ty), text, font=f, fill=col)


def silhouette_pair(bid, key="sil"):
    ch = choices_for(bid, KYOTO, 2, key)
    dot = dot_for(bid, 600, 470, top=24)
    sp = D.chibi(bid, dot)
    for answer in (False, True):
        im = _canvas()
        _frame(im, "シルエットクイズ")
        d = ImageDraw.Draw(im)
        head = f"正解は、{name(bid)}" if answer else "このシルエット、どの鳥?"
        _center(d, 140, head, JB, 66, INK)
        art = sp if answer else silhouette(sp)
        im.alpha_composite(art, ((IW - art.width) // 2, 560 - art.height // 2))
        w = (IW - 128 - 2 * 24) // 3
        for i, b in enumerate(ch):
            x0 = 64 + i * (w + 24)
            st = ("win" if b == bid else "lose") if answer else "ask"
            _card(im, (x0, 880, x0 + w, 1030), "ABC"[i], name(b), st)
        if answer:
            _likes_lines(d, 1080, bid)
        im.convert("RGB").save(os.path.join(OUT, f"silhouette_{bid}_{'2_answer' if answer else '1_question'}_1080x1350.png"))
    print(f"  シルエット: {name(bid)} / 選択肢 {[name(b) for b in ch]}")


def food_pair(pid, bid, key="food"):
    assert bid in KYOTO and pid in (BIRDS[bid].get("eats_plants") or []), (pid, bid)
    pool = [b for b in KYOTO if not linked_to_plant(b, pid) and (pid, b) not in NOT_A_DECOY]
    ch = choices_for(bid, pool + [bid], 2, key)
    for b in ch:
        assert (b == bid) == linked_to_plant(b, pid) or b == bid, (pid, b)
    pname = PLANTS[pid]["name"]
    for answer in (False, True):
        im = _canvas()
        _frame(im, "たべものクイズ")
        d = ImageDraw.Draw(im)
        head = f"{pname}を食べに来るのは、どれ?"
        _center(d, 140, head, JB, 62, INK)
        _center(d, 240, f"正解は、{name(bid)}" if answer else "京都の庭で", JR if not answer else JB,
                44, WINLINE if answer else SUB)
        w = (IW - 128 - 2 * 24) // 3
        for i, b in enumerate(ch):
            x0 = 64 + i * (w + 24)
            st = ("win" if b == bid else "lose") if answer else "ask"
            art = D.chibi(b, dot_for(b, w - 40, 300, top=14))
            _card(im, (x0, 360, x0 + w, 900), "ABC"[i], name(b), st, art=art)
        if answer:
            _center(d, 950, f"{pname} → {name(bid)}", JB, 52, INK)
            _likes_lines(d, 1050, bid, skip=pname)
        im.convert("RGB").save(os.path.join(OUT, f"food_{pid}_{bid}_{'2_answer' if answer else '1_question'}_1080x1350.png"))
    print(f"  たべもの: {pname} → {name(bid)} / 選択肢 {[name(b) for b in ch]}")


SILHOUETTE = ["shijukara", "mejiro", "kawasemi", "enaga", "suzume", "hiyodori"]
FOOD = [("kaki", "mejiro"), ("nanten", "jou_bitaki"), ("camellia", "hiyodori"),
        ("egonoki", "yamagara"), ("pine", "shijukara"), ("rice", "suzume")]


def images():
    os.makedirs(OUT, exist_ok=True)
    for b in SILHOUETTE:
        silhouette_pair(b)
    for p, b in FOOD:
        food_pair(p, b)


# ── 動画(シルエットと声) ─────────────────────────────────
def _row(im, t, i, text, state, appear_at):
    k = C.ease((t - appear_at - i * 0.12) / 0.45)
    if k <= 0:
        return
    d = ImageDraw.Draw(im)
    w, h = int(Q.W * 0.76), int(Q.H * 0.058)
    x0 = (Q.W - w) // 2 + int((1 - k) * 60)
    y0 = int(Q.H * 0.455) + i * (h + int(Q.H * 0.016))
    fill = WIN if state == "win" else (255, 255, 255)
    d.rounded_rectangle([x0, y0, x0 + w, y0 + h], 30, fill=fill,
                        outline=WINLINE if state == "win" else (222, 230, 216),
                        width=6 if state == "win" else 2)
    d.text((x0 + 30, y0 + h // 2 - 20), "ABC"[i], font=ImageFont.truetype(JB, 36),
           fill=WINLINE if state == "win" else SUB)
    f = C.fit(d, text, JB, 50, w - 160)
    d.text((x0 + (w - d.textlength(text, font=f)) / 2, y0 + h // 2 - 30), text, font=f,
           fill=FAINT if state == "lose" else INK)


def sil_render(t, credit, q, _fact, env):
    im = Image.new("RGBA", (Q.W, Q.H), (255, 255, 255, 255))
    Q._bg(im)
    looping = t >= Q.T_LOOP
    revealed = Q.T_REVEAL <= t < Q.T_LOOP
    bid = q["answer"][0]
    sp = q["sprite"]
    if revealed:
        art = Image.blend(q["sil"], sp, min(1.0, (t - Q.T_REVEAL) / 0.5))
    else:
        art = q["sil"]
    k = 1.0 if looping else C.ease(t / 0.4)
    if k > 0:
        a = art if k >= 1 else art.resize((max(1, int(art.width * k)), max(1, int(art.height * k))), Image.NEAREST)
        im.alpha_composite(a, ((Q.W - a.width) // 2, int(Q.H * 0.21) - a.height // 2))
    fi = int(round(t * Q.FPS))
    Q._wave(im, t, int(Q.H * 0.39), env[fi] if 0 <= fi < len(env) else 0.0)
    for i, b in enumerate(q["choices"]):
        st = ("win" if b == bid else "lose") if revealed else "ask"
        _row(im, t if not looping else Q.T_OPTIONS + 2.0, i, name(b), st, Q.T_OPTIONS)
    if looping or t < Q.T_REVEAL:
        head, ap = "このシルエットと声、どの鳥?", (t / 0.6 if t < Q.T_REVEAL else (t - Q.T_LOOP) / 0.5)
    else:
        head, ap = f"正解は、{name(bid)}", (t - Q.T_REVEAL) / 0.6
    sub = None
    if Q.T_FACT <= t < Q.T_LOOP:
        sub = q.get("sub")
    C.draw_band(im, ImageDraw.Draw(im), head, sub, credit, ap, brand=Q.BRAND)
    return im


def band_sub(bid):
    """帯の2行目(字の大きさは `draw_band` と同じ)。**入る数だけ**好きなものを並べる(途中で切らない)。"""
    f = ImageFont.truetype(C.FB, int(Q.W * 0.031))
    d = ImageDraw.Draw(Image.new("RGB", (8, 8)))
    head, out = "好きなもの: ", ""
    for x in likes(bid, 4):
        cand = out + "・" + x if out else x
        if d.textlength(head + cand, font=f) > Q.W - 2 * int(Q.W * 0.06):
            break
        out = cand
    return head + out if out else None


def _run(key, q, render, src, credit):
    orig = (Q.render, Q.audio_for, Q.OUT_DIR, D.TMP)
    os.makedirs(TMPDIR, exist_ok=True)
    try:
        Q.render = lambda t, cr, qq, fact, ev: render(t, credit, qq, fact, ev)
        Q.audio_for = lambda qq: ([src], credit)
        Q.OUT_DIR, D.TMP = OUT, TMPDIR
        D._run_build(key, q)
    finally:
        Q.render, Q.audio_for, Q.OUT_DIR, D.TMP = orig
        shutil.rmtree(os.path.join(TMPDIR, f"_daily_{key}"), ignore_errors=True)


def videos(ids=None):
    os.makedirs(OUT, exist_ok=True)
    for bid in ids or SILHOUETTE[:4]:
        sp = D.chibi(bid, dot_for(bid, 560, 470, top=22))
        q = {"answer": (bid, name(bid)), "choices": choices_for(bid, KYOTO, 2, "silv"),
             "sprite": sp, "sil": silhouette(sp), "sub": band_sub(bid),
             "out": f"quiz_silhouette_voice_{bid}_15s_1080x1920.mp4"}
        q["decoy"] = ("", "・".join(name(b) for b in q["choices"] if b != bid))
        _run(f"silv_{bid}", q, sil_render, os.path.join(BIRD_MP3, f"{bid}.mp3"), D._credit(bid))


# ── 実機の「きょうの一羽」(12/31) ─────────────────────────
REAL_DAY, REAL_ANSWER = "2026-12-31", "hakusekirei"
# 1080×2400 の録画から、ダイアログ(y=525〜1880)の上下を少し含めて切り、Play の札(y=1292〜)より上に
# 収まるよう**縮めるだけ**(画面の中身は描き足さない・消さない)。左右の余白は、録画の暗い背景の色で埋める。
REAL_CROP = (0, 470, 1080, 1900)
REAL_FIT_H = 1270


def real(rec):
    import subprocess
    import imageio_ffmpeg
    os.makedirs(OUT, exist_ok=True)
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    still = os.path.join(TMPDIR, "real_q.png")
    os.makedirs(TMPDIR, exist_ok=True)
    # 問題の画面は静止している(0〜8.6秒)。4秒目の1コマを使う = 録画のコマそのもの。
    subprocess.run([ff, "-v", "quiet", "-y", "-ss", "4", "-i", rec, "-frames:v", "1", still], check=True)
    shot = Image.open(still).convert("RGBA")
    assert shot.size == (1080, 2400), shot.size
    screen = _fit_screen(shot, REAL_CROP)

    def render(t, credit, q, _fact, env):
        im = screen.copy()
        head = "この声、どの鳥?"
        # 日付は出さない(投稿するのは 2.2.1 の公開後。その日のアプリの鳥とは違う)
        sub = "アプリの「きょうの一羽」より(4択)"
        C.draw_band(im, ImageDraw.Draw(im), head, sub, credit, min(1.0, t / 0.6), brand=Q.BRAND)
        return im

    q = {"answer": (REAL_ANSWER, name(REAL_ANSWER)), "decoy": ("", "(4択)"),
         "out": f"quiz_app_daily_{REAL_DAY}_question_15s_1080x1920.mp4"}
    _run("real", q, render, os.path.join(BIRD_MP3, f"{REAL_ANSWER}.mp3"), D._credit(REAL_ANSWER))
    os.remove(still)

    # 答えの画像(写真は使わない。ちびドット・名前・録音者・好きなもの)
    im = _canvas()
    _frame(im, "きょうの一羽 の答え")
    d = ImageDraw.Draw(im)
    _center(d, 140, f"正解は、{name(REAL_ANSWER)}", JB, 66, INK)
    sp = D.chibi(REAL_ANSWER, dot_for(REAL_ANSWER, 600, 500, top=24))
    im.alpha_composite(sp, ((IW - sp.width) // 2, 600 - sp.height // 2))
    _center(d, 920, D._recordist(REAL_ANSWER), JR, 34, SUB)
    _likes_lines(d, 1010, REAL_ANSWER)
    im.convert("RGB").save(os.path.join(OUT, f"quiz_app_daily_{REAL_DAY}_answer_1080x1350.png"))
    print(f"  実機のきょうの一羽: 答え {name(REAL_ANSWER)}")


# ── 実機の「Today's bird」(英語・シャーロット、12/31) ─────────────────
# 答えの Eastern Bluebird の写真は CC BY 2.0(`video_ok: true`)なので、**答え合わせの画面まで実機のまま**使える。
# 録画は「問い」と「答え」の2つの画面しかない(答えを押した 9.3 秒目で1回だけ変わる。動きは無い)。
EN_ANSWER = "eastern_bluebird"
EN_Q_AT, EN_A_AT = 5.0, 12.0   # 録画の中で、問い・答えの画面を取る時刻
# ダイアログだけを切り出す(中身はそのまま)。後ろの庭には、土地を替える前の京都の鳥
# (「ココ the Long-tailed Tit」)の札が暗く映っていて、英語の投稿でカタカナが読めてしまうため。
EN_Q_BOX = (173, 527, 907, 1879)   # 問いのダイアログ(録画の画素から測った外形)
EN_A_BOX = (105, 429, 975, 1977)   # 答えのダイアログ


def _fit_screen(shot, crop, only=False):
    """録画の一部を、Play の札より上(高さ REAL_FIT_H)に縮めて置く。縮めるだけで、描き足さない。
    [only] = ダイアログだけ(角の丸みの外は録画の暗い地の色で埋める)。"""
    part = shot.crop(crop)
    if only:
        m = Image.new("L", part.size, 0)
        ImageDraw.Draw(m).rounded_rectangle([0, 0, part.width - 1, part.height - 1], 64, fill=255)
        part.putalpha(m)
    k = REAL_FIT_H / part.height
    part = part.resize((int(part.width * k), REAL_FIT_H), Image.LANCZOS)
    screen = Image.new("RGBA", (Q.W, Q.H), shot.getpixel((6, 1300)))
    screen.alpha_composite(part, ((Q.W - part.width) // 2, 12))
    return screen


def _credit_en(bid):
    creds = {r["id"]: r for r in json.load(open(os.path.join(BIRD_MP3, "_credits.json"), encoding="utf-8"))}
    c = creds[bid]
    return (f"Recording: {c['recordist']} · xeno-canto XC{c['xc_id']} · "
            f"{D._license(c['license'])}   ·   Ambience: Freesound (CC0)")


def real_en(rec):
    import subprocess
    import imageio_ffmpeg
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMPDIR, exist_ok=True)
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    shots = []
    for at in (EN_Q_AT, EN_A_AT):
        p = os.path.join(TMPDIR, f"en_{at}.png")
        subprocess.run([ff, "-v", "quiet", "-y", "-ss", str(at), "-i", rec, "-frames:v", "1", p], check=True)
        shots.append(Image.open(p).convert("RGBA"))
        os.remove(p)
    assert all(x.size == (1080, 2400) for x in shots)
    q_screen, a_screen = (_fit_screen(x, box, only=True) for x, box in zip(shots, (EN_Q_BOX, EN_A_BOX)))
    en_name = BIRDS[EN_ANSWER]["english"]

    def render(t, credit, q, _fact, env):
        if t < Q.T_REVEAL:
            im, head, sub, ap = q_screen.copy(), "Whose song is this?", "From “Today's bird” in the app (4 choices)", t / 0.6
        else:
            im, head, sub, ap = a_screen.copy(), f"It's the {en_name}", "Real recording · real photo · in the app", (t - Q.T_REVEAL) / 0.6
        C.draw_band(im, ImageDraw.Draw(im), head, sub, credit, min(1.0, ap), brand=Q.BRAND)
        return im

    q = {"answer": (EN_ANSWER, en_name), "decoy": ("", "(4 choices)"),
         "out": f"quiz_app_daily_en_{REAL_DAY}_{EN_ANSWER}_15s_1080x1920.mp4"}
    _run("real_en", q, render, os.path.join(BIRD_MP3, f"{EN_ANSWER}.mp3"), _credit_en(EN_ANSWER))
    print(f"  実機の Today's bird(英語): 答え {en_name}")


if __name__ == "__main__":
    a = sys.argv[1:]
    if not a or a[0] == "images":
        images()
    if a and a[0] == "videos":
        videos(a[1:] or None)
    if a and a[0] == "real":
        real(a[1])
    if a and a[0] == "real_en":
        real_en(a[1])
