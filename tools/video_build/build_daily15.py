"""きょうの一羽の15秒(日本語)。**アプリの「きょうの一羽」と同じ鳥**で、毎朝の投稿にする。

CEO 2026-11-19「今日の1羽はOK」(戦略 統合版 P1)。
鳥は `tools/daily_bird.py`(アプリと1ビットも違わない選び方)で決める。
見た人がアプリを開くと、同じ鳥の当てっこが待っている。

作りは 8月の `build_quiz15.py`(ループする当てっこ)をそのまま使い、
**字幕を日本語に、答え合わせの一言を日本語に**しただけ。理由はそちらの冒頭に書いてある
(ループさせる / 「コメントして」と書かない / 冒頭0秒から鳴らす / CTA は常設の札)。

## 決めごと
- 答えになれる鳥は、アプリと同じ **ちびドット・写真・録音の3つがそろう鳥**
  (`daily_bird.eligible_ids()`。2026-11-29「庭の見た目」§9)。
- 2択の外れは、アプリの4択のうち**答え以外でちびドットがある最初の鳥**(同じ土地の鳥)。
- 鳥の絵は**アプリと同じちびドットのファイル**(`assets/sprites/chibi/`)を、**整数倍・最近傍**で
  拡大する(2択の札は1ドット7px、答え合わせは1ドット14px。どの鳥も同じ倍率なので、
  大きさの順番は崩れない)。答え合わせでちびドットが育つときも、整数の倍率を1段ずつ上げる。
- 録音はアプリ同梱のもの。**11/16 の CEO 確認で全部の鳥を動画に使ってよい**ことになっている。
  クレジットの行に、録音者・XC番号・**ライセンス名**を必ず出す(BY は表示が条件)。
- 1日1本。ファイル名に日付と鳥を入れる(予約投稿で取り違えない)。
- **答え合わせは「ちびドット → 本物の写真 → 録音者」の順**(ドット絵の戦略 §5・仕様 §9 Q5)。
  左にちびドット(主役・大きく)、右に写真(小さく)と撮影者・ライセンス・出典、最後に録音者。
  写真は `toris_app/assets/data/photo_credits.json` で **`video_ok` が true の写真だけ**
  (CC0・PD・CC BY。BY-SA は使った動画全体に継承がかかる読み方があるので使わない)。
  使える写真が無い鳥は、写真なしで「ちびドット → 録音者」。
- 🔴 **ちびドットの入った版が Play に出るまで、予約用の `素材/daily/` には書き出さない**
  (仕様 §9 Q7・背骨5「アプリに入っていない絵を、アプリの絵として出さない」。
  出題の決め方も同じ版で変わるので、それまでの動画はアプリの鳥とずれる)。
  試しは `--out <一時フォルダ>`。Play に出たら [CHIBI_ON_PLAY] にその版を書く。

実行:
    py -3 tools/video_build/build_daily15.py                 # あすから7日分(京都)
    py -3 tools/video_build/build_daily15.py 2026-11-20 7    # 日付から7日分
    py -3 tools/video_build/build_daily15.py 2026-11-20 1 kyoto --frame 9.0 --out <DIR>  # 1コマだけ確かめる
    py -3 tools/video_build/build_daily15.py 2026-11-20 1 kyoto --out <DIR>  # 書き出し先を変える(試し)
"""
import json
import os
import sys
from datetime import date, timedelta

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, ".."))

import build_concept15 as C  # noqa: E402
import build_quiz15 as Q  # noqa: E402
import build_feature15 as F  # noqa: E402
import daily_bird as DB  # noqa: E402

JP_BOLD = "C:/Windows/Fonts/YuGothB.ttc"
JP_REG = "C:/Windows/Fonts/YuGothM.ttc"

# 字幕・選択肢・「?」を日本語の字体に差し替える(部品は 8月のまま)。
C.FT, C.FB = JP_BOLD, JP_REG
Q.FT, Q.FB = JP_BOLD, JP_BOLD

# ちびドットの入った版(と、きょうの一羽の新しい決め方)が Play に出たら、その版を書く
# (例: "2.1.0")。None のあいだは、予約用の daily/ には書き出さない(仕様 §9 Q7)。
CHIBI_ON_PLAY = None

L1 = "この声は、どっち?"
L2 = "きょうの一羽"
OUT = os.path.join(F.OUT_DIR, "daily")
# 中間のコマ(1本 450 枚)を置く所。`--out` を付けたときは書き出し先の下に置く。
TMP = HERE
LICENSE = {
    "by-nc-sa": "CC BY-NC-SA", "by-nc-nd": "CC BY-NC-ND", "by-sa": "CC BY-SA",
    "by-nc": "CC BY-NC", "by": "CC BY", "zero": "CC0",
}


def _license(url):
    parts = [p for p in url.strip("/").split("/") if p]
    try:
        i = parts.index("licenses")
        return f"{LICENSE.get(parts[i + 1], parts[i + 1])} {parts[i + 2]}"
    except (ValueError, IndexError):
        return url


def _credit(bird_id):
    creds = {r["id"]: r for r in json.load(open(os.path.join(
        Q.ROOT, "toris_app", "assets", "birds", "_credits.json"), encoding="utf-8"))}
    c = creds[bird_id]
    return (f"録音: {c['recordist']} · xeno-canto XC{c['xc_id']} · "
            f"{_license(c['license'])}   ·   環境音: Freesound (CC0)")


PHOTOS = os.path.join(Q.ROOT, "toris_app", "assets", "photos")
PHOTO_CREDITS = os.path.join(Q.ROOT, "toris_app", "assets", "data", "photo_credits.json")
CHIBI = os.path.join(Q.ROOT, "toris_app", "assets", "sprites", "chibi")

# ちびドットの1ドットの大きさ(px)。**整数**。どの鳥も同じ(大きさの順番を崩さない)。
OPTION_DOT = 7     # 2択の札。いちばん背の高いアオサギ(28ドット)で 196px
REVEAL_DOT = 14    # 答え合わせ。小さい鳥(18×16)で 252×224px、アオサギで 350×392px

# 答え合わせの置き場所。2択の札(y < H*0.50)・右下の Google Play の札(帯の上 132px、
# y = H*0.673〜0.742 の右側)・字幕の帯(H*0.755 から下)を避けて決めた。
LEFT_CX = 0.27     # 左の列(ちびドット)の真ん中
RIGHT_X = 0.535    # 右の列(写真と文字)の左端
RIGHT_W = 0.40     # 右の列の幅
ART_CY = 0.605     # ちびドットの真ん中の高さ
PHOTO_Y = 0.512    # 写真の上端
PHOTO_H = 0.11     # 写真の高さの上限(下に3行を置いても札にかからない)


def video_photo(bird_id):
    """動画に使ってよい写真 → (写真の画像, 撮影者の1行目, ライセンスと出典の2行目)。
    無い・使えない(video_ok でない)なら None。"""
    if not os.path.exists(PHOTO_CREDITS):
        return None
    c = json.load(open(PHOTO_CREDITS, encoding="utf-8")).get(bird_id)
    p = os.path.join(PHOTOS, f"{bird_id}.webp")
    if not c or c.get("video_ok") is not True or not os.path.exists(p):
        return None
    return (Image.open(p).convert("RGBA"), f"写真: {c['author']}",
            f"{c['license']} · Wikimedia Commons · 縮小して使用")


def _recordist(bird_id):
    """答え合わせの最後に出す、録音者の1行(帯の下のクレジットとは別に、順番を見せる)。"""
    creds = {r["id"]: r for r in json.load(open(os.path.join(
        Q.ROOT, "toris_app", "assets", "birds", "_credits.json"), encoding="utf-8"))}
    return f"録音: {creds[bird_id]['recordist']} · xeno-canto"


def chibi(bird_id, dot, a=1.0):
    """アプリと同じちびドットを、1ドット = [dot] px(整数)で。最近傍。[a] は不透明度。"""
    sp = Image.open(os.path.join(CHIBI, f"{bird_id}.png")).convert("RGBA")
    dot = max(1, int(dot))
    sp = sp.resize((sp.width * dot, sp.height * dot), Image.NEAREST)
    if a < 1.0:
        sp.putalpha(sp.getchannel("A").point(lambda v: int(v * max(0.0, a))))
    return sp


def _option_chibi(im, t, i, bird_id, name, state):
    """2択の1つ(`build_quiz15._option` と同じ札)。絵だけ、ちびドットを整数倍で置く。"""
    from PIL import ImageFont
    x = int(Q.W * (0.09 if i == 0 else 0.53))
    y = int(Q.H * 0.300)
    w = int(Q.W * 0.38)
    k = Q.ease((t - Q.T_OPTIONS - i * 0.25) / 0.5)
    if k <= 0:
        return
    dim = 0.32 if state == "lose" else 1.0
    fill = Q.mix((255, 255, 255), Q.ON, 0.16) if state == "win" else (255, 255, 255)
    Q.card(im, [x, y, x + w, y + int(Q.H * 0.200)], 34, fill, int(238 * k * dim))
    if state == "win":
        ImageDraw.Draw(im).rounded_rectangle(
            [x, y, x + w, y + int(Q.H * 0.200)], 34, outline=Q.ON + (255,), width=7)
    # 足(いちばん下の行)を札の中の同じ線にそろえる。
    sp = chibi(bird_id, OPTION_DOT, k * dim)
    feet = y + int(Q.H * 0.018) + 28 * OPTION_DOT
    im.alpha_composite(sp, (x + (w - sp.width) // 2, feet - sp.height))
    f = ImageFont.truetype(Q.FB, int(Q.W * 0.028))
    d = ImageDraw.Draw(im)
    for j, part in enumerate(name.split(" ", 1)):
        tw = d.textlength(part, font=f)
        Q.text_a(im, (x + (w - tw) / 2, y + int(Q.H * 0.128) + j * 38), part, f,
                 Q.INK, k * dim)
    lab = "A" if i == 0 else "B"
    fl = ImageFont.truetype(Q.FT, int(Q.W * 0.040))
    Q.card(im, [x + 18, y + 18, x + 90, y + 90], 24,
           Q.ON if state == "win" else (236, 242, 230), int(240 * k * dim))
    tw = d.textlength(lab, font=fl)
    Q.text_a(im, (x + 54 - tw / 2, y + 32), lab, fl,
             Q.PAPER if state == "win" else Q.SUB, k * dim)


def _line(im, cx, y, line, alpha, box_w):
    """右の列の、真ん中そろえの1行。長い名前は縮める(切らない。クレジットは全部出す)。"""
    from PIL import ImageFont
    f = ImageFont.truetype(JP_REG, 21)
    d = ImageDraw.Draw(im)
    tw = d.textlength(line, font=f)
    if tw > box_w + 40:
        f = ImageFont.truetype(JP_REG, max(14, int(21 * (box_w + 40) / tw)))
        tw = d.textlength(line, font=f)
    Q.text_a(im, (cx - tw / 2, y), line, f, (108, 128, 104), alpha)


def _reveal(im, t, a_id, photo, recordist):
    """答え合わせ: **ちびドット → 本物の写真 → 録音者**の順に出る。

    左の列にちびドット(主役・大きく)。整数の倍率を1段ずつ上げて育てる(半端な倍率で
    拡大しない)。右の列に写真(video_ok の鳥だけ)と撮影者・ライセンス・出典の2行、
    最後に録音者の1行。写真が無い鳥は、右の列に録音者だけ。
    """
    k = Q.ease((t - Q.T_REVEAL - 0.3) / 0.9)
    if k > 0:
        sp = chibi(a_id, max(1, round(REVEAL_DOT * k)))
        cx, cy = int(Q.W * LEFT_CX), int(Q.H * ART_CY)
        im.alpha_composite(sp, (cx - sp.width // 2, cy - sp.height // 2))
    box_w = int(Q.W * RIGHT_W)
    cx = int(Q.W * RIGHT_X) + box_w // 2
    y = int(Q.H * PHOTO_Y)
    if photo is not None:
        # 写真は少し遅れて、静かに出る(主役はドット絵)。
        kp = Q.ease((t - Q.T_REVEAL - 0.9) / 0.6)
        if kp > 0:
            ph, line1, line2 = photo
            box_h = int(Q.H * PHOTO_H)
            s = min(box_w / ph.size[0], box_h / ph.size[1])
            pw, phh = max(1, int(ph.size[0] * s)), max(1, int(ph.size[1] * s))
            p = ph.resize((pw, phh), Image.LANCZOS)
            mask = Image.new("L", (pw, phh), 0)
            ImageDraw.Draw(mask).rounded_rectangle([0, 0, pw - 1, phh - 1], 18,
                                                   fill=int(255 * kp))
            p.putalpha(mask)
            im.alpha_composite(p, (int(Q.W * RIGHT_X) + (box_w - pw) // 2, y))
            for j, line in enumerate((line1, line2)):
                _line(im, cx, y + phh + 8 + j * 26, line, kp, box_w)
        y += int(Q.H * PHOTO_H) + 8 + 2 * 26
        at = Q.T_REVEAL + 1.6
    else:
        y += int(Q.H * PHOTO_H) // 2
        at = Q.T_REVEAL + 1.2
    # 最後に録音者。
    kr = Q.ease((t - at) / 0.6)
    if kr > 0:
        _line(im, cx, y, recordist, kr, box_w)


def _likes_ja(bird_id):
    """答え合わせの一言。好きなものを1つ(データから取る。手で書かない)。"""
    sys.path.insert(0, os.path.join(Q.ROOT, "toris_collection"))
    import data  # noqa: E402
    import bird_profile as bp  # noqa: E402
    prof = bp.build(bird_id, data.BIRDS[bird_id], data.PLANTS, data.INSECTS, data.BIOMES)
    if not prof["likes"]:
        return ""
    return prof["likes"][0]["entity"].get("name", "")


def render(t, credit, q, likes, env):
    """`build_quiz15.render` と同じ絵。帯の言葉は日本語、鳥はちびドット。"""
    a_id, a_name = q["answer"]
    d_id, d_name = q["decoy"]
    a_slot = q["a_slot"]
    im = Image.new("RGBA", (Q.W, Q.H), (255, 255, 255, 255))
    Q._bg(im)
    looping = t >= Q.T_LOOP
    revealed = Q.T_REVEAL <= t < Q.T_LOOP
    Q._mark(im, t if not looping else t - Q.T_LOOP + 0.4)
    fi = int(round(t * Q.FPS))
    Q._wave(im, t, int(Q.H * 0.285), env[fi] if 0 <= fi < len(env) else 0.0)
    for i in range(2):
        is_answer = (i == a_slot)
        bid, nm = (a_id, a_name) if is_answer else (d_id, d_name)
        state = ("win" if is_answer else "lose") if revealed else "ask"
        _option_chibi(im, t if not looping else Q.T_OPTIONS + 0.9, i, bid, nm, state)
    if revealed:
        _reveal(im, t, a_id, q.get("photo"), q["recordist"])
    sub = None
    if Q.T_FACT <= t < Q.T_LOOP:
        sub = a_name + (f"  ·  {likes}が好き" if likes else "")
    if looping or t < Q.T_REVEAL:
        head, ap = L1, (t / 0.6 if t < Q.T_REVEAL else (t - Q.T_LOOP) / 0.5)
    else:
        head, ap = L2, (t - Q.T_REVEAL) / 0.6
    C.draw_band(im, ImageDraw.Draw(im), head, sub, credit, ap, brand=Q.BRAND)
    return im


def spec(day, biome):
    """その日のきょうの一羽 → 動画の題目。アプリと同じ鳥。"""
    birds = DB.load("birds")
    eligible = set(DB.eligible_ids())
    qz = DB.quiz(day, biome, birds, DB.load("biomes"), DB.load("season_offset"), eligible)
    if qz is None:
        return None
    a = qz["answer"]
    # 2択の外れは、4択のうちちびドットがある最初の鳥(いまは全種にある)。
    # 1羽も無い日は2択が組めないので、決めごと(アプリの4択から選ぶ)を曲げず「候補なし」。
    drawn = set(DB.chibi_ids())
    decoy = next((c for c in qz["choices"] if c != a and c in drawn), None)
    if decoy is None:
        return None
    name = lambda b: birds[b].get("name") or b
    return {
        "answer": (a, name(a)),
        "decoy": (decoy, name(decoy)),
        "pool": "app",
        # 答えの側は日ごとに替える(いつも同じ側だと当てっこにならない)。
        "a_slot": qz["dayIndex"] % 2,
        "out": f"daily_{day.isoformat()}_{a}_15s_1080x1920.mp4",
    }


def build_day(day, biome, frame=None):
    q = spec(day, biome)
    if q is None:
        print(f"{day} 候補なし")
        return
    a_id = q["answer"][0]
    q["photo"] = video_photo(a_id)
    q["recordist"] = _recordist(a_id)
    print(f"  写真: {'あり(video_ok)' if q['photo'] else 'なし(ちびドットと録音者だけ)'}")
    credit = _credit(a_id)
    likes = _likes_ja(a_id)
    src = os.path.join(Q.ROOT, "toris_app", "assets", "birds", f"{a_id}.mp3")
    onset, seg = Q._segment(src)
    at_play, at_loop = Q.placements(seg)
    env = Q.envelope_track(src, onset, seg, at_play, at_loop)
    os.makedirs(OUT, exist_ok=True)
    if frame is not None:
        im = render(frame, credit, q, likes, env)
        F.draw_cta(im, frame)
        p = os.path.join(OUT, f"_check_{day.isoformat()}_{frame:.1f}.png")
        im.convert("RGB").save(p)
        print("  ", os.path.relpath(p, Q.ROOT))
        return
    # 本体は build_quiz15.build と同じ手順(`_run_build`)。絵と音の取り方だけ差し替える。
    # build() そのものは a_slot を q01〜q03 の表から引くので使わない。
    orig_render, orig_audio, orig_out = Q.render, Q.audio_for, Q.OUT_DIR
    try:
        Q.render = lambda t, cr, qq, fact, ev: render(t, credit, qq, likes, ev)
        Q.audio_for = lambda qq: ([src], credit)
        Q.OUT_DIR = OUT
        _run_build(f"d{day.isoformat()}", q)
    finally:
        Q.render, Q.audio_for, Q.OUT_DIR = orig_render, orig_audio, orig_out


def _run_build(key, q):
    """`build_quiz15.build` の中身(a_slot を表から引く1行を除く)。"""
    import subprocess
    import imageio_ffmpeg
    used, credit = Q.audio_for(q)
    out = os.path.join(Q.OUT_DIR, q["out"])
    tmp = os.path.join(TMP, f"_daily_{key}")
    os.makedirs(tmp, exist_ok=True)
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    silent = os.path.join(tmp, "silent.mp4")
    src = used[0]
    onset, seg = Q._segment(src)
    at_play, at_loop = Q.placements(seg)
    env = Q.envelope_track(src, onset, seg, at_play, at_loop)
    for f in range(int(Q.DUR * Q.FPS)):
        im = Q.render(f / Q.FPS, credit, q, None, env)
        F.draw_cta(im, f / Q.FPS)
        im.convert("RGB").save(os.path.join(tmp, f"f{f:04d}.png"))
    r = subprocess.run([ff, "-y", "-framerate", str(Q.FPS), "-i", os.path.join(tmp, "f%04d.png"),
                        "-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p", silent],
                       capture_output=True, text=True, errors="replace")
    if r.returncode:
        print(r.stderr[-800:])
        raise SystemExit(f"{key}: 連番の書き出しに失敗")
    times = at_play + at_loop
    parts, tags, ain = [], [], []
    for i, at in enumerate(times):
        ain += ["-i", src]
        parts.append(f"[{i+1}:a]atrim=start={onset:.3f}:end={onset+seg:.3f},"
                     f"asetpts=PTS-STARTPTS,adelay={int(at*1000)}|{int(at*1000)}[s{i}]")
        tags.append(f"[s{i}]")
    n = len(times)
    ain += ["-i", Q.AMBIENCE]
    parts.append(f"[{n+1}:a]atrim=0:{Q.DUR},asetpts=PTS-STARTPTS,volume={Q.AMB_VOL}[amb]")
    tags.append("[amb]")
    core = (";".join(parts) + ";" + "".join(tags)
            + f"amix=inputs={n + 1}:duration=longest:normalize=0,")
    measured = F._measure(ff, silent, ain, core)
    mix_f = core + F._loudnorm(measured) + ","
    mix_f += f"afade=t=in:st=0:d=0.25,afade=t=out:st={Q.DUR-0.4}:d=0.4[aout]"
    r = subprocess.run([ff, "-y", "-i", silent] + ain +
                       ["-filter_complex", mix_f, "-map", "0:v", "-map", "[aout]",
                        "-c:v", "copy", "-c:a", "aac", "-b:a", "128k", "-t", str(Q.DUR),
                        "-movflags", "+faststart", out],
                       capture_output=True, text=True, errors="replace")
    if r.returncode:
        print(r.stderr[-800:])
        raise SystemExit(f"{key}: 音の合成に失敗")
    print(f"  {os.path.relpath(out, Q.ROOT)}  {os.path.getsize(out)//1024} KB")
    print(f"  答え = {q['answer'][1]} / 外れ = {q['decoy'][1]}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    args = [a for a in sys.argv[1:]]
    frame = None
    if "--frame" in args:
        i = args.index("--frame")
        frame = float(args[i + 1])
        del args[i:i + 2]
    if "--out" in args:
        # 試しに書き出すとき(予約用の素材/daily/ を汚さない)。中間のコマもそこへ。
        i = args.index("--out")
        OUT = TMP = os.path.abspath(args[i + 1])
        del args[i:i + 2]
    elif CHIBI_ON_PLAY is None:
        # 仕様 §9 Q7: ちびドットの入った版が Play に出るまで、予約用には作らない。
        raise SystemExit(
            "ちびドットの入った版がまだ Play に出ていないので、予約用の daily/ には書き出さない"
            "(仕様 §9 Q7・背骨5)。試しは --out <一時フォルダ>。"
            "Play に出たら build_daily15.py の CHIBI_ON_PLAY にその版を書く")
    start = date.fromisoformat(args[0]) if args else date.today() + timedelta(days=1)
    days = int(args[1]) if len(args) > 1 else 7
    biome = args[2] if len(args) > 2 else "kyoto"
    for i in range(days):
        d = start + timedelta(days=i)
        print(f"[{d}]")
        build_day(d, biome, frame=frame)
