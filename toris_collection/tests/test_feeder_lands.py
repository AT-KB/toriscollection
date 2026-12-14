"""
test_feeder_lands.py - 京都にも開放型の餌台を置く(CEO 2026-12-13「京都にも同じフィーダー置いていいよ」)。

受け入れ基準(開発部、2026-12-13):
  1. ハイイロリスとクーパーハイタカは**シャーロットにしかいない**(feeder_chain.CHAIN_LANDS が唯一の正)。
     京都の開放型の餌台には、リスもタカも来ない(原則4「生態に誠実」)。
  2. **土地を渡さない呼び出しは今までと1ビットも変わらない**。シャーロットを渡しても変わらない。
  3. リスがいない土地(京都)では、リス返しを選べない。シードの継ぎ足しは、京都でも餌台があれば選べる。
  4. 京都の種・実を食べる鳥に、開放型の餌台の加点が効く(足してよいかは engine.arrival_bonus_applies)。

実行: python3 toris_collection/tests/test_feeder_lands.py(pytest でも回る)。
"""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

import data  # noqa: E402
import engine  # noqa: E402
import feeder_chain as fc  # noqa: E402
import garden_items as gi  # noqa: E402

BIRDS = data.BIRDS

_FEEDER_SETS = [[], ["feeder_open"], ["feeder_cage"], ["feeder_open", "feeder_cage"],
                ["nonexistent_feeder"]]
_PLANT_SETS = [[], ["sunflower"], ["white_oak"], ["sunflower", "white_oak"],
               ["sakura"], ["kaki", "kunugi"]]


def _cases():
    for f in _FEEDER_SETS:
        for p in _PLANT_SETS:
            for baffled in (False, True):
                yield f, p, baffled


def test_chain_lands_covers_every_animal_and_raptor():
    # 1か所で持つ: 連鎖に出てくる動物・猛禽は、みな CHAIN_LANDS に土地がある。
    assert set(fc.CHAIN_LANDS) == set(fc.ANIMALS) | set(fc.RAPTORS)
    # 土地は実在の土地だけ。リスとタカはシャーロットだけ。
    for cid, lands in fc.CHAIN_LANDS.items():
        assert set(lands) <= set(data.BIOMES), cid
    assert fc.CHAIN_LANDS["gray_squirrel"] == ["charlotte"]
    assert fc.CHAIN_LANDS["cooper_hawk"] == ["charlotte"]


def test_kyoto_open_feeder_draws_no_squirrel_and_no_hawk():
    # 京都の餌台・植物・リス返しのどの組み合わせでも、リスもタカも来ない。
    for f, p, baffled in _cases():
        r = fc.resolve(f, p, baffled, biome_id="kyoto")
        assert r == {"animals": [], "raptors": []}, (f, p, baffled, r)
        assert fc.animals_present(f, p, baffled, biome_id="kyoto") == []
    # 獲物を渡されても、京都にタカは来ない(タカそのものが京都にいない)。
    assert fc.raptors_present(["gray_squirrel"], biome_id="kyoto") == []
    # 京都に開放型の餌台があっても、警戒心の高い鳥は抑えられない。
    raptors = fc.resolve(["feeder_open"], [], biome_id="kyoto")["raptors"]
    assert fc.wary_arrival_multiplier(1.0, raptors) == 1.0


def test_charlotte_and_no_land_are_unchanged():
    # シャーロットを渡しても、土地を渡さなくても、今までと同じ。
    for f, p, baffled in _cases():
        old = fc.resolve(f, p, baffled)
        assert fc.resolve(f, p, baffled, biome_id="charlotte") == old, (f, p, baffled)
        assert fc.resolve(f, p, baffled, biome_id=None) == old
    # 今までの答えそのもの(手で書いた期待値。test_feeder_chain.py と同じ)。
    assert fc.resolve(["feeder_open"], []) == {
        "animals": ["gray_squirrel"], "raptors": ["cooper_hawk"]}
    assert fc.resolve(["feeder_open"], [], biome_id="charlotte") == {
        "animals": ["gray_squirrel"], "raptors": ["cooper_hawk"]}
    assert fc.raptors_present(["gray_squirrel"]) == ["cooper_hawk"]
    assert fc.raptors_present(["gray_squirrel"], biome_id="charlotte") == ["cooper_hawk"]


def test_unknown_land_has_no_chain_animals():
    # CHAIN_LANDS に無い土地には、どの動物・猛禽もいない(書き忘れを「どこにでもいる」にしない)。
    r = fc.resolve(["feeder_open"], ["white_oak"], biome_id="nowhere")
    assert r == {"animals": [], "raptors": []}


def test_squirrel_baffle_is_not_offered_in_kyoto():
    # リスがいない土地では、リス返しは選べない(餌台を見る呼び出しも、見ない呼び出しも)。
    for feeders in (None, [], ["feeder_open"], ["feeder_cage"]):
        assert gi.is_available("squirrel_baffle", "kyoto", BIRDS, feeders) is False, feeders
    # シャーロットは今までどおり(開放型があれば選べる)。
    assert gi.is_available("squirrel_baffle", "charlotte", BIRDS, ["feeder_open"]) is True
    assert gi.is_available("squirrel_baffle", "charlotte", BIRDS) is True
    assert gi.is_available("squirrel_baffle", "charlotte", BIRDS, []) is False
    # 出す3種のうち、京都の開放型の庭で選べるのは継ぎ足しと水浴び場。
    kyoto = [i for i in gi.ITEM_OFFERED
             if gi.is_available(i, "kyoto", BIRDS, ["feeder_open"])]
    assert kyoto == ["feeder", "bird_bath"]
    charlotte = [i for i in gi.ITEM_OFFERED
                 if gi.is_available(i, "charlotte", BIRDS, ["feeder_open"])]
    assert charlotte == ["feeder", "squirrel_baffle", "bird_bath"]


def test_seed_top_up_is_available_in_kyoto_with_a_feeder():
    # 継ぎ足す先(京都の開放型の餌台)があるので、シードの継ぎ足しは京都でも選べる。
    assert gi.is_available("feeder", "kyoto", BIRDS, ["feeder_open"]) is True
    # 餌台が無ければ選べない(今までどおり)。
    assert gi.is_available("feeder", "kyoto", BIRDS, []) is False


def test_open_feeder_bonus_reaches_kyoto_seed_and_fruit_eaters():
    kyoto = {b: v for b, v in BIRDS.items() if "kyoto" in (v.get("biome_pref") or [])}
    eaters = {b for b, v in kyoto.items()
              if v.get("eats_plants") and v.get("nectar_only") is not True}
    assert eaters, "京都に種・実を食べる鳥がいない(試験が空回り)"
    for b in eaters:
        v = kyoto[b]
        w = v.get("wariness")
        w = 0.5 if w is None else w
        want = fc.FEEDERS["feeder_open"]["bonus_max"] * max(
            0.0, (1.0 - w) - fc._LEAN_FLOOR)
        assert abs(fc.feeder_arrival_bonus(["feeder_open"], v) - want) < 1e-12, b
        # 京都の鳥なので、加点前の確率が 0 より大きければ足してよい。
        assert engine.arrival_bonus_applies(v, "kyoto", 0.05) is True, b
        # シャーロットの庭には足さない(その土地の鳥ではない)。
        assert engine.arrival_bonus_applies(v, "charlotte", 0.05) is False, b
    # 餌台を最初に選ぶ6種には、開放型の加点がある(警戒心が低いほど大きい)。
    for b in ("shijukara", "yamagara", "kawarahiwa", "ikaru", "shime", "kakesu"):
        assert b in eaters, b
        assert fc.feeder_arrival_bonus(["feeder_open"], kyoto[b]) > 0.0, b
    # 虫だけを食べる鳥には効かない(今までどおり)。
    for b in ("uguisu", "kawasemi", "enaga"):
        assert fc.feeder_arrival_bonus(["feeder_open"], kyoto[b]) == 0.0, b


def _run():
    tests = [v for k, v in sorted(globals().items()) if k.startswith("test_")]
    for t in tests:
        t()
        print(f"  PASS  {t.__name__}")
    print(f"\n{len(tests)}/{len(tests)} passed")


if __name__ == "__main__":
    _run()
