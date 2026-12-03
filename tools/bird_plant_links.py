"""鳥と植物のつながり(`data.py` の `eats_plants`)と、その出典の見張り(2026-12-03)。

## なぜ要るか
2026-11-30 の監査で、88組のうち39組が GloBI の「食べる」記録に当たらなかった。
しかも元の記録がリポジトリに残っていなかった。文献で裏を取り、出典を
`toris_collection/data_sources/bird_plant_links.json` に1組ずつ持たせた
(決まり: `docs/team/proposals/2026-12-02_鳥と植物のつながり_直し方.md`)。
出典を持たせても、データだけ足す・出典だけ残る、をやると元に戻る。だから機械で見る。

## 見ること(1つでも外れたら落ちる)
  1. `eats_plants` と出典ファイルの組が**1対1**(重複も無い)
  2. **段階 C(文献でも見つからない)の組が0**(ラチェット 0)。入れてよいのは 1 / 2 / A だけ
  3. 段階と出典が合っている(1 = GloBI の種まで一致・全件照合 / 2 = GloBI の属・科、
     または文献の同じ属の記録(元 B)/ A = 文献)
  4. 植物を食べる鳥(`plant_eaters`)が、みな1組以上を持つ(食べ物が無くなって来られない鳥を出さない)
  5. 外した組(`removed`)がデータに戻っていない
  6. 植物は同じ土地のもの
  7. 同じ記録の使い回し(同じ鳥で GloBI の根拠がそっくり同じ組)の数が、基準より増えていない
  8. data.py の `nectar_only`(種の餌台の加点から外す印)が、「植物の組がみな蜜」の鳥と一致する

    py -3 tools/bird_plant_links.py --check     # 問題があれば exit 1

`tools/migration_audit.py` が毎回呼ぶ。試験は `toris_collection/tests/test_bird_plant_links.py`
(わざと壊した入力で落ちることを見る)。
"""
import json
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LINKS = os.path.join(ROOT, "toris_collection", "data_sources", "bird_plant_links.json")

GRADES_OK = ("1", "2", "A")
RELATIONS = ("eats", "nectar")
PARTS = ("fruit", "seed", "nectar", "bud", None)
DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
# 段階 C の組の上限。**0 から上げない**(決まり §2-3「C は外す」)。
GRADE_C_MAX = 0


def pairs_of(birds: dict) -> list:
    """`data.py` の BIRDS から (鳥, 植物) の組を、並び順のまま出す(重複もそのまま)。"""
    return [(bid, pid) for bid, b in birds.items() for pid in (b.get("eats_plants") or [])]


def reuse_groups(links: list) -> list:
    """同じ鳥で、段階の根拠にした GloBI の記録(全件照合のもの)がそっくり同じ組のかたまり。"""
    groups = {}
    for ln in links:
        keys = frozenset((s.get("interaction"), s.get("target"), s.get("level"))
                         for s in ln.get("sources") or []
                         if s.get("kind") == "globi" and s.get("whole"))
        if keys:
            groups.setdefault((ln.get("bird"), keys), []).append(ln.get("plant"))
    return sorted(f"{b}: {', '.join(sorted(v))}" for (b, _), v in groups.items() if len(v) > 1)


def _grade_has_basis(ln: dict) -> bool:
    srcs = ln.get("sources") or []
    globi_whole = [s for s in srcs if s.get("kind") == "globi" and s.get("whole")]
    lit = [s for s in srcs if s.get("kind") == "literature"]
    g = ln.get("grade")
    if g == "1":
        return any(s.get("level") == "species" for s in globi_whole)
    if g == "2":
        if any(s.get("level") in ("genus", "family") for s in globi_whole):
            return True
        return ln.get("from_grade") == "B" and bool(lit)
    if g == "A":
        return bool(lit)
    return False


def check(birds: dict, plants: dict, doc: dict) -> list:
    """問題の一覧を返す(空なら合格)。入力は読むだけ。"""
    problems = []
    links = doc.get("links")
    if not isinstance(links, list):
        return ["出典ファイルに links(一覧)が無い"]

    # ── 1件ずつの形 ──
    seen = {}
    for i, ln in enumerate(links):
        key = (ln.get("bird"), ln.get("plant"))
        where = f"links[{i}] {key[0]}|{key[1]}"
        if key in seen:
            problems.append(f"{where}: 同じ組が2回ある")
        seen[key] = ln
        g = ln.get("grade")
        if g == "C":
            problems.append(f"{where}: 段階 C(文献でも見つからない)の組がデータに入っている")
        elif g not in GRADES_OK:
            problems.append(f"{where}: 段階が {g!r}(入れてよいのは 1 / 2 / A だけ。B は同じ属の記録なら 2 に)")
        elif not _grade_has_basis(ln):
            problems.append(f"{where}: 段階 {g} の根拠になる出典が無い")
        if ln.get("relation") not in RELATIONS:
            problems.append(f"{where}: 関係が {ln.get('relation')!r}(eats / nectar)")
        if ln.get("part", "?") not in PARTS:
            problems.append(f"{where}: 部位が {ln.get('part')!r}(fruit / seed / nectar / bud / null)")
        if not ln.get("sources"):
            problems.append(f"{where}: 出典が空")
        if not DATE.match(str(ln.get("checked") or "")):
            problems.append(f"{where}: 確かめた日が無い")
        b, p = key
        if b not in birds:
            problems.append(f"{where}: data.py に無い鳥")
        elif p not in plants:
            problems.append(f"{where}: data.py に無い植物")
        elif not set(plants[p].get("biome") or []) & set(birds[b].get("biome_pref") or []):
            problems.append(f"{where}: 植物が鳥と違う土地のもの")

    n_c = sum(1 for ln in links if ln.get("grade") == "C")
    if n_c > GRADE_C_MAX:
        problems.append(f"段階 C の組が {n_c} 件(上限 {GRADE_C_MAX})")

    # ── data.py と1対1 ──
    data_pairs = pairs_of(birds)
    if len(data_pairs) != len(set(data_pairs)):
        dup = sorted({f"{b}|{p}" for b, p in data_pairs if data_pairs.count((b, p)) > 1})
        problems.append(f"data.py の eats_plants に同じ植物が2回ある: {', '.join(dup)}")
    only_data = sorted(set(data_pairs) - set(seen))
    only_links = sorted(set(seen) - set(data_pairs))
    for b, p in only_data:
        problems.append(f"{b}|{p}: data.py にあるのに出典が無い(出典ファイルに足すか、データから外す)")
    for b, p in only_links:
        problems.append(f"{b}|{p}: 出典はあるのに data.py に無い(どちらかがずれている)")

    # ── 外した組が戻っていない ──
    for r in doc.get("removed") or []:
        k = (r.get("bird"), r.get("plant"))
        if k in set(data_pairs):
            problems.append(f"{k[0]}|{k[1]}: 外した組(段階 {r.get('grade')})が data.py に戻っている")

    # ── 植物を食べる鳥は、みな1組以上 ──
    eaters = doc.get("plant_eaters")
    if not isinstance(eaters, list) or not eaters:
        problems.append("出典ファイルに plant_eaters(植物を食べる鳥の一覧)が無い")
        eaters = []
    have = {}
    for b, _p in seen:
        have[b] = have.get(b, 0) + 1
    for b in eaters:
        if b not in birds:
            problems.append(f"{b}: plant_eaters にあるが data.py に無い鳥")
        elif not have.get(b) or not (birds[b].get("eats_plants") or []):
            problems.append(f"{b}: 植物を食べる鳥なのに、裏の取れた植物が1つも無い(来られなくなる)")

    # ── 蜜だけの印(nectar_only)が出典と合っているか(2026-12-03) ──
    # アプリは出典ファイルを読まない。種の餌台の加点から外すのは data.py の印で決める。
    # 印は「植物の組がみな蜜(relation が nectar)」の鳥にだけ付いていること。
    rel_by_bird = {}
    for ln in links:
        rel_by_bird.setdefault(ln.get("bird"), []).append(ln.get("relation"))
    for b, bd in birds.items():
        rels = rel_by_bird.get(b) or []
        should = bool(rels) and all(r == "nectar" for r in rels)
        has = bd.get("nectar_only") is True
        if should and not has:
            problems.append(f"{b}: 植物の組がみな蜜なのに nectar_only が付いていない"
                            "(種の餌台の加点を受けてしまう)")
        elif has and not should:
            problems.append(f"{b}: nectar_only が付いているが、蜜でない組がある(または組が無い)")

    # ── 同じ記録の使い回し(ラチェット) ──
    base = doc.get("reuse_baseline")
    reused = reuse_groups(links)
    n_reused = sum(len(x.split(": ", 1)[1].split(", ")) for x in reused)
    if not isinstance(base, int):
        problems.append(f"出典ファイルに reuse_baseline が無い(いまの数は {n_reused})")
    elif n_reused > base:
        problems.append(f"同じ GloBI の記録を根拠にした組が {base} 件 -> {n_reused} 件に増えた: "
                        + " / ".join(reused))
    return problems


def load(root: str = ROOT):
    """data.py と出典ファイルを読む。"""
    sys.path.insert(0, os.path.join(root, "toris_collection"))
    import data  # noqa: E402
    with open(os.path.join(root, "toris_collection", "data_sources", "bird_plant_links.json"),
              encoding="utf-8") as f:
        doc = json.load(f)
    return data.BIRDS, data.PLANTS, doc


def summary(doc: dict) -> str:
    links = doc.get("links") or []
    by = {}
    for ln in links:
        g = ln.get("grade")
        if ln.get("from_grade"):
            g = f"{g}(元{ln['from_grade']})"
        by[g] = by.get(g, 0) + 1
    order = sorted(by, key=lambda k: ("12A".find(k[0]) if k[0] in "12A" else 9, k))
    return (f"{len(links)} 組(" + " / ".join(f"段階{k} {by[k]}" for k in order)
            + f")、外した組 {len(doc.get('removed') or [])}")


def main() -> None:
    if "--check" not in sys.argv:
        print(__doc__)
        return
    birds, plants, doc = load()
    problems = check(birds, plants, doc)
    if problems:
        print(f"!! 鳥と植物のつながり: {len(problems)} 件")
        for p in problems:
            print(f"   {p}")
        raise SystemExit(1)
    print(f"OK 鳥と植物のつながり: {summary(doc)}")


if __name__ == "__main__":
    main()
