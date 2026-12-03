"""種データを JSON に書き出して Flutter 版に渡す。

移行の方針: **判断のロジックは Dart に写すが、データは写さない**。
`data.py` のシードをそのまま JSON にして持っていく。ここを手で書き直すと、
写し間違いが静かに紛れ込む(37種 × 12項目)。

出力: `toris_app/assets/data/birds.json`

    py -3 tools/export_data.py
"""
import json
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "toris_collection"))

import data  # noqa: E402

OUT_DIR = os.path.join(os.path.dirname(__file__), "..",
                       "toris_app", "assets", "data")
OUT = os.path.join(OUT_DIR, "birds.json")

# 差分テストが読む場所。**アセットと同じものを置く。**
# 別管理にしていたら predators.json だけ入っておらず、図鑑のテストが書けなかった
# (2026-08-16 の監査で発覚)。片方だけ更新されるとテストが古いデータを見て
# 「一致している」と嘘をつくので、書き出しは必ず両方へ。
FIXTURE_DIR = os.path.join(os.path.dirname(__file__), "..",
                           "toris_core", "test", "fixtures")

# Flutter 版で使う項目だけ。
# ⚠️ **日本語の説明文(`description`)も運ぶ**(CEO 2026-10-19「日本語に
# 切り替えってできない?」→「やれ」)。37種すべてに和文があるので、
# でっち上げて訳す必要がない(原則4「生態に誠実」)。
# 日本語の**名前**(`name`)も運ぶ(CEO 2026-11-03「全部実装するまで変更申請はしない」)。
# 和名は data.py に全種そろっているので、こちらで訳を起こさない。
# `nectar_only`(2026-12-03): 植物の組がみな蜜の鳥(いまはルビーノドハチドリだけ)。
# 種の餌台の加点から外すために運ぶ。持っている鳥だけに入る(無い鳥はキーごと無い)。
FIELDS = ("name", "scientific", "english", "description_en", "description", "color",
          "eats_plants", "eats_insects", "temp_fit", "biome_pref",
          "rarity", "wariness", "nectar_only")


def _write_both(name: str, obj) -> None:
    """アセットと差分テストの両方に、同じ中身を書く。"""
    text = json.dumps(obj, ensure_ascii=False, indent=1, sort_keys=True)
    for d in (OUT_DIR, FIXTURE_DIR):
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, name), "w", encoding="utf-8") as f:
            f.write(text)


def _dump(name: str, obj) -> None:
    _write_both(name, obj)
    print(f"  {name}: {len(obj)}件")


def _plain(d: dict, fields: tuple) -> dict:
    """タプル(temp_fit 等)は JSON にすると配列になる。そのまま運ぶ。"""
    return {k: {f: v[f] for f in fields if f in v} for k, v in d.items()}


def main() -> None:
    birds = data.BIRDS
    items = birds.items() if isinstance(birds, dict) else \
        ((b["id"], b) for b in birds)

    out = {}
    for bid, b in items:
        out[bid] = {k: b[k] for k in FIELDS if k in b}

    _write_both("birds.json", out)

    missing = {k for b in out.values() for k in FIELDS} - set(FIELDS)
    n_diet = sum(1 for b in out.values() if b.get("eats_insects") or b.get("eats_plants"))
    # 庭(植える→虫→鳥)に要るデータも一緒に運ぶ。
    # **判断のロジックは Dart に写すが、データは写さない**。
    _dump("plants.json", _plain(
        data.PLANTS, ("name", "english", "icon", "temp_fit", "biome", "scientific")))
    _dump("insects.json", _plain(
        data.INSECTS, ("name", "english", "temp_fit", "eats_plants", "scientific")))
    _dump("biomes.json", _plain(
        data.BIOMES, ("name", "name_en", "temp_mean", "hemisphere", "max_plants",
                      "description_en", "lat", "lon")))
    _dump("season_offset.json",
          {str(k): v for k, v in data.SEASON_TEMP_OFFSET.items()})

    # 図鑑の「こわいもの」。GloBI の実際の捕食記録(恣意的に足さない)。
    import predator_data
    _dump("predators.json", predator_data.PREDATORS)

    print(f"{len(out)}種 -> {os.path.abspath(OUT)}")
    print(f"  食べ物のデータがある種: {n_diet}")
    print(f"  温度域(temp_fit)がある種: {sum(1 for b in out.values() if b.get('temp_fit'))}")
    if missing:
        print("  !! 未知のキー:", missing)


if __name__ == "__main__":
    main()
