"""きょうの一羽の15秒(日本語)。**アプリの「きょうの一羽」と同じ鳥**で、毎朝の投稿にする。

CEO 2026-11-19「今日の1羽はOK」(戦略 統合版 P1)。
鳥は `tools/daily_bird.py`(アプリと1ビットも違わない選び方)で決める。
見た人がアプリを開くと、同じ鳥の当てっこが待っている。

作りは 8月の `build_quiz15.py`(ループする当てっこ)をそのまま使い、
**字幕を日本語に、答え合わせの一言を日本語に**しただけ。理由はそちらの冒頭に書いてある
(ループさせる / 「コメントして」と書かない / 冒頭0秒から鳴らす / CTA は常設の札)。

## 決めごと
- 2択の外れは、アプリの4択のうち**答え以外で絵がある最初の鳥**(同じ土地の鳥)。
- 録音はアプリ同梱のもの。**11/16 の CEO 確認で全部の鳥を動画に使ってよい**ことになっている。
  クレジットの行に、録音者・XC番号・**ライセンス名**を必ず出す(BY は表示が条件)。
- 1日1本。ファイル名に日付と鳥を入れる(予約投稿で取り違えない)。

実行:
    py -3 tools/video_build/build_daily15.py                 # あすから7日分(京都)
    py -3 tools/video_build/build_daily15.py 2026-11-20 7    # 日付から7日分
    py -3 tools/video_build/build_daily15.py 2026-11-20 1 kyoto --frame 9.0  # 1コマだけ確かめる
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

L1 = "この声は、どっち?"
L2 = "きょうの一羽"
OUT = os.path.join(F.OUT_DIR, "daily")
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
    """`build_quiz15.render` と同じ絵。帯の言葉だけ日本語。"""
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
        Q._option(im, t if not looping else Q.T_OPTIONS + 0.9, i, bid, nm, state)
    if revealed:
        k = Q.ease((t - Q.T_REVEAL - 0.3) / 0.9)
        if int(Q.W * 0.42 * k) >= 2:
            side = int(Q.W * 0.42 * k)
            sp = Image.open(os.path.join(F.SPRITES, f"{a_id}_detail.png")).convert("RGBA")
            sp = sp.resize((side, int(side * sp.size[1] / sp.size[0])), Image.LANCZOS)
            if k < 1.0:
                sp.putalpha(sp.getchannel("A").point(lambda v: int(v * k)))
            im.alpha_composite(sp, ((Q.W - sp.size[0]) // 2, int(Q.H * 0.640) - sp.size[1] // 2))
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
    art = set(DB.art_ids())
    qz = DB.quiz(day, biome, birds, DB.load("biomes"), DB.load("season_offset"), art)
    if qz is None:
        return None
    a = qz["answer"]
    decoy = next(c for c in qz["choices"] if c != a and c in art)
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
    tmp = os.path.join(HERE, f"_daily_{key}")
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
    start = date.fromisoformat(args[0]) if args else date.today() + timedelta(days=1)
    days = int(args[1]) if len(args) > 1 else 7
    biome = args[2] if len(args) > 2 else "kyoto"
    for i in range(days):
        d = start + timedelta(days=i)
        print(f"[{d}]")
        build_day(d, biome, frame=frame)
