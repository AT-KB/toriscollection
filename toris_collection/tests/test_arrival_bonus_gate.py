"""
test_arrival_bonus_gate.py - 加点(餌台・今日の道具)を足してよい鳥の決まり(2026-12-03)

実行: python3 toris_collection/tests/test_arrival_bonus_gate.py
依存なし(pytest 不要、stdlib のみ)。

## なぜ
加点は到来確率に**足す**ので、元の確率が 0 の鳥(ほかの土地の鳥・その庭/季節に食べ物が無い鳥)も
来られるようになっていた。2026-12-02 にシャーロットへ最初から開放型の餌台を置いてから、
京都の植物を食べる鳥がシャーロットの庭に来ていた(原則4)。

確認すること:
  1. `engine.arrival_bonus_applies`: その土地の鳥で、加点前の確率が 0 より大きいときだけ真。
  2. `run_turn` に「全員に +1.0」の加点を渡しても、シャーロットで京都の鳥は1000回まわして1度も来ない。
  3. 食べ物の無い鳥(加点前の確率 0。季節で食べ物が無いときも同じ)は、加点があっても来ない。
  4. 蜜だけの鳥(ルビーノドハチドリ)は、種の餌台の加点・シードの継ぎ足しの対象にならない。
     ネクター給餌器(ハチドリ用)の対象からは外れない。
"""
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

import data  # noqa: E402
import engine  # noqa: E402
import feeder_chain as fc  # noqa: E402
import garden_items as gi  # noqa: E402

KYOTO = {b for b, v in data.BIRDS.items() if "kyoto" in v["biome_pref"]}
CHARLOTTE_PLANTS = ["sunflower", "pokeweed", "red_cedar", "dogwood"]


def test_gate_land_and_base_probability():
    jay = data.BIRDS["blue_jay"]
    tit = data.BIRDS["shijukara"]
    assert engine.arrival_bonus_applies(jay, "charlotte", 0.2) is True
    assert engine.arrival_bonus_applies(jay, "charlotte", 0.0) is False   # 加点前が 0
    assert engine.arrival_bonus_applies(jay, "charlotte", -0.1) is False
    assert engine.arrival_bonus_applies(jay, "kyoto", 0.2) is False       # ほかの土地
    assert engine.arrival_bonus_applies(tit, "charlotte", 0.9) is False   # 京都の鳥
    assert engine.arrival_bonus_applies({}, "kyoto", 1.0) is False
    assert engine.arrival_bonus_applies(None, "kyoto", 1.0) is False


def test_kyoto_birds_never_arrive_in_charlotte_with_bonus():
    """全員に +1.0 を足す加点でも、シャーロットに京都の鳥は来ない(1000回)。"""
    seen = set()
    for seed in range(1000):
        rng = random.Random(seed)
        r = engine.run_turn(CHARLOTTE_PLANTS, "charlotte", 5, set(), rng,
                            arrival_bonus_fn=lambda bid: 1.0)
        seen.update(r["arrivals"])
    assert not (seen & KYOTO), sorted(seen & KYOTO)
    assert seen, "シャーロットの鳥は来ているはず(試験が空回りしていない)"


def test_bird_without_food_never_arrives_with_bonus():
    """加点前の確率が 0 の鳥(この庭に食べ物が無い)は、加点があっても来ない。

    いまのデータでは、気温の当てはまり(temperature_fit)は 0 にならないので、
    季節で確率が 0 になるのは「その月に食べ物が無い」ときだけ。ここでは
    食べ物の無い庭で同じことを見る(ハチドリの植物を1つも植えていない庭)。"""
    G, _ = engine.build_network(["sunflower"], "charlotte", 7)
    base = engine.calculate_arrival_probability("ruby_throated_hummingbird", G, "charlotte", 7)
    assert base["probability"] == 0.0
    for seed in range(1000):
        r = engine.run_turn(["sunflower"], "charlotte", 7, set(), random.Random(seed),
                            arrival_bonus_fn=lambda bid: 1.0)
        assert "ruby_throated_hummingbird" not in r["arrivals"]


def test_nectar_only_bird_gets_no_seed_feeder_bonus():
    hb = data.BIRDS["ruby_throated_hummingbird"]
    assert hb.get("nectar_only") is True
    assert fc.feeder_arrival_bonus(["feeder_open"], hb) == 0.0
    assert fc.feeder_arrival_bonus(["feeder_cage"], hb) == 0.0
    # 同じ警戒心・種を食べる鳥なら加点がある(印だけで分かれていること)
    seedy = {"eats_plants": ["sunflower"], "wariness": hb["wariness"]}
    assert fc.feeder_arrival_bonus(["feeder_cage"], seedy) > 0.0
    # シードの継ぎ足し(今日の道具)の対象にもならない。ネクター給餌器の対象からは外れない。
    assert "ruby_throated_hummingbird" not in gi.target_bird_ids("feeder", "charlotte", data.BIRDS)
    assert gi.target_bird_ids("hummingbird_feeder", "charlotte", data.BIRDS) == {
        "ruby_throated_hummingbird"}


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_") and callable(fn):
            fn()
    print("OK: 加点の決まりのテストがすべてパスしました。")
