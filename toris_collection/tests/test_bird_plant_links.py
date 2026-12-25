"""
test_bird_plant_links.py - 鳥と植物のつながりと出典の見張り(2026-12-03)

実行: python3 toris_collection/tests/test_bird_plant_links.py
依存なし(pytest 不要、stdlib のみ)。見張りの本体は `tools/bird_plant_links.py` の
`check()`(純粋な関数。監査 `tools/migration_audit.py` も同じものを呼ぶ)。

決まり: docs/team/proposals/2026-12-02_鳥と植物のつながり_直し方.md
確認すること:
  1. いまの data.py と出典ファイルが合格する(1対1・段階 C が0・植物を食べる鳥はみな1組以上)。
  2. **わざと壊すと落ちる**: 段階 C を入れる / 出典を消す / データだけ足す / 鳥の植物を全部外す /
     外した組を戻す / 違う土地の植物 / 根拠の無い段階 / 同じ記録の使い回しを増やす。
  3. 決めたとおりに直っている: C の14組と B の「jays」の1組が無い、差し替え12組がある、
     イカルなど食べ物が無くなりかけた鳥にも植物がある。
"""
import copy
import os
import sys

HERE = os.path.dirname(__file__)
sys.path.insert(0, os.path.join(HERE, ".."))
sys.path.insert(0, os.path.join(HERE, "..", "..", "tools"))

import bird_plant_links as bpl  # noqa: E402

BIRDS, PLANTS, DOC = bpl.load()

# 決まり §2 で外した組(文献でも見つからない C の14組 + B のうち種名の無い列挙の1組)
REMOVED = {
    ("aoji", "noibara"), ("ikaru", "nanten"), ("mejiro", "nanten"),
    ("shirohara", "kuwa"), ("shirohara", "nanten"),
    ("eastern_bluebird", "redbud"), ("ruby_throated_hummingbird", "magnolia"),
    ("song_sparrow", "pokeweed"), ("american_goldfinch", "dogwood"),
    ("american_robin", "redbud"), ("blue_jay", "loblolly"), ("blue_jay", "red_maple"),
    ("mourning_dove", "red_maple"), ("tufted_titmouse", "red_maple"),
    ("blue_jay", "magnolia"),
}
# 差し替え(調査の候補で段階 A、ゲームにある同じ土地の植物だけ)
REPLACED = {
    ("aoji", "kaki"), ("ikaru", "enoki"), ("mejiro", "murasaki_shikibu"),
    ("shirohara", "enoki"), ("shirohara", "noibara"),
    ("eastern_bluebird", "pokeweed"), ("ruby_throated_hummingbird", "buttonbush"),
    ("american_goldfinch", "sunflower"), ("american_robin", "red_cedar"),
    ("blue_jay", "sunflower"), ("mourning_dove", "pokeweed"), ("tufted_titmouse", "sunflower"),
}


def _problems(birds=None, plants=None, doc=None):
    return bpl.check(birds if birds is not None else BIRDS,
                     plants if plants is not None else PLANTS,
                     doc if doc is not None else DOC)


def _has(problems, needle):
    return any(needle in p for p in problems)


# ── 1. いまのデータは合格 ──

def test_current_data_passes():
    probs = _problems()
    assert probs == [], "\n".join(probs)


def test_counts_match_the_decision():
    grades = {}
    for ln in DOC["links"]:
        grades[ln["grade"]] = grades.get(ln["grade"], 0) + 1
    # 2026-12-26: アメリカハナノキに4種(段階 2)を足した(85 → 89。案 §11、CEO 承認)
    assert len(DOC["links"]) == 89
    assert grades == {"1": 24, "2": 31, "A": 34}, grades
    assert sum(1 for ln in DOC["links"] if ln.get("from_grade") == "B") == 2
    assert len(DOC["removed"]) == 15
    assert sum(1 for r in DOC["removed"] if r["grade"] == "C") == 14


# ── 2. わざと壊すと落ちる ──

def test_grade_c_link_is_caught():
    doc = copy.deepcopy(DOC)
    doc["links"][0]["grade"] = "C"
    probs = _problems(doc=doc)
    assert _has(probs, "段階 C"), probs


def test_grade_b_link_is_caught():
    doc = copy.deepcopy(DOC)
    doc["links"][0]["grade"] = "B"
    assert _has(_problems(doc=doc), "入れてよいのは 1 / 2 / A だけ")


def test_missing_source_is_caught():
    doc = copy.deepcopy(DOC)
    gone = doc["links"].pop(0)
    probs = _problems(doc=doc)
    assert _has(probs, f"{gone['bird']}|{gone['plant']}: data.py にあるのに出典が無い"), probs


def test_pair_added_only_to_data_is_caught():
    birds = copy.deepcopy(BIRDS)
    birds["blue_jay"]["eats_plants"].append("white_oak")
    assert _has(_problems(birds=birds), "blue_jay|white_oak: data.py にあるのに出典が無い")


def test_pair_removed_only_from_data_is_caught():
    birds = copy.deepcopy(BIRDS)
    birds["mejiro"]["eats_plants"].remove("murasaki_shikibu")
    assert _has(_problems(birds=birds), "mejiro|murasaki_shikibu: 出典はあるのに data.py に無い")


def test_duplicate_in_data_is_caught():
    birds = copy.deepcopy(BIRDS)
    birds["uso"]["eats_plants"].append("sakura")
    assert _has(_problems(birds=birds), "同じ植物が2回ある")


def test_plant_eater_left_without_food_is_caught():
    # イカルは虫を食べない。植物が無くなると庭に来られない(決まり §2-4 の例)。
    birds = copy.deepcopy(BIRDS)
    birds["ikaru"]["eats_plants"] = []
    doc = copy.deepcopy(DOC)
    doc["links"] = [ln for ln in doc["links"] if ln["bird"] != "ikaru"]
    probs = _problems(birds=birds, doc=doc)
    assert _has(probs, "ikaru: 植物を食べる鳥なのに、裏の取れた植物が1つも無い"), probs


def test_removed_pair_back_in_data_is_caught():
    birds = copy.deepcopy(BIRDS)
    birds["aoji"]["eats_plants"].append("noibara")
    doc = copy.deepcopy(DOC)
    doc["links"].append({"bird": "aoji", "plant": "noibara", "grade": "A", "relation": "eats",
                         "part": None, "checked": "2026-12-03",
                         "sources": [{"kind": "literature", "title": "x"}]})
    probs = _problems(birds=birds, doc=doc)
    assert _has(probs, "aoji|noibara: 外した組"), probs


def test_plant_from_other_land_is_caught():
    birds = copy.deepcopy(BIRDS)
    birds["mejiro"]["eats_plants"].append("dogwood")
    doc = copy.deepcopy(DOC)
    doc["links"].append({"bird": "mejiro", "plant": "dogwood", "grade": "A", "relation": "eats",
                         "part": "fruit", "checked": "2026-12-03",
                         "sources": [{"kind": "literature", "title": "x"}]})
    assert _has(_problems(birds=birds, doc=doc), "違う土地")


def test_grade_without_basis_is_caught():
    # 段階1 なのに、GloBI の種まで一致する記録(全件照合)が無い
    doc = copy.deepcopy(DOC)
    ln = next(x for x in doc["links"] if x["grade"] == "1")
    ln["sources"] = [{"kind": "literature", "title": "x"}]
    assert _has(_problems(doc=doc), "の根拠になる出典が無い")


def test_bad_part_and_date_are_caught():
    doc = copy.deepcopy(DOC)
    doc["links"][0]["part"] = "leaf"
    doc["links"][1]["checked"] = ""
    probs = _problems(doc=doc)
    assert _has(probs, "部位が") and _has(probs, "確かめた日が無い"), probs


def test_reuse_ratchet_is_caught():
    # 同じ鳥で、GloBI の根拠がそっくり同じ組(使い回し)が基準より多い。
    # 基準を1つ下げる = 使い回しが1組増えたのと同じ状態。
    doc = copy.deepcopy(DOC)
    doc["reuse_baseline"] = doc["reuse_baseline"] - 1
    assert _has(_problems(doc=doc), "同じ GloBI の記録を根拠にした組")


def test_nectar_only_flag_must_match_links():
    # 印を外す → 「みな蜜なのに付いていない」で落ちる
    birds = copy.deepcopy(BIRDS)
    birds["ruby_throated_hummingbird"].pop("nectar_only", None)
    assert _has(_problems(birds=birds), "ruby_throated_hummingbird: 植物の組がみな蜜なのに")
    # 蜜でない組がある鳥に印を付ける → 落ちる
    birds = copy.deepcopy(BIRDS)
    birds["mejiro"]["nectar_only"] = True
    assert _has(_problems(birds=birds), "mejiro: nectar_only が付いているが")


# ── 3. 決めたとおりに直っている ──

def test_removed_pairs_are_gone_and_replacements_are_in():
    pairs = set(bpl.pairs_of(BIRDS))
    assert not (REMOVED & pairs), sorted(REMOVED & pairs)
    assert REPLACED <= pairs, sorted(REPLACED - pairs)
    for ln in DOC["links"]:
        if (ln["bird"], ln["plant"]) in REPLACED:
            assert ln["grade"] == "A" and ln.get("replaces"), ln["bird"] + "|" + ln["plant"]


def test_every_plant_eater_still_has_a_plant():
    for b in DOC["plant_eaters"]:
        assert BIRDS[b]["eats_plants"], f"{b} の植物が無い"
    # 虫を食べない鳥(植物だけが食べ物)は、なおさら
    for b, v in BIRDS.items():
        if not v.get("eats_insects"):
            assert v.get("eats_plants"), f"{b} は虫も植物も食べない(来られない)"


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_") and callable(fn):
            fn()
    print("OK: 鳥と植物のつながりの見張りテストがすべてパスしました。")
