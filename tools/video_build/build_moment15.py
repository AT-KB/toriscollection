"""「出会えた瞬間」の15秒(日本語)。実機の録画に、その鳥の本物の録音を後乗せする。

CEO 2026-11-17「機能をもっとシンプルにして、コンセプトが強く出るように、
マーケ素材をとって、発する」。軸は「ドット絵の鳥が、本物の声で鳴く庭」。
その一場面 = **耳を澄ます → 鳥が枝を渡って近づく → 出会えたカード(大きい絵・
和名・学名・録音者)** を、そのまま 15秒にする。毎日1本、鳥だけ替えて出す前提。

## 決めごと

- 絵は `.dev` の実機録画(`_showcase_src/moment_N_dev.mp4`、git 管理外)のまま。
  撮り方: `.dev` で庭の見出しを長押し(18時間進む)→ 録画しながら「そっと見守る」(2.2.0 で名前が変わった)。
  同じ名前の `.json` に、カードが出た秒(`met_at`)と鳥の ID を書いておく。
- **音はカードに出た鳥の録音だけ。** 画面で鳴っている鳥なので作り話ではない
  (儀式では他の鳥も鳴くが、そこは足さない)。近づくにつれて大きくなり、
  カードが出た時点で一番大きい。ひと節を測って繰り返す(`build_quiz15._segment`)。
- 字幕は日本語(フォロワーが日本の人。CEO 2026-11-16)。
- Google Play の札は常設(`play_banner`)。最後に大きな札は出さない。
- `build_real15` の罠(可変フレームレート、`asplit`、loudnorm のサンプルレート)は
  同じ対処をしている。書き出したら、必ずコマと音量を見る。

実行:
    py -3 tools/video_build/build_moment15.py          # 素材ぜんぶ
    py -3 tools/video_build/build_moment15.py 4        # moment_4 だけ
"""
import glob
import json
import os
import re
import subprocess
import sys

import imageio_ffmpeg
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_concept15 import BAND, FPS, H, MUTED, PAPER, ROOT, W, ease  # noqa: E402
import build_feature15 as F  # noqa: E402
from build_quiz15 import _segment  # noqa: E402

DUR = 15.0
# カードが出るのは 15秒のうちこの秒。前の9秒で、鳥が近づいてくるのを見せる。
MET_IN_CLIP = 8.5
SRC_DIR = os.path.join(ROOT, "tools", "video_build", "_showcase_src")
OUT_DIR = os.path.join(ROOT, "marketing", "phase-1", "SNS部", "素材", "moment")
BIRDS = os.path.join(ROOT, "toris_app", "assets", "birds")

# 1080x2400 の録画の上端を落とし、帯の上に収まる高さだけ使う。
# ⚠️ 最初はステータスバーだけ(120px)落としていたが、それだとカードの
# 「録音: 〇〇」の行が Google Play の札の真下に来て隠れた。録音者はこの動画の
# 見せどころなので、見出し「庭」ごと落として全体を上に寄せる。
CROP_TOP = 300
BAND_H = int(H * 0.245)
VIDEO_H = H - BAND_H

JP_BOLD = "C:/Windows/Fonts/YuGothB.ttc"
JP_REG = "C:/Windows/Fonts/YuGothM.ttc"

# 2.2.0 でボタンの名前が「そっと見守る」になった(アプリと同じ言葉にする)。
LEAD = ("そっと見守ると、", "鳥がそばまで来てくれる。")


def bird_info(bird):
    birds = json.load(open(os.path.join(ROOT, "toris_app", "assets", "data",
                                        "birds.json"), encoding="utf-8"))
    creds = {r["id"]: r for r in json.load(
        open(os.path.join(BIRDS, "_credits.json"), encoding="utf-8"))}
    b, c = birds[bird], creds[bird]
    return {
        "name": b["name"],
        "mp3": os.path.join(BIRDS, f"{bird}.mp3"),
        "credit": f"録音: {c['recordist']} · xeno-canto XC{c['xc_id']}",
    }


def _font(path, size):
    return ImageFont.truetype(path, size)


def band_frames(info, tmp):
    """字幕の帯と Google Play の札だけを透明な板に描く。絵は実機のまま。"""
    after = (f"{info['name']}。", "本物の声で鳴いています。")
    top = H - BAND_H
    pad = int(W * 0.06)
    f_head = _font(JP_BOLD, int(W * 0.066))
    f_sub = _font(JP_REG, int(W * 0.040))
    f_small = _font(JP_REG, int(W * 0.024))
    for f in range(int(DUR * FPS)):
        t = f / FPS
        im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.rectangle([0, top, W, H], fill=BAND + (255,))
        head, sub = LEAD if t < MET_IN_CLIP else after
        k = ease(min(1.0, (t if t < MET_IN_CLIP else t - MET_IN_CLIP) / 0.6))
        dy = int((1 - k) * 24)
        d.text((pad, top + int(BAND_H * 0.14) + dy), head, font=f_head, fill=PAPER)
        d.text((pad, top + int(BAND_H * 0.47) + dy), sub, font=f_sub, fill=MUTED)
        d.text((pad, H - int(BAND_H * 0.17)), info["credit"], font=f_small,
               fill=MUTED)
        F.draw_cta(im, t)
        im.save(os.path.join(tmp, f"b{f:04d}.png"))


def audio_plan(info):
    """ひと節を繰り返す。近づくほど大きく、カードの瞬間に一番大きい。"""
    onset, seg = _segment(info["mp3"])
    plan, at = [], 0.3
    while at + min(seg, 1.0) < DUR:
        vol = 0.35 + 0.65 * min(1.0, at / MET_IN_CLIP)
        plan.append((at, vol))
        at += seg + 0.6
    return onset, seg, plan


def filters(first, onset, seg, plan):
    parts, tags = [], []
    for i, (at, vol) in enumerate(plan):
        ms = int(at * 1000)
        parts.append(f"[{first + i}:a]atrim={onset}:{onset + seg},asetpts=PTS-STARTPTS,"
                     f"afade=t=in:st=0:d=0.05,volume={vol:.2f},adelay={ms}|{ms}[s{i}]")
        tags.append(f"[s{i}]")
    return (";".join(parts) + ";" + "".join(tags)
            + f"amix=inputs={len(plan)}:duration=longest:normalize=0,")


def measure(ff, inputs, core):
    r = subprocess.run([ff, "-y"] + inputs + [
        "-filter_complex", core + F._loudnorm() + "[aout]",
        "-map", "[aout]", "-t", str(DUR), "-f", "null", "-"],
        capture_output=True, text=True, errors="replace")
    m = re.findall(r"\{[^{}]*input_i[^{}]*\}", r.stderr, re.S)
    if not m:
        print(r.stderr[-700:])
        raise SystemExit("音量の測定に失敗")
    return json.loads(m[-1])


def detect_met(ff, src, hint):
    """カードが出た秒を、**録画の絵から**測る。

    ⚠️ 撮るときに記録した `met_at` は、画面の読み取り(uiautomator)が遅いぶん
    **約3秒遅れていた**。そのまま使ったら、カードが出て3秒たってから字幕が
    切り替わった(2026-11-17)。カードが出ると後ろに暗い幕がかかるので、
    見出しの帯(明るい緑)の明るさが落ちた最初のコマを取る。
    """
    r = subprocess.run([ff, "-v", "quiet", "-ss", str(max(0.0, hint - 12)),
                        "-t", "14", "-i", src, "-vf",
                        "fps=10,crop=200:60:440:180,scale=1:1,format=gray",
                        "-f", "rawvideo", "-"], capture_output=True)
    lum = list(r.stdout)
    base = sum(lum[:5]) / 5
    for i, v in enumerate(lum):
        if v < base * 0.75:
            return max(0.0, hint - 12) + i / 10
    raise SystemExit(f"カードの出た瞬間が見つからない({src})")


def build(n):
    src = os.path.join(SRC_DIR, f"moment_{n}_dev.mp4")
    meta = json.load(open(src.replace(".mp4", ".json"), encoding="utf-8"))
    info = bird_info(meta["bird"])
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    met = detect_met(ff, src, meta["met_at"])
    ss = max(0.0, met - MET_IN_CLIP)
    tmp = os.path.join(os.path.dirname(__file__), f"_moment_{n}")
    os.makedirs(tmp, exist_ok=True)
    os.makedirs(OUT_DIR, exist_ok=True)
    band_frames(info, tmp)

    onset, seg, plan = audio_plan(info)
    vf = (f"[0:v]fps={FPS},crop={W}:{VIDEO_H}:0:{CROP_TOP},"
          f"pad={W}:{H}:0:0:color=0x182216[bg];[bg][1:v]overlay=0:0[v]")
    inputs = ["-ss", str(ss), "-t", str(DUR), "-i", src,
              "-framerate", str(FPS), "-i", os.path.join(tmp, "b%04d.png")]
    for _ in plan:
        inputs += ["-i", info["mp3"]]
    core = filters(2, onset, seg, plan)
    af = (core + F._loudnorm(measure(ff, inputs, core))
          + f",afade=t=in:st=0:d=0.3,afade=t=out:st={DUR - 0.5}:d=0.5[aout]")
    out = os.path.join(OUT_DIR, f"moment_{meta['bird']}_15s_1080x1920.mp4")
    r = subprocess.run([ff, "-y"] + inputs + [
        "-filter_complex", vf + ";" + af, "-map", "[v]", "-map", "[aout]",
        "-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p", "-r", str(FPS),
        "-c:a", "aac", "-b:a", "128k", "-t", str(DUR),
        "-movflags", "+faststart", out], capture_output=True, text=True,
        errors="replace")
    if r.returncode:
        print(r.stderr[-900:])
        raise SystemExit(f"{n}: 書き出しに失敗")
    print(f"  {os.path.relpath(out, ROOT)}  {os.path.getsize(out) // 1024} KB")
    print(f"  {info['name']} / {info['credit']} / ひと節 {seg:.1f}秒 × {len(plan)}"
          f" / カードは録画の {met:.1f}秒(記録は {meta['met_at']}秒)")


if __name__ == "__main__":
    have = sorted(int(re.search(r"moment_(\d+)_dev\.json", p).group(1))
                  for p in glob.glob(os.path.join(SRC_DIR, "moment_*_dev.json")))
    for n in [int(a) for a in sys.argv[1:]] or have:
        print(f"[moment_{n}]")
        build(n)
