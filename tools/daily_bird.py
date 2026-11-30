"""きょうの一羽(戦略 統合版 P1、CEO 2026-11-19)。**アプリと同じ鳥を選ぶ。**

アプリ(`toris_core/lib/src/daily_bird.dart`)と1ビットも違わないように書く。
毎朝の投稿動画(`tools/video_build/build_daily15.py`)は、ここで選んだ鳥で作る。
だから、見た人がアプリを開くと**同じ鳥**が待っている。

決まりごと(Dart と同じ):
  - 答えは、その土地の鳥で、**ちびドット・写真・録音の3つがそろい**、その月の適温の幅に
    入る鳥(fit > 0.5)。大きい絵の有無は問わない(2026-11-29「庭の見た目」§9 Q1)。
    材料は `eligible_ids()` の3つだけ(アプリの `dailyEligible` と同じ)
  - いちばん長く出ていない鳥を選ぶ(候補を1巡するまで同じ鳥は出ない)
  - 選択肢は、答え + 同じ土地の鳥から3つ
  - 乱数は自前の線形合同法(言語の乱数は使わない)

    py -3 tools/daily_bird.py                 # きょうから7日分(京都)
    py -3 tools/daily_bird.py 2026-11-20 14 charlotte
    py -3 tools/daily_bird.py --fixture       # Dart の突き合わせ用を書く
"""
import json
import os
import sys
from datetime import date, timedelta

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DATA = os.path.join(ROOT, "toris_app", "assets", "data")
# 答えになれる鳥の材料(§9-2「Python と Dart が同じ材料から同じ候補を作る」)。
CHIBI = os.path.join(ROOT, "toris_app", "assets", "sprites", "chibi")
PHOTO_CREDITS = os.path.join(DATA, "photo_credits.json")
REC_CREDITS = os.path.join(ROOT, "toris_app", "assets", "birds", "_credits.json")
FIXTURE = os.path.join(ROOT, "toris_core", "test", "fixtures", "daily_bird.json")

EPOCH = date(2026, 1, 1)
FIT_MIN = 0.5  # これより**大きい**(幅の端ちょうどは外す)
M = 0x80000000


def load(name):
    with open(os.path.join(DATA, name + ".json"), encoding="utf-8") as f:
        return json.load(f)


def _text(v):
    """Dart の `'${v ?? ''}'.trim()` と同じ読み方(null は空)。"""
    return "" if v is None else str(v).strip()


def chibi_ids():
    """ちびドットがある鳥(`tools/chibi_sprites.py` が書いた `assets/sprites/chibi/{id}.png`)。"""
    return sorted(f[:-4] for f in os.listdir(CHIBI) if f.endswith(".png"))


def photo_ids():
    """本物の写真がある鳥。**撮影者・ライセンス・出典の3つがそろう写真だけ**
    (アプリの `parsePhotoCredits` と同じ。クレジットを出せない写真は出さない)。"""
    with open(PHOTO_CREDITS, encoding="utf-8") as f:
        m = json.load(f)
    return sorted(k for k, v in m.items() if isinstance(v, dict)
                  and all(_text(v.get(x)) for x in ("author", "license", "file_page_url")))


def recording_ids():
    """録音がある鳥。**録音者が空でない録音だけ**(アプリの `parseBirdCredits` と同じ)。"""
    with open(REC_CREDITS, encoding="utf-8") as f:
        lst = json.load(f)
    return sorted({_text(e.get("id")) for e in lst
                   if isinstance(e, dict) and _text(e.get("id")) and _text(e.get("recordist"))})


def eligible_ids():
    """答えになれる鳥: **ちびドット・写真・録音の3つがそろう鳥**(土地と季節は問わない)。

    答え合わせは「ちびドット+本物の写真」、問いは本物の録音なので、どれかが欠ける鳥は
    出せない。**大きい絵(`_detail.png`)は見ない**(Q1)。アプリの `dailyEligible` と同じ。
    """
    return sorted(set(chibi_ids()) & set(photo_ids()) & set(recording_ids()))


def day_index(d):
    return (d - EPOCH).days


def dhash(s):
    h = 0
    for c in s:
        h = (h * 31 + ord(c)) % M
    return h


class Rng:
    def __init__(self, seed):
        self.s = seed % M

    def next_int(self, n):
        self.s = (self.s * 1103515245 + 12345) % M
        return self.s % n

    def shuffled(self, xs):
        a = list(xs)
        for i in range(len(a) - 1, 0, -1):
            j = self.next_int(i + 1)
            a[i], a[j] = a[j], a[i]
        return a


def current_temperature(biome_id, month, biomes, offsets):
    b = biomes[biome_id]
    m = ((month - 1 + 6) % 12) + 1 if b.get("hemisphere", "north") == "south" else month
    return float(b.get("temp_mean", 0.0)) + float(offsets.get(str(m), 0.0))


def temperature_fit(temp, rng):
    if not rng or len(rng) < 2:
        return 0.0
    lo, hi = float(rng[0]), float(rng[1])
    center = (lo + hi) / 2
    half = (hi - lo) / 2
    if half <= 0:
        return 0.0
    distance = abs(temp - center)
    if distance <= half:
        return 1.0 - 0.5 * (distance / half)
    return max(0.0, 0.5 * (0.9 ** (distance - half)))


def land_birds(biome_id, birds):
    return sorted(k for k, v in birds.items() if biome_id in v.get("biome_pref", []))


def pool(biome_id, month, birds, biomes, offsets, eligible):
    t = current_temperature(biome_id, month, biomes, offsets)
    return [b for b in land_birds(biome_id, birds)
            if b in eligible and temperature_fit(t, birds[b].get("temp_fit")) > FIT_MIN]




def answer_for(d_index, biome_id, birds, biomes, offsets, eligible):
    """その日の答え。**いちばん長く出ていない鳥**を選ぶ(起点の日から順に数える)。

    まだ一度も出ていない鳥 → 最後に出た日が古い鳥、の順。同じなら、その日の並びで先の鳥。
    月が変わって候補が変わっても、間が詰まらない。
    """
    last = {}
    ans = None
    for i in range(d_index + 1):
        day = EPOCH + timedelta(days=i)
        p = pool(biome_id, day.month, birds, biomes, offsets, eligible)
        if not p:
            ans = None
            continue
        order = Rng(dhash(f"{biome_id}|{i}")).shuffled(p)
        ans = min(order, key=lambda b: (last.get(b, -1), order.index(b)))
        last[ans] = i
    return ans


def quiz(day, biome_id, birds, biomes, offsets, eligible):
    d = day_index(day)
    answer = answer_for(d, biome_id, birds, biomes, offsets, eligible)
    if answer is None:
        return None
    rng = Rng(dhash(f"{biome_id}|{d}|c"))
    others = rng.shuffled([b for b in land_birds(biome_id, birds) if b != answer])
    choices = rng.shuffled(others[:3] + [answer])
    return {"day": day.isoformat(), "dayIndex": d, "biome": biome_id,
            "answer": answer, "choices": choices}


def schedule(start, days, biome_id):
    birds, biomes, offsets = load("birds"), load("biomes"), load("season_offset")
    eligible = set(eligible_ids())
    return [quiz(start + timedelta(days=i), biome_id, birds, biomes, offsets, eligible)
            for i in range(days)]


def write_fixture():
    """Dart の突き合わせ用。**材料(3つ)と、そこから作った候補**も書く
    (Dart が同じ材料から同じ候補を作るか = `dailyEligible` を見るため)。"""
    materials = {"chibi": chibi_ids(), "photos": photo_ids(), "recordings": recording_ids()}
    eligible = eligible_ids()
    cases = []
    for biome in ("kyoto", "charlotte"):
        # 1年と少し。月の変わり目・巡の変わり目・年の変わり目を含む。
        cases += [q for q in schedule(date(2026, 1, 1), 400, biome) if q]
    with open(FIXTURE, "w", encoding="utf-8") as f:
        json.dump({"materials": materials, "eligible": eligible, "cases": cases},
                  f, ensure_ascii=False, indent=0)
    print(f"wrote {os.path.relpath(FIXTURE, ROOT)}  {len(cases)} 件(候補 {len(eligible)} 種)")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    a = sys.argv[1:]
    if "--fixture" in a:
        write_fixture()
        raise SystemExit
    start = date.fromisoformat(a[0]) if a else date.today()
    days = int(a[1]) if len(a) > 1 else 7
    biome = a[2] if len(a) > 2 else "kyoto"
    birds = load("birds")
    for q in schedule(start, days, biome):
        if not q:
            print("候補なし")
            continue
        name = lambda b: birds[b].get("name") or b
        print(q["day"], name(q["answer"]), " / ", "・".join(name(c) for c in q["choices"]))
