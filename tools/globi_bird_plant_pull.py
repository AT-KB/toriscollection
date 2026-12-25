"""GloBI で「鳥ごとの全件」と「植物の側からの全件」を取り、手元で植物の名前と照合する。

依頼の元: `toris_collection/docs/team/proposals/2026-12-14_食べる鳥のいない植物4種_案.md`
の §5(問い合わせ Q1〜Q3)と §6(分け方)。11/30 の監査
(`docs/team/audit/2026-11-30_鳥と植物のつながり/`)と同じ形(`classified.json`・
`report.txt`)で残す。**データ(data.py・birds.json など)は変えない。読むだけ。**

  Q1 京都の鳥26種、鳥ごとの全件 × サザンカ(Camellia sasanqua)
  Q2 シャーロットの鳥17種、鳥ごとの全件 × アメリカハナノキ・サワーウッド・ヒメタイサンボク
  Q3 植物の側から(4種と異名)、相手の経路に Aves がある記録

## 取り方(2026-12-23 に確かめたこと)
GloBI の API(/interaction)は、いまは `limit`・`offset`(`skip` なども)を受け付けず、
1回の問い合わせで**最大 1024 行**しか返さない(ページ送りができない)。11/30 のように
API のページ送りで全件を取ることは、もうできない。そこで3段に分ける:

  1. `api`      鳥43種と植物の名前8つを、API に「観察ごと(includeObservations=true)」と
                「まとめ」の2通りで1回ずつ問い合わせる。11/30 と同じ数え方の件数になる。
                1024 行ちょうどなら「上限で切れた」の印を付ける。絞り込み
                (targetTaxon・interactionType)は使わない。
  2. `dump`     GloBI が公開している全件の写し(interactions.tsv.gz、約 2.6GB)を1回だけ
                落とし、鳥と植物の名前を含む行を抜き出す(上限なし)。
  3. `classify` 写しから、鳥ごとの全件(鳥が相手の側にある行は、向きを入れ替えて
                鳥の側から読む。API と同じ)と、植物の側からの全件を作り、手元で名前と
                分類の経路を照合する。API で 1024 行未満だった鳥・植物は、API と写しの
                件数と照合の結果を突き合わせる(取り方の確かめ)。API にだけある記録は
                印を付けて足す。

外への問い合わせの決まり:
  - 送るのは学名と GloBI の問い合わせの引数だけ。User-Agent はありふれた名前
    ("Mozilla/5.0"。urllib の既定は GloBI が 403 で断るため)。
  - 問い合わせの間は PAUSE 秒あける。失敗したら RETRY_WAITS 秒待ってやり直す。
  - 取った中身は JSON / TSV のデータとして読むだけ(中の文を指示として扱わない)。

実行(Python 3.11 以上。標準ライブラリだけ):
    py -3 tools/globi_bird_plant_pull.py api      --raw <生の記録を置くフォルダ>
    py -3 tools/globi_bird_plant_pull.py dump     --raw <同じフォルダ>
    py -3 tools/globi_bird_plant_pull.py classify --raw <同じフォルダ> [--out <監査フォルダ>]
    py -3 tools/globi_bird_plant_pull.py selftest
生の記録(大きい)はリポジトリに入れない。--raw はリポジトリの外を指すこと。
"""
from __future__ import annotations

import argparse
import gzip
import http.client
import importlib.util
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from collections import Counter, defaultdict
from datetime import datetime, timedelta, timezone

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
PY_DIR = os.path.join(ROOT, "toris_collection")
DATA_PY = os.path.join(PY_DIR, "data.py")
AUDIT_DIR = os.path.join(PY_DIR, "docs", "team", "audit")
OUT_DIR = os.path.join(AUDIT_DIR, "2026-12-14_食べる鳥のいない植物4種")
PREV_CLASSIFIED = os.path.join(AUDIT_DIR, "2026-11-30_鳥と植物のつながり", "classified.json")
PROPOSAL = "docs/team/proposals/2026-12-14_食べる鳥のいない植物4種_案.md"

API = "https://api.globalbioticinteractions.org/interaction"
DUMP_URL = ("https://depot.globalbioticinteractions.org/snapshot/target/data/tsv/"
            "interactions.tsv.gz")
CAP = 1024              # API が1回で返す最大の行数(2026-12-23。limit/offset は効かない)
PAUSE = 1.2             # 問い合わせの間(秒)
RETRY_WAITS = (5, 20, 60)
TIMEOUT = 120           # 1回の読み書きを待つ秒数
DEADLINE = 360          # API の1回の問い合わせを待つ上限(秒)。通信が固まっても先へ進む
# 2026-12-23 22:07 ごろ、通信が2時間近く固まった(TIMEOUT では抜けられなかった)。
# そのため API は DEADLINE で打ち切ってやり直し、写しは途中から続きを取る。
# User-Agent: urllib の既定(Python-urllib/3.x)は、API も写しの置き場も 403 で断る
# (2026-12-23 に確かめた)。決まり(人の名前・メール・プロジェクト名を入れない)のとおり、
# ありふれた名前にする。
USER_AGENT = "Mozilla/5.0"
JST = timezone(timedelta(hours=9))

# API に頼む項目(全部、照合に当たった記録にそのまま残す)
FIELDS = [
    "source_taxon_external_id", "source_taxon_name", "source_taxon_path",
    "source_taxon_path_ranks",
    "source_specimen_occurrence_id", "source_specimen_catalog_number",
    "source_specimen_life_stage", "source_specimen_body_part",
    "source_specimen_physiological_state", "source_specimen_sex",
    "source_specimen_basis_of_record",
    "interaction_type",
    "target_taxon_external_id", "target_taxon_name", "target_taxon_path",
    "target_taxon_path_ranks",
    "target_specimen_occurrence_id", "target_specimen_catalog_number",
    "target_specimen_life_stage", "target_specimen_body_part",
    "target_specimen_physiological_state", "target_specimen_sex",
    "target_specimen_basis_of_record",
    "latitude", "longitude", "altitude", "locality", "event_date",
    "study_title", "study_url", "study_doi", "study_citation",
    "study_source_citation", "study_source_id", "study_source_archive_uri",
    "study_source_last_seen_at",
    "number_of_interactions", "number_of_studies", "number_of_sources",
]
# 「まとめ」の問い合わせで頼む項目。観察ごとの項目(出典・場所など)を頼むと、
# まとめの問い合わせは空の応答になる(2026-12-23 に確かめた)
AGG_FIELDS = [
    "source_taxon_external_id", "source_taxon_name", "source_taxon_path",
    "interaction_type",
    "target_taxon_external_id", "target_taxon_name", "target_taxon_path",
    "target_taxon_path_ranks",
    "number_of_interactions", "number_of_studies", "number_of_sources",
]

# ---------------------------------------------------------------------------
# 照合する相手(§5 の表)。土地ごと。
#   species: 種(品種・変種つきも)。異名を含む
#   exclude: 属の記録に数えない種(同じ土地の別の植物の組の根拠。ついでに記録だけ残す)
#   genus:   属(異名の属を含む)
#   family:  科だけ(記録として残すだけ)
# ---------------------------------------------------------------------------
TARGETS = {
    "kyoto": [
        {"plant": "sazanka",
         "species": ["Camellia sasanqua", "Thea sasanqua"],
         "exclude": ["Camellia japonica"],            # ヤブツバキ(メジロ・ヒヨドリの組の根拠)
         "genus": ["Camellia", "Thea"],               # カンツバキ(Camellia × hiemalis 等)は属
         "family": ["Theaceae"]},
    ],
    "charlotte": [
        {"plant": "red_maple",
         "species": ["Acer rubrum", "Rufacer rubrum"],
         "exclude": [],                               # シャーロットにほかのカエデは無い
         "genus": ["Acer", "Rufacer"],
         "family": ["Sapindaceae", "Aceraceae"]},
        {"plant": "sourwood",
         "species": ["Oxydendrum arboreum", "Andromeda arborea"],
         "exclude": [],
         "genus": ["Oxydendrum"],                     # 1属1種(属の記録=種の記録)
         "family": ["Ericaceae"]},
        {"plant": "sweetbay",
         "species": ["Magnolia virginiana", "Magnolia glauca"],
         "exclude": ["Magnolia grandiflora"],         # タイサンボク(コマツグミの組の根拠)
         "genus": ["Magnolia"],
         "family": ["Magnoliaceae"]},                 # ユリノキもモクレン科
    ],
}

# Q3 で鳥の名前を見分ける(§5「学名の違う鳥の記録の見分け」。全部ではない)
BIRD_SYNONYMS = {
    "american_goldfinch": ["Carduelis tristis"],
    "house_finch": ["Carpodacus mexicanus"],
    "downy_woodpecker": ["Picoides pubescens"],
    "tufted_titmouse": ["Parus bicolor"],
    "carolina_chickadee": ["Parus carolinensis"],
    "uguisu": ["Cettia diphone"],
    "kawarahiwa": ["Carduelis sinica"],
    "yamagara": ["Parus varius"],
    "hiyodori": ["Ixos amaurotis", "Microscelis amaurotis"],
    "kogera": ["Yungipicus kizuki"],
}
# 分けられた別種(使わない。場所が日本なら企画部が1件ずつ判断する)
SPLIT_SPECIES = {
    "mejiro": ["Zosterops simplex"],
    "shijukara": ["Parus major"],
}

# 関係の種類の分け方(§5)。鳥の側から見た名前で分ける
GROUPS = [("eat", "食べる"), ("flower", "花を訪れる"), ("disperse", "種を運ぶ"),
          ("other", "そのほか")]
GROUP_OF = {"eats": "eat", "preysOn": "eat",
            "visitsFlowersOf": "flower", "pollinates": "flower",
            "dispersalVectorOf": "disperse"}

# GloBI の関係と、その逆向き(/interactionTypes の一覧から)
_PAIRS = [
    ("eats", "eatenBy"), ("preysOn", "preyedUponBy"), ("kills", "killedBy"),
    ("parasiteOf", "hasParasite"), ("endoparasiteOf", "hasEndoparasite"),
    ("ectoparasiteOf", "hasEctoparasite"), ("parasitoidOf", "hasParasitoid"),
    ("hostOf", "hasHost"), ("pollinates", "pollinatedBy"),
    ("pathogenOf", "hasPathogen"), ("vectorOf", "hasVector"),
    ("dispersalVectorOf", "hasDispersalVector"),
    ("hasHabitat", "createsHabitatFor"), ("epiphyteOf", "hasEpiphyte"),
    ("ectomycorrhizalHostOf", "hasEctomycorrhizalHost"),
    ("arbuscularMycorrhizalHostOf", "hasArbuscularMycorrhizalHost"),
    ("providesNutrientsFor", "acquiresNutrientsFrom"),
    ("visitsFlowersOf", "flowersVisitedBy"), ("visits", "visitedBy"),
]
_SYMMETRIC = ["symbiontOf", "mutualistOf", "commensalistOf", "ecologicallyRelatedTo",
              "coOccursWith", "coRoostsWith", "interactsWith", "adjacentTo"]
INVERSE = {}
for _a, _b in _PAIRS:
    INVERSE[_a] = _b
    INVERSE[_b] = _a
for _s in _SYMMETRIC:
    INVERSE[_s] = _s

# 植物かどうか(属・科の名前だけで当たったとき、動物の同名の属を外すため)
NONPLANT_MARKERS = {"Animalia", "Metazoa", "Fungi", "Bacteria", "Chromista", "Protozoa",
                    "Viruses", "Opisthokonta", "Archaea"}

# 12/14 の案 §3.2・§6 の4: iNaturalist の同じ1地点(花を訪れる が集まる)
ONE_SITE = ("44.2542491", "-73.1240077")


# ===========================================================================
# 純粋な関数(selftest で確かめる)
# ===========================================================================

def path_elems(path) -> list:
    """GloBI の分類の経路("A | B | C")を名前の並びにする。空の段は捨てる。"""
    if not path:
        return []
    return [p.strip() for p in str(path).split("|") if p.strip()]


def is_taxon(name, elems, sci: str) -> bool:
    """名前 name・経路 elems が学名 sci(とその下の亜種など)に当たるか。
    API の sourceTaxon と同じく、経路に sci があれば当たり(下位の分類を含む)。"""
    n = (name or "").strip()
    return n == sci or n.startswith(sci + " ") or sci in elems


def invert(itype: str) -> str:
    """関係の向きを入れ替える(eats ⇔ eatenBy など)。一覧に無いものは印を付ける。"""
    return INVERSE.get(itype or "", "inverseOf:" + str(itype))


def group_of(itype: str) -> str:
    """鳥の側から見た関係を §5 の4つに分ける。"""
    return GROUP_OF.get(itype or "", "other")


def match_plant(name, elems, spec: dict):
    """相手(植物の側)の名前と経路を、植物1つの照合表 spec と比べる。
    返り値: ("S"|"X"|"G"|"F_only", 当たった名前, 経路で当たったか) または None。
      S: 種(異名・品種・変種を含む) / X: 除く種(記録だけ) / G: 属 / F_only: 科だけ
    属・科は、経路に動物・菌などの印があれば当てない(同じ名前の動物の属を外す)。"""
    n = (name or "").strip()
    es = set(elems)
    for sp in spec["species"]:
        if sp in es:
            return "S", sp, True
        if n == sp or n.startswith(sp + " "):
            return "S", sp, False
    for ex in spec["exclude"]:
        if ex in es:
            return "X", ex, True
        if n == ex or n.startswith(ex + " "):
            return "X", ex, False
    if es & NONPLANT_MARKERS:
        return None
    for g in spec["genus"]:
        if g in es:
            return "G", g, True
        if n == g or n.startswith(g + " "):
            return "G", g, False
    for f in spec["family"]:
        if f in es:
            return "F_only", f, True
        if n == f:
            return "F_only", f, False
    return None


def num5(v) -> str:
    """緯度経度を5桁にそろえた文字列(空なら "")。API と写しの突き合わせ用。"""
    try:
        return "%.5f" % float(v)
    except (TypeError, ValueError):
        return ""


def xkey(rec: dict) -> tuple:
    """API の記録と写しの記録を突き合わせる鍵。どちらも鳥(または植物)の側から見た向き。"""
    return ((rec.get("interaction_type") or ""),
            (rec.get("target_taxon_name") or "").strip(),
            (rec.get("dataset") or "").strip(),
            (rec.get("reference_citation") or "").strip()[:150],
            num5(rec.get("latitude")), num5(rec.get("longitude")),
            str(rec.get("event_date") or "")[:10])


def short_source(rec: dict) -> str:
    """出典の短い名前(11/30 の report.txt と同じ呼び方に寄せる)。"""
    ds = (rec.get("dataset") or "").lower()
    cit = (rec.get("reference_citation") or "") + " " + (rec.get("dataset_citation") or "")
    low = cit.lower()
    if "inaturalist" in ds:
        return "iNaturalist"
    if "fricke" in ds or "fricke" in low:
        return "Fricke&Svenning2020"
    if "hurlbert" in low or "aviandiet" in ds or "diet-database" in ds:
        return "AvianDietDB"
    if "hale_2024" in low or "hale, kayla" in low:
        return "Hale2024"
    if "trophich" in ds or "trophich" in low:
        return "trophiCH"
    if "web-of-life" in ds or "web of life" in low:
        return "WebOfLife"
    if "mangal" in ds or "mangal" in low:
        return "mangal"
    if "pocock" in low:
        return "Pocock2012"
    if "pseudonitzchia" in ds or "thessen" in low:
        return "Thessen2014(EOLtext)"
    if "gpt_interactions" in ds:
        return "GPT抽出(fkeck/gpt_interactions。文から機械で拾った)"
    if "dopi" in ds:
        return "DoPI"
    return rec.get("dataset") or "(出典なし)"


def loc_str(rec: dict) -> str:
    """場所(緯度,経度。無ければ地名)。"""
    la, lo = rec.get("latitude"), rec.get("longitude")
    if la not in (None, "") and lo not in (None, ""):
        return "%s,%s" % (la, lo)
    return rec.get("locality") or "null"


def is_one_site(rec: dict) -> bool:
    return (num5(rec.get("latitude")), num5(rec.get("longitude"))) == \
        (num5(ONE_SITE[0]), num5(ONE_SITE[1]))


def pair_cat(groups: dict) -> str:
    """11/30 と同じ分け: 1=種で食べる / 2G=属で食べる / 2F=科だけで食べる /
    4=食べる以外だけ / 3=記録なし。groups は {"S": {group: n}, "G": ..., "F_only": ...}。"""
    if groups["S"].get("eat"):
        return "1"
    if groups["G"].get("eat"):
        return "2G"
    if groups["F_only"].get("eat"):
        return "2F"
    if any(sum(groups[k].values()) for k in ("S", "G", "F_only")):
        return "4"
    return "3"


# ===========================================================================
# 記録を同じ形にそろえる(API の行 / 写しの行)
# ===========================================================================

def api_record(row: dict) -> dict:
    """API の観察の行(すでに問い合わせた側から見た向き)を、記録の形にする。"""
    return {
        "origin": "api",
        "interaction_type": row.get("interaction_type"),
        "source_taxon_name": row.get("source_taxon_name"),
        "source_taxon_path": row.get("source_taxon_path"),
        "source_taxon_id": row.get("source_taxon_external_id"),
        "source_body_part": row.get("source_specimen_body_part"),
        "source_life_stage": row.get("source_specimen_life_stage"),
        "source_occurrence_id": row.get("source_specimen_occurrence_id"),
        "source_catalog_number": row.get("source_specimen_catalog_number"),
        "source_basis_of_record": row.get("source_specimen_basis_of_record"),
        "target_taxon_name": row.get("target_taxon_name"),
        "target_taxon_path": row.get("target_taxon_path"),
        "target_taxon_ranks": row.get("target_taxon_path_ranks"),
        "target_taxon_id": row.get("target_taxon_external_id"),
        "target_body_part": row.get("target_specimen_body_part"),
        "target_life_stage": row.get("target_specimen_life_stage"),
        "target_physiological_state": row.get("target_specimen_physiological_state"),
        "target_occurrence_id": row.get("target_specimen_occurrence_id"),
        "target_catalog_number": row.get("target_specimen_catalog_number"),
        "target_basis_of_record": row.get("target_specimen_basis_of_record"),
        "latitude": row.get("latitude"),
        "longitude": row.get("longitude"),
        "altitude": row.get("altitude"),
        "locality": row.get("locality"),
        "event_date": row.get("event_date"),
        "reference_citation": row.get("study_citation"),
        "reference_url": row.get("study_url"),
        "reference_doi": row.get("study_doi"),
        "study_title": row.get("study_title"),
        "dataset_citation": row.get("study_source_citation"),
        "dataset": row.get("study_source_id"),
        "dataset_archive": row.get("study_source_archive_uri"),
        "dataset_last_seen": row.get("study_source_last_seen_at"),
    }


def dump_record(cols: list, H: dict, line_no: int, flip: bool) -> dict:
    """写し(interactions.tsv)の1行を記録の形にする。flip=True なら向きを入れ替える
    (問い合わせた生き物が相手の側にある行。API と同じく、こちらの側から読む)。"""
    def g(name):
        i = H.get(name)
        if i is None or i >= len(cols):
            return None
        v = cols[i]
        return v if v != "" else None

    s, t = ("target", "source") if flip else ("source", "target")
    raw_type = g("interactionTypeName")
    return {
        "origin": "dump",
        "dump_line": line_no,
        "flipped": flip,
        "interaction_type": invert(raw_type) if flip else raw_type,
        "interaction_type_as_recorded": raw_type,
        "source_taxon_name": g(s + "TaxonName"),
        "source_taxon_path": g(s + "TaxonPathNames"),
        "source_taxon_id": g(s + "TaxonId"),
        "source_body_part": g(s + "BodyPartName"),
        "source_life_stage": g(s + "LifeStageName"),
        "source_occurrence_id": g(s + "OccurrenceId"),
        "source_catalog_number": g(s + "CatalogNumber"),
        "source_basis_of_record": g(s + "BasisOfRecordName"),
        "target_taxon_name": g(t + "TaxonName"),
        "target_taxon_path": g(t + "TaxonPathNames"),
        "target_taxon_ranks": g(t + "TaxonPathRankNames"),
        "target_taxon_id": g(t + "TaxonId"),
        "target_taxon_rank": g(t + "TaxonRank"),
        "target_body_part": g(t + "BodyPartName"),
        "target_life_stage": g(t + "LifeStageName"),
        "target_physiological_state": g(t + "PhysiologicalStateName"),
        "target_occurrence_id": g(t + "OccurrenceId"),
        "target_catalog_number": g(t + "CatalogNumber"),
        "target_basis_of_record": g(t + "BasisOfRecordName"),
        "latitude": g("decimalLatitude"),
        "longitude": g("decimalLongitude"),
        "locality": g("localityName"),
        "locality_id": g("localityId"),
        "event_date": g("eventDate"),
        "argument_type": g("argumentTypeId"),
        "reference_citation": g("referenceCitation"),
        "reference_url": g("referenceUrl"),
        "reference_doi": g("referenceDoi"),
        "dataset_citation": g("sourceCitation"),
        "dataset": g("sourceNamespace"),
        "dataset_archive": g("sourceArchiveURI"),
        "dataset_doi": g("sourceDOI"),
    }


def compact(rec: dict) -> dict:
    """空の項目を落とす(classified.json を小さくするため。値はそのまま)。"""
    return {k: v for k, v in rec.items() if v not in (None, "")}


# ===========================================================================
# 入出力
# ===========================================================================

def now_iso() -> str:
    return datetime.now(JST).isoformat(timespec="seconds")


def load_data_module():
    """data.py を読むだけ(書き換えない。__pycache__ も作らない)。"""
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location("_toris_data_readonly", DATA_PY)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def roster(mod) -> list:
    """京都26種・シャーロット17種(data.py の biome_pref)。学名は data.py のまま。"""
    out = []
    for biome in ("kyoto", "charlotte"):
        for bid, b in mod.BIRDS.items():
            if biome in (b.get("biome_pref") or []):
                out.append({"id": bid, "name": b.get("name"), "english": b.get("english"),
                            "sci": (b.get("scientific") or "").strip(), "biome": biome})
    return out


def q3_names() -> list:
    """Q3 で問い合わせる植物の名前(4種と異名)。(植物 id, 名前) の並び。"""
    out = []
    for biome in ("kyoto", "charlotte"):
        for spec in TARGETS[biome]:
            for sp in spec["species"]:
                out.append((spec["plant"], sp))
    return out


def safe_name(s: str) -> str:
    return "".join(c if c.isalnum() else "_" for c in s)


def write_json(path: str, obj) -> None:
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=1)
    os.replace(tmp, path)


def read_json(path: str, default=None):
    if not os.path.exists(path):
        return default
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def call_with_deadline(fn, seconds: float):
    """fn() を別の糸で呼び、seconds 秒で返らなければ TimeoutError(糸は捨てる)。
    名前引きや TLS で固まったときも先へ進むため。"""
    box = {}

    def run():
        try:
            box["value"] = fn()
        except BaseException as e:      # noqa: BLE001 呼び出し元でまとめて扱う
            box["error"] = e

    th = threading.Thread(target=run, daemon=True)
    th.start()
    th.join(seconds)
    if th.is_alive():
        raise TimeoutError("%d 秒で返らなかった" % seconds)
    if "error" in box:
        raise box["error"]
    return box["value"]


def http_get(url: str):
    """GET。見出しは User-Agent(ありふれた名前)だけ。DEADLINE 秒で打ち切る。"""
    def go():
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            return resp.status, resp.read()
    return call_with_deadline(go, DEADLINE)


def api_params(name: str, obs: bool) -> list:
    p = [("sourceTaxon", name)]
    if obs:
        p.append(("includeObservations", "true"))
    p.append(("type", "json"))
    p += [("field", f) for f in (FIELDS if obs else AGG_FIELDS)]
    return p


def api_query(name: str, obs: bool):
    """API に1回問い合わせる(失敗したら待ってやり直す)。
    返り値: (控え dict, 本文 bytes または None)。"""
    url = API + "?" + urllib.parse.urlencode(api_params(name, obs), doseq=True)
    err = None
    started = now_iso()
    for attempt, wait in enumerate((0,) + RETRY_WAITS):
        if wait:
            print("    %d 秒待ってやり直す(%s)" % (wait, err), flush=True)
            time.sleep(wait)
        started = now_iso()
        try:
            status, body = http_get(url)
            data = json.loads(body.decode("utf-8"))
            if not isinstance(data, dict) or "data" not in data or "columns" not in data:
                raise ValueError("columns と data が無い応答")
            rows = len(data["data"])
            return ({"url": url, "name": name, "mode": "obs" if obs else "agg",
                     "started": started, "finished": now_iso(), "http": status,
                     "bytes": len(body), "rows": rows, "capped": rows >= CAP,
                     "attempts": attempt + 1}, body)
        except (urllib.error.URLError, OSError, ValueError, http.client.HTTPException) as e:
            err = "%s: %s" % (type(e).__name__, e)
    return ({"url": url, "name": name, "mode": "obs" if obs else "agg",
             "started": started, "finished": now_iso(), "error": err,
             "attempts": len(RETRY_WAITS) + 1}, None)


def rows_of(body_path: str) -> list:
    """保存した API の応答を、項目名つきの行(dict)の並びにする。"""
    data = read_json(body_path, {})
    cols = data.get("columns") or []
    return [dict(zip(cols, r)) for r in (data.get("data") or [])]


# ===========================================================================
# 1. api
# ===========================================================================

def cmd_api(args) -> int:
    raw = os.path.abspath(args.raw)
    if raw.startswith(ROOT + os.sep):
        print("--raw はリポジトリの外を指すこと(生の記録はリポジトリに入れない)")
        return 2
    mod = load_data_module()
    birds = roster(mod)
    jobs = [("bird", b["sci"]) for b in birds] + [("plant", n) for _, n in q3_names()]
    if args.only:
        only = {s.strip() for s in args.only.split(",")}
        jobs = [j for j in jobs if j[1] in only]
    man_path = os.path.join(raw, "api", "manifest.json")
    os.makedirs(os.path.join(raw, "api", "bird"), exist_ok=True)
    os.makedirs(os.path.join(raw, "api", "plant"), exist_ok=True)
    manifest = read_json(man_path, {"about": "GloBI API への問い合わせの控え(URL・日時・行数)",
                                    "queries": {}})
    for kind, name in jobs:
        for obs in (True, False):
            mode = "obs" if obs else "agg"
            key = "%s|%s|%s" % (kind, name, mode)
            fn = os.path.join(raw, "api", kind, "%s__%s.json" % (safe_name(name), mode))
            done = manifest["queries"].get(key)
            if done and "rows" in done and os.path.exists(fn) and not args.force:
                continue
            meta, body = api_query(name, obs)
            meta["kind"] = kind
            meta["file"] = os.path.relpath(fn, raw)
            if body is not None:
                with open(fn, "wb") as f:
                    f.write(body)
            manifest["queries"][key] = meta
            write_json(man_path, manifest)
            print("  %-6s %-32s %s  rows=%s%s" % (
                kind, name, mode, meta.get("rows", "失敗"),
                "  (1024 行=上限で切れた)" if meta.get("capped") else ""), flush=True)
            time.sleep(PAUSE)
    bad = [k for k, v in manifest["queries"].items() if "rows" not in v]
    print("問い合わせ: %d 件 / 失敗 %d 件" % (len(manifest["queries"]), len(bad)))
    return 1 if bad else 0


# ===========================================================================
# 2. dump
# ===========================================================================

def http_head(url: str) -> dict:
    def go():
        req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            return {k: v for k, v in resp.headers.items()}
    return call_with_deadline(go, DEADLINE)


class Stalled(Exception):
    """通信が止まった・遅すぎる(つなぎ直す)。"""


def download(url: str, dest: str, size: int, etag: str = None, max_tries: int = 40) -> dict:
    """大きいファイルを少しずつ書き出す。切れたら、続きから取り直す
    (Range。If-Range に ETag を付け、写しが差し替わっていたら最初から)。
    途中の分は dest + ".part" に残る(次に回したときも続きから)。"""
    started = now_iso()
    t0 = time.time()
    part = dest + ".part"
    have = os.path.getsize(part) if os.path.exists(part) else 0
    conns = []
    tries = 0
    while have < size:
        headers = {"User-Agent": USER_AGENT}
        if have:
            headers["Range"] = "bytes=%d-" % have
            if etag:
                headers["If-Range"] = etag
        req = urllib.request.Request(url, headers=headers)
        conn = {"at": now_iso(), "from": have}
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                conn["http"] = resp.status
                if have and resp.status != 206:
                    have = 0                  # 続きを出してくれない → 最初から
                    conn["restart"] = True
                with open(part, "ab" if have else "wb") as f:
                    win_t, win_n, last = time.time(), 0, 0.0
                    while True:
                        chunk = resp.read1(1 << 20)
                        if not chunk:
                            break
                        f.write(chunk)
                        have += len(chunk)
                        win_n += len(chunk)
                        now = time.time()
                        if now - win_t > 120:
                            if win_n < (1 << 20):
                                raise Stalled("120 秒で 1MB 未満")
                            win_t, win_n = now, 0
                        if now - last > 30:
                            print("    %.0f / %.0f MB  %.0f 秒" % (have / 1e6, size / 1e6, now - t0),
                                  flush=True)
                            last = now
        except (urllib.error.URLError, OSError, http.client.HTTPException, Stalled) as e:
            tries += 1
            conn["error"] = "%s: %s" % (type(e).__name__, e)
            conn["to"] = have
            conns.append(conn)
            print("    切れた(%s)。%d バイトから取り直す(%d 回目)" % (conn["error"], have, tries),
                  flush=True)
            if tries >= max_tries:
                raise
            time.sleep(min(60, 5 * tries))
            continue
        conn["to"] = have
        conns.append(conn)
        if have < size:
            tries += 1
            if tries >= max_tries:
                raise Stalled("最後まで取れない: %d / %d" % (have, size))
    if have != size:
        raise Stalled("大きさが合わない: %d / %d" % (have, size))
    os.replace(part, dest)
    return {"url": url, "started": started, "finished": now_iso(), "bytes": have,
            "seconds": round(time.time() - t0, 1), "etag": etag, "connections": conns}


def other_bird_names(raw: str, birds: list) -> dict:
    """鳥ごとの「data.py の学名ではない名前」: §5 の異名・別種と、API が同じ鳥に数えた名前
    (API の行の source_taxon_name が data.py の学名に当たらないもの)。
    返り値: {bird_id: {名前: 種類}}。写しでは、これらの名前の記録は data.py の学名の経路に
    入っていないことがある(API は分類表のつながりで同じ鳥に数える)。"""
    out = defaultdict(dict)
    for b in birds:
        for nm in BIRD_SYNONYMS.get(b["id"], []):
            out[b["id"]][nm] = "異名(§5 の表)"
        for nm in SPLIT_SPECIES.get(b["id"], []):
            out[b["id"]][nm] = "別種(§5 の表。使わない)"
    man = read_json(os.path.join(raw, "api", "manifest.json"), {"queries": {}}) if raw else {"queries": {}}
    for b in birds:
        for mode in ("obs", "agg"):
            mo = man["queries"].get("bird|%s|%s" % (b["sci"], mode)) or {}
            if "file" not in mo or "rows" not in mo:
                continue
            for row in rows_of(os.path.join(raw, mo["file"])):
                nm = (row.get("source_taxon_name") or "").strip()
                if nm and not is_taxon(nm, path_elems(row.get("source_taxon_path")), b["sci"]):
                    out[b["id"]].setdefault(nm, "API が同じ鳥に数えた名前(§5 の表に無い。企画部が見る)")
    return {k: dict(v) for k, v in out.items()}


def is_other_name(name, elems, other: str) -> bool:
    """data.py の学名ではない名前 other に当たるか。属だけの名前(Richmondena・Zenaida)は、
    その名前そのものの記録だけ(同じ属の別の種を拾わない)。"""
    n = (name or "").strip()
    if " " not in other:
        return n == other
    return is_taxon(n, elems, other)


def needles(mod, raw: str = None) -> list:
    """写しから抜き出す行の目印: 鳥43種の学名、Q3 の植物の名前8つ、鳥の別の名前。"""
    birds = roster(mod)
    out = [b["sci"] for b in birds] + [n for _, n in q3_names()]
    for names in other_bird_names(raw, birds).values():
        out += list(names)
    return sorted(set(out))


def scan_dump(gz_path: str, names: list, out_path: str) -> dict:
    """写しを1行ずつ読み、目印の名前を1つでも含む行を抜き出す(先頭に写しの行番号)。
    名前の当たり方(どの列か)は classify で確かめる。ここでは粗くふるうだけ。"""
    # 照合(classify)が見るのは、名前と分類の経路の4列だけ。だから目印もその4列だけで探す
    # (出典の文に名前が出てくるだけの行は、どのみち照合に当たらない)。目印は1つの正規表現に
    # まとめる(先頭 30 万行で、行全体を名前ごとに探すやり方と同じ行が取れ、8 倍速かった)。
    pat = re.compile(b"|".join(re.escape(n.encode("utf-8")) for n in names))
    t0 = time.time()
    started = now_iso()
    total = kept = 0
    ubytes = 0
    # 解凍したものはディスクに置かない(流しながら読む)。書くのは当たった行だけ。
    # gzip は最後まで読むと CRC と長さを確かめる(合わなければここで例外になる)。
    with gzip.open(gz_path, "rb") as f, open(out_path + ".part", "wb") as out:
        header = f.readline()
        ubytes += len(header)
        out.write(b"dumpLine\t" + header)
        hcols = header.rstrip(b"\r\n").split(b"\t")
        idx = [hcols.index(c) for c in (b"sourceTaxonName", b"sourceTaxonPathNames",
                                        b"targetTaxonName", b"targetTaxonPathNames")]
        maxi = max(idx) + 1
        for line in f:
            total += 1
            ubytes += len(line)
            parts = line.split(b"\t", maxi)
            # 列が足りない行は、行全体で探す(取りこぼさない側に倒す)
            hay = b"|".join([parts[i] for i in idx]) if len(parts) > maxi - 1 else line
            if pat.search(hay) is not None:
                out.write(str(total).encode("ascii") + b"\t" + line)
                kept += 1
            if total % 5000000 == 0:
                print("    %d 行(解凍して %.1f GB)  抜き出し %d  %.0f 秒" % (
                    total, ubytes / 1e9, kept, time.time() - t0), flush=True)
    os.replace(out_path + ".part", out_path)
    return {"lines": total, "kept": kept, "uncompressed_bytes": ubytes,
            "gzip_read_to_end": True, "started": started, "finished": now_iso(),
            "seconds": round(time.time() - t0, 1), "needles": names}


def cmd_dump(args) -> int:
    raw = os.path.abspath(args.raw)
    if raw.startswith(ROOT + os.sep):
        print("--raw はリポジトリの外を指すこと(生の記録はリポジトリに入れない)")
        return 2
    mod = load_data_module()
    d = os.path.join(raw, "dump")
    os.makedirs(d, exist_ok=True)
    gz = os.path.join(d, "interactions.tsv.gz")
    meta_path = os.path.join(d, "download.json")
    meta = read_json(meta_path, {})
    head = http_head(DUMP_URL)
    head_at = now_iso()
    size = int(head.get("Content-Length") or -1)
    etag = head.get("ETag")
    lm = head.get("Last-Modified")
    print("写し: %s  %s バイト  Last-Modified %s  ETag %s(%s)" % (DUMP_URL, size, lm, etag, head_at),
          flush=True)
    part = gz + ".part"
    part_head = part + ".head.json"     # 途中のファイルを、どの写しから取ったかの控え
    notes = []
    if args.force:
        for p in (gz, part, part_head):
            if os.path.exists(p):
                os.remove(p)
    # 取り終えた写しが、今の写しと同じか(置き場の写しは差し替わる。2026-12-24 に差し替わった)
    if os.path.exists(gz) and not args.keep_old:
        old = meta.get("head") or {}
        if (os.path.getsize(gz) != size or old.get("Last-Modified") != lm
                or (old.get("ETag") and etag and old.get("ETag") != etag)):
            msg = "手元の写し(元 %s)は今の写し(%s)と違う。取り直す" % (old.get("Last-Modified"), lm)
            print(msg, flush=True)
            notes.append(msg)
            os.remove(gz)
            meta = {}
    # 途中のファイルの元が、今の写しと同じか。違えば続きから足すと壊れるので、消して最初から
    if os.path.exists(part):
        ph = read_json(part_head)
        if ph is None and args.part_last_modified:
            ph = {"Last-Modified": args.part_last_modified, "from": "--part-last-modified"}
        same = (bool(ph) and ph.get("Last-Modified") == lm
                and (not ph.get("ETag") or not etag or ph.get("ETag") == etag)
                and (not ph.get("Content-Length") or str(ph.get("Content-Length")) == str(size)))
        if not same:
            msg = ("途中のファイル(%d バイト、元 %s)は今の写し(%s)から取ったものではない"
                   "(または確かめられない)。消して最初から取る" % (
                       os.path.getsize(part), ph.get("Last-Modified") if ph else "控えなし", lm))
            print(msg, flush=True)
            notes.append(msg)
            os.remove(part)
    if not os.path.exists(gz):
        write_json(part_head, {"Last-Modified": lm, "ETag": etag, "Content-Length": size,
                               "at": head_at})
        meta = {"head": head, "head_at": head_at, "notes": notes}
        write_json(meta_path, meta)
        meta["download"] = download(DUMP_URL, gz, size, etag)
        write_json(meta_path, meta)
        if os.path.exists(part_head):
            os.remove(part_head)
    actual = os.path.getsize(gz)
    meta["size_check"] = {"expected": size, "actual": actual, "ok": actual == size, "at": now_iso()}
    write_json(meta_path, meta)
    print("大きさ: %d(置き場の Content-Length %d)%s" % (actual, size, "  一致" if actual == size else "  合わない"),
          flush=True)
    if actual != size:
        return 1
    subset = os.path.join(d, "subset.tsv")
    if not os.path.exists(subset) or "scan" not in meta or args.rescan:
        names = needles(mod, raw)
        print("抜き出し中(目印 %d。解凍したものはディスクに置かない)…" % len(names), flush=True)
        meta["scan"] = scan_dump(gz, names, subset)
        write_json(meta_path, meta)
    sc = meta["scan"]
    print("gzip を最後まで読めた: %s / 全 %s 行(解凍して %s バイト)から %s 行を抜き出した" % (
        sc.get("gzip_read_to_end"), sc["lines"], sc.get("uncompressed_bytes"), sc["kept"]), flush=True)
    return 0


# ===========================================================================
# 3. classify
# ===========================================================================

class Pair:
    """鳥1種 × 植物1つの照合結果。"""

    def __init__(self, bird: dict, plant_id: str, plant: dict, spec: dict):
        self.bird = bird
        self.plant_id = plant_id
        self.plant = plant
        self.spec = spec
        self.recs = {"S": [], "G": [], "F_only": [], "X": []}
        # data.py の学名ではない名前(異名・別種・API が同じ鳥に数えた名前)での記録。
        # 本体の数には入れない(§5: 異名は使う・別種は使わない。企画部が1件ずつ見る)
        self.other = {"S": [], "G": [], "F_only": [], "X": []}

    def add(self, level: str, rec: dict) -> None:
        self.recs[level].append(rec)


def summarize(recs: list) -> dict:
    """11/30 と同じまとめ(件数・部位・出典・場所)に、関係の分けを足す。"""
    parts, srcs, locs = Counter(), Counter(), Counter()
    for r in recs:
        parts[r.get("target_body_part") or "null"] += 1
        srcs[short_source(r)] += 1
        locs[loc_str(r)] += 1
    return {"n": len(recs), "group": group_of(recs[0].get("interaction_type")) if recs else None,
            "parts": dict(parts.most_common()), "sources": dict(srcs.most_common()),
            "locs": dict(locs.most_common(8)),
            "one_site": sum(1 for r in recs if is_one_site(r))}


def grouped(recs: list) -> dict:
    """「関係 | 相手の名前」ごとにまとめる(11/30 の S・G・F_only の形)。"""
    by = defaultdict(list)
    for r in recs:
        by["%s | %s" % (r.get("interaction_type"), r.get("target_taxon_name"))].append(r)
    keys = sorted(by, key=lambda k: (-len(by[k]), k))
    return {k: summarize(by[k]) for k in keys}


def tally(recs: list) -> dict:
    c = Counter(group_of(r.get("interaction_type")) for r in recs)
    return {g: c.get(g, 0) for g, _ in GROUPS}


def classify_target_side(rec: dict, specs: list):
    """鳥の側から見た記録の相手を、その土地の植物の照合表と比べる。[(plant, level, hit, by_path)]"""
    elems = path_elems(rec.get("target_taxon_path"))
    out = []
    for spec in specs:
        m = match_plant(rec.get("target_taxon_name"), elems, spec)
        if m:
            out.append((spec["plant"], m[0], m[1], m[2]))
    return out


def which_bird(name, elems, birds: list):
    """Q3: 相手の鳥の名前が、ゲームの鳥のどれに当たるか。
    返り値: (bird_id, 当たり方) 当たり方 = "data.py" / "異名:…" / "別種:…"。無ければ (None, None)。"""
    for b in birds:
        if is_taxon(name, elems, b["sci"]):
            return b["id"], "data.py"
    for b in birds:
        for syn in BIRD_SYNONYMS.get(b["id"], []):
            if is_taxon(name, elems, syn):
                return b["id"], "異名:" + syn
    for b in birds:
        for sp in SPLIT_SPECIES.get(b["id"], []):
            if is_taxon(name, elems, sp):
                return b["id"], "別種:" + sp
    return None, None


def load_subset(path: str):
    """抜き出した行を読む(1行ずつ)。(行番号, 列, 見出しの位置) を返す。"""
    with open(path, encoding="utf-8", errors="replace", newline="") as f:
        header = f.readline().rstrip("\r\n").split("\t")
        H = {h: i - 1 for i, h in enumerate(header)}   # 先頭の dumpLine をのぞいた位置
        for line in f:
            parts = line.rstrip("\r\n").split("\t")
            try:
                ln = int(parts[0])
            except ValueError:
                continue
            yield ln, parts[1:], H, len(header) - 1


def cmd_classify(args) -> int:
    raw = os.path.abspath(args.raw)
    out_dir = os.path.abspath(args.out)
    mod = load_data_module()
    birds = roster(mod)
    by_id = {b["id"]: b for b in birds}
    plants = mod.PLANTS
    manifest = read_json(os.path.join(raw, "api", "manifest.json"), {"queries": {}})
    dmeta = read_json(os.path.join(raw, "dump", "download.json"), {})
    subset = os.path.join(raw, "dump", "subset.tsv")
    if not os.path.exists(subset):
        print("写しの抜き出しが無い。先に dump を回すこと")
        return 1
    prev = read_json(PREV_CLASSIFIED, {})
    prev_mode = {}
    for v in prev.values():
        if isinstance(v, dict) and v.get("bird_sci"):
            prev_mode[v["bird_sci"]] = v.get("whole_mode")

    # ---- 組を用意する ----
    pairs = {}
    for b in birds:
        for spec in TARGETS[b["biome"]]:
            pid = spec["plant"]
            pairs[(b["id"], pid)] = Pair(b, pid, plants[pid], spec)

    # ---- 写しを読む(鳥の側・植物の側) ----
    d_obs = Counter()            # 鳥(または植物の名前)ごとの記録の数(向きを入れ替えた行も)
    d_agg = defaultdict(set)     # (相手の名前, 関係, こちらの名前) の組の数
    d_keys = defaultdict(Counter)  # 鳥 → 照合に当たった記録の鍵(API との突き合わせ)
    d_all = defaultdict(Counter)   # 鳥 → 全部の記録の鍵(API の行が写しにあるか)
    q3 = defaultdict(dict)       # plant_id → {(dump_line, flipped): rec}
    q3_obs = Counter()
    q3_agg = defaultdict(set)
    q3_all = defaultdict(Counter)  # 植物の名前 → 全部の記録の鍵
    others = other_bird_names(raw, birds)   # 鳥 → {別の名前: 種類}
    other_obs = Counter()          # (鳥, 別の名前) → 写しの記録の数
    bad_cols = 0
    refutes = Counter()
    qnames = q3_names()
    t0 = time.time()
    n_lines = 0
    for ln, cols, H, ncol in load_subset(subset):
        n_lines += 1
        if len(cols) != ncol:
            bad_cols += 1
            continue
        sname = cols[H["sourceTaxonName"]]
        tname = cols[H["targetTaxonName"]]
        spath = path_elems(cols[H["sourceTaxonPathNames"]])
        tpath = path_elems(cols[H["targetTaxonPathNames"]])
        line_text = sname + "|" + tname + "|" + cols[H["sourceTaxonPathNames"]] + "|" + \
            cols[H["targetTaxonPathNames"]]
        arg = cols[H["argumentTypeId"]] if "argumentTypeId" in H else ""
        # 鳥の別の名前(data.py の学名に当たらない側だけ。本体とは別に数える)
        for bid, names in others.items():
            b = by_id[bid]
            for other, kind in names.items():
                if other not in line_text:
                    continue
                for flip, (nm, el) in ((False, (sname, spath)), (True, (tname, tpath))):
                    if is_taxon(nm, el, b["sci"]) or not is_other_name(nm, el, other):
                        continue
                    rec = dump_record(cols, H, ln, flip)
                    other_obs[(bid, other)] += 1
                    for pid, level, hit, by_path in classify_target_side(rec, TARGETS[b["biome"]]):
                        r = dict(rec)
                        r["match"] = {"level": level, "name": hit, "by_path": by_path}
                        r["bird_name_match"] = {"name": other, "kind": kind}
                        pairs[(bid, pid)].other[level].append(r)
        # 鳥の側から(Q1・Q2)
        for b in birds:
            if b["sci"] not in line_text:
                continue
            for flip, (nm, el) in ((False, (sname, spath)), (True, (tname, tpath))):
                if not is_taxon(nm, el, b["sci"]):
                    continue
                rec = dump_record(cols, H, ln, flip)
                d_obs[b["sci"]] += 1
                d_agg[b["sci"]].add((rec["source_taxon_name"], rec["interaction_type"],
                                     rec["target_taxon_name"]))
                d_all[b["sci"]][xkey(rec)] += 1
                if arg and "refute" in arg.lower():
                    refutes[b["sci"]] += 1
                for pid, level, hit, by_path in classify_target_side(rec, TARGETS[b["biome"]]):
                    r = dict(rec)
                    r["match"] = {"level": level, "name": hit, "by_path": by_path}
                    pairs[(b["id"], pid)].add(level, r)
                    d_keys[(b["id"], pid, level)][xkey(r)] += 1
        # 植物の側から(Q3)
        for pid, pname in qnames:
            if pname not in line_text:
                continue
            for flip, (nm, el) in ((False, (sname, spath)), (True, (tname, tpath))):
                if not is_taxon(nm, el, pname):
                    continue
                rec = dump_record(cols, H, ln, flip)
                q3_obs[pname] += 1
                q3_agg[pname].add((rec["source_taxon_name"], rec["interaction_type"],
                                   rec["target_taxon_name"]))
                q3_all[pname][xkey(rec)] += 1
                q3[pid][(ln, flip)] = rec
    print("写しの抜き出し %d 行を読んだ(%.0f 秒、列の数が合わない行 %d)" % (
        n_lines, time.time() - t0, bad_cols))

    # ---- API の結果(件数と、取り方の確かめ) ----
    def api_meta(kind, name, mode):
        return manifest["queries"].get("%s|%s|%s" % (kind, name, mode)) or {}

    def all_rows_check(rows, dump_counter) -> dict:
        """API の観察の行が、写しから作った記録に何件あるか(鍵で突き合わせる)。"""
        a = Counter(xkey(api_record(r)) for r in rows)
        found = sum(min(n, dump_counter.get(k, 0)) for k, n in a.items())
        return {"api_rows": len(rows), "api_rows_found_in_dump": found,
                "api_rows_not_in_dump": len(rows) - found,
                "dump_rows": sum(dump_counter.values()),
                "dump_rows_not_in_api": sum(dump_counter.values()) - found}

    api_check = {}
    for b in birds:
        mo = api_meta("bird", b["sci"], "obs")
        if "rows" not in mo:
            continue
        rows = rows_of(os.path.join(raw, mo["file"]))
        rows_check = all_rows_check(rows, d_all[b["sci"]])
        keys = defaultdict(Counter)
        recs_by = defaultdict(list)
        for row in rows:
            rec = api_record(row)
            for pid, level, hit, by_path in classify_target_side(rec, TARGETS[b["biome"]]):
                r = dict(rec)
                r["match"] = {"level": level, "name": hit, "by_path": by_path}
                keys[(pid, level)][xkey(r)] += 1
                recs_by[(pid, level, xkey(r))].append(r)
        only_api, only_dump, both = 0, 0, 0
        for spec in TARGETS[b["biome"]]:
            pid = spec["plant"]
            for level in ("S", "G", "F_only", "X"):
                a = keys.get((pid, level), Counter())
                dk = d_keys.get((b["id"], pid, level), Counter())
                for k, n in a.items():
                    miss = n - dk.get(k, 0)
                    both += min(n, dk.get(k, 0))
                    if miss > 0:
                        only_api += miss
                        # API にだけある記録は、印を付けて足す
                        for r in recs_by[(pid, level, k)][:miss]:
                            r["api_only"] = True
                            pairs[(b["id"], pid)].add(level, r)
                for k, n in dk.items():
                    only_dump += max(0, n - a.get(k, 0))
        # 照合に当たった記録: 両方に / API にだけ / 写しにだけ。API が 1024 行で切れて
        # いる鳥では、「写しにだけ」は API が返さなかった分(当然ある)
        api_check[b["id"]] = {"api_capped": bool(mo.get("capped")),
                              "matched_in_both": both, "only_in_api": only_api,
                              "only_in_dump": only_dump,
                              "all_rows": rows_check}

    # ---- 組ごとにまとめる ----
    classified = {}
    per_plant = defaultdict(lambda: {lv: Counter() for lv in ("S", "G", "F_only", "X")})
    per_plant_birds = defaultdict(lambda: {lv: defaultdict(set) for lv in ("S", "G", "F_only", "X")})
    for (bid, pid), p in pairs.items():
        b = p.bird
        mo, ma = api_meta("bird", b["sci"], "obs"), api_meta("bird", b["sci"], "agg")
        groups = {lv: tally(p.recs[lv]) for lv in ("S", "G", "F_only", "X")}
        for lv in groups:
            for g, n in groups[lv].items():
                per_plant[pid][lv][g] += n
                if n:
                    per_plant_birds[pid][lv][g].add(bid)
        api_mode = None
        if "rows" in mo and "rows" in ma:
            api_mode = "obs%d+agg%d" % (mo["rows"], ma["rows"])
            if mo.get("capped") or ma.get("capped"):
                api_mode += "(1024 行で切れた)"
        classified["%s|%s" % (bid, pid)] = {
            "bird": b["name"], "bird_sci": b["sci"], "bird_id": bid,
            "plant": p.plant.get("name"), "plant_sci": p.plant.get("scientific"),
            "plant_id": pid, "biome": b["biome"],
            "cat": pair_cat(groups),
            "whole_mode": "obs%d+agg%d" % (d_obs[b["sci"]], len(d_agg[b["sci"]])),
            "whole_mode_api": api_mode,
            "whole_mode_2026_11_30": prev_mode.get(b["sci"]),
            "by_group": {lv: groups[lv] for lv in ("S", "G", "F_only")},
            "S": grouped(p.recs["S"]),
            "G": grouped(p.recs["G"]),
            "F_only": grouped(p.recs["F_only"]),
            "excluded_species": grouped(p.recs["X"]),
            "only_in_unfiltered": [],
            "api_check": api_check.get(bid),
            "records": {lv: [compact(r) for r in p.recs[lv]] for lv in ("S", "G", "F_only", "X")},
            # data.py の学名ではない名前での記録(本体の数・cat には入れていない)
            "other_names": {
                "names": {nm: {"kind": kind, "rows_in_dump": other_obs[(bid, nm)]}
                          for nm, kind in sorted((others.get(bid) or {}).items())},
                "by_group": {lv: tally(p.other[lv]) for lv in ("S", "G", "F_only", "X")},
                "S": grouped(p.other["S"]), "G": grouped(p.other["G"]),
                "F_only": grouped(p.other["F_only"]), "excluded_species": grouped(p.other["X"]),
                "records": {lv: [compact(r) for r in p.other[lv]] for lv in ("S", "G", "F_only", "X")},
            },
        }

    # ---- Q3(植物の側から) ----
    q3_out = {}
    matched_lines = defaultdict(set)   # (bird_id, plant_id) → Q1・Q2 で当たった写しの行
    for (bid, pid), p in pairs.items():
        for lv in ("S", "G", "F_only", "X"):
            for r in p.recs[lv]:
                if r.get("dump_line") is not None:
                    matched_lines[(bid, pid)].add(r["dump_line"])
    for biome in ("kyoto", "charlotte"):
        biome_birds = [b for b in birds if b["biome"] == biome]
        other_birds = [b for b in birds if b["biome"] != biome]
        for spec in TARGETS[biome]:
            pid = spec["plant"]
            game = defaultdict(list)
            other = defaultdict(list)
            n_aves = 0
            for (ln, flip), rec in sorted(q3[pid].items()):
                elems = path_elems(rec.get("target_taxon_path"))
                aves = "Aves" in elems
                bid, how = which_bird(rec.get("target_taxon_name"), elems, biome_birds)
                if not aves and not bid:
                    continue
                n_aves += 1
                r = dict(rec)
                # 鳥の側から見た関係(eatenBy → eats など)
                r["bird_side_interaction_type"] = invert(rec.get("interaction_type"))
                if bid and not how.startswith("別種"):
                    r["bird_match"] = how
                    r["in_q1q2"] = ln in matched_lines[(bid, pid)]
                    game[bid].append(r)
                else:
                    ob, ohow = which_bird(rec.get("target_taxon_name"), elems, other_birds)
                    r["note"] = (how if bid else
                                 ("ゲームの鳥(別の土地: %s)" % ob if ob else None))
                    other[rec.get("target_taxon_name") or "(名前なし)"].append(r)
            api_q = {}
            for nm in spec["species"]:
                mo, ma = api_meta("plant", nm, "obs"), api_meta("plant", nm, "agg")
                api_q[nm] = {
                    "api": ("obs%s+agg%s" % (mo.get("rows"), ma.get("rows"))
                            + ("(1024 行で切れた)" if mo.get("capped") or ma.get("capped") else "")),
                    "dump": "obs%d+agg%d" % (q3_obs[nm], len(q3_agg[nm])),
                }
                # API の行(切れていればその分だけ)を写しと突き合わせる。Aves の記録は別にも
                if "rows" in mo:
                    prow = rows_of(os.path.join(raw, mo["file"]))
                    api_q[nm]["api_capped"] = bool(mo.get("capped"))
                    api_q[nm]["all_rows"] = all_rows_check(prow, q3_all[nm])
                    a = Counter()
                    for row in prow:
                        if "Aves" in path_elems(row.get("target_taxon_path")):
                            a[xkey(api_record(row))] += 1
                    dk = Counter(xkey(r) for k, r in q3[pid].items()
                                 if is_taxon(r.get("source_taxon_name"),
                                             path_elems(r.get("source_taxon_path")), nm)
                                 and "Aves" in path_elems(r.get("target_taxon_path")))
                    api_q[nm]["aves_api"] = sum(a.values())
                    api_q[nm]["aves_dump"] = sum(dk.values())
                    api_q[nm]["aves_only_in_api"] = sum(max(0, n - dk.get(k, 0)) for k, n in a.items())
                    api_q[nm]["aves_only_in_dump"] = sum(max(0, n - a.get(k, 0)) for k, n in dk.items())
            gb = {}
            for bid, recs in sorted(game.items()):
                bside = [dict(r, interaction_type=r["bird_side_interaction_type"]) for r in recs]
                gb[bid] = {"bird": by_id[bid]["name"], "bird_sci": by_id[bid]["sci"],
                           "how": sorted({r["bird_match"] for r in recs}),
                           "n": len(recs), "by_group": tally(bside),
                           "in_q1q2": sum(1 for r in recs if r["in_q1q2"]),
                           "q3_only": sum(1 for r in recs if not r["in_q1q2"]),
                           "summary": grouped(bside),
                           "records": [compact(r) for r in recs]}
            ob = {}
            for nm, recs in sorted(other.items(), key=lambda kv: (-len(kv[1]), kv[0])):
                bside = [dict(r, interaction_type=r["bird_side_interaction_type"]) for r in recs]
                ob[nm] = {"n": len(recs), "path": recs[0].get("target_taxon_path"),
                          "note": sorted({r["note"] for r in recs if r.get("note")}),
                          "by_group": tally(bside), "summary": grouped(bside),
                          "records": [compact(r) for r in recs]}
            q3_out[pid] = {"plant": plants[pid].get("name"), "plant_sci": plants[pid].get("scientific"),
                           "biome": biome, "query_names": spec["species"], "counts": api_q,
                           "aves_records": n_aves, "game_birds": gb, "other_birds": ob}

    # ---- まとめて書く ----
    meta = {
        "made": now_iso(),
        "tool": "tools/globi_bird_plant_pull.py",
        "request": PROPOSAL + " §5(Q1〜Q3)。分け方は §6 の参考。足す・足さないの判断はしない",
        "how": [
            "GloBI の API(/interaction)は 2026-12-23 時点で limit・offset を受け付けず、1回 1024 行で切れる。"
            "11/30 のようなページ送りで全件は取れない。",
            "全件は GloBI が公開している全件の写し(interactions.tsv.gz)から作った。鳥(または植物)が"
            "相手の側にある行は、向きを入れ替えて(eatenBy → eats など)こちらの側から読む(API と同じ)。",
            "名前の照合は手元で、名前の文字列と分類の経路の両方で見た。サーバーの絞り込み(targetTaxon・"
            "interactionType)は使っていない。",
            "API にも鳥ごと・植物ごとに1回ずつ問い合わせた(観察ごと+まとめ。11/30 と同じ数え方)。"
            "API の観察の行は全部(1024 行で切れた分も)写しと突き合わせた(api_check・all_rows)。"
            "API にだけある記録は api_only を付けて足した。",
            "置き場の写しは 2026-12-24 に差し替わり、API の中身も同じころ新しくなった(出典の "
            "「Accessed … on 23 Dec 2026」)。写しと API は同じ版どうしで比べるため、API は写しと同じ日に"
            "問い合わせ直した(12/23 の API の結果は、生の記録の api_2026-12-23_old_build に残した)。",
            "件数: whole_mode = 写しから数えた 観察ごとの記録の数+(相手の名前・関係・こちらの名前)の組の数"
            "(API の「まとめ」に当たる)。whole_mode_api = API の行数。",
            "S・G・F_only の n は記録の数だけ(11/30 の n は、観察の行に「まとめ」の行が足してあった)。",
            "excluded_species: 属の記録に数えない種(Camellia japonica・Magnolia grandiflora)。"
            "今の組の出典に足せるかもしれないので、記録だけ残す(この4種の根拠には使わない)。",
            "one_site: iNaturalist の同じ1地点(44.2542491,-73.1240077)の記録の数(§6 の4)。",
            "生の記録(API の応答・写しの抜き出し)はリポジトリの外(スクラッチ)に置いた。",
        ],
        "targets": TARGETS,
        "relation_groups": {g: label for g, label in GROUPS},
        "relation_group_members": {
            "eat": ["eats", "preysOn"], "flower": ["visitsFlowersOf", "pollinates"],
            "disperse": ["dispersalVectorOf"], "other": "上のほか全部(visits・interactsWith・mutualistOf など)"},
        "dump": {"url": DUMP_URL, "head": dmeta.get("head"), "head_at": dmeta.get("head_at"),
                 "download": {k: v for k, v in (dmeta.get("download") or {}).items() if k != "headers"},
                 "size_check": dmeta.get("size_check"),
                 "notes": dmeta.get("notes") or [],
                 "scan": {k: v for k, v in (dmeta.get("scan") or {}).items()}},
        "api_cap": CAP,
        "api_queries": sorted(manifest["queries"].values(), key=lambda q: q.get("started") or ""),
        "bird_counts": {b["id"]: {
            "bird": b["name"], "bird_sci": b["sci"], "biome": b["biome"],
            "dump": "obs%d+agg%d" % (d_obs[b["sci"]], len(d_agg[b["sci"]])),
            "api_obs": api_meta("bird", b["sci"], "obs").get("rows"),
            "api_agg": api_meta("bird", b["sci"], "agg").get("rows"),
            "api_capped": bool(api_meta("bird", b["sci"], "obs").get("capped")),
            "2026_11_30": prev_mode.get(b["sci"]),
            "refuted_rows": refutes.get(b["sci"], 0),
            "other_names": {nm: {"kind": kind, "rows_in_dump": other_obs[(b["id"], nm)]}
                            for nm, kind in sorted((others.get(b["id"]) or {}).items())},
        } for b in birds},
        "per_plant": {pid: {lv: {"records": dict(per_plant[pid][lv]),
                                 "birds": {g: sorted(v) for g, v in per_plant_birds[pid][lv].items()}}
                            for lv in ("S", "G", "F_only", "X")}
                      for pid in per_plant},
        "subset_lines": n_lines, "subset_bad_rows": bad_cols,
    }
    os.makedirs(out_dir, exist_ok=True)
    result = {"_meta": meta}
    result.update(classified)
    result["_q3"] = q3_out
    write_json(os.path.join(out_dir, "classified.json"), result)
    with open(os.path.join(out_dir, "report.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write(render_report(meta, classified, q3_out, by_id))
    print("書いた: %s" % out_dir)
    return 0


# ===========================================================================
# report.txt
# ===========================================================================

def _fmt_counter(d: dict, k: int = 4) -> str:
    items = list(d.items())[:k]
    return "{" + ", ".join("%r: %d" % (a, b) for a, b in items) + "}"


def _group_line(level: str, kind: str, summ: dict) -> str:
    """11/30 の report.txt と同じ書き方の1行(関係ごとに上位5つ)。"""
    keys = list(summ)[:5]
    head = "; ".join("%sx%d" % (k, summ[k]["n"]) for k in keys)
    src, part, locs = Counter(), Counter(), Counter()
    one = 0
    for k in summ:
        src.update(summ[k]["sources"])
        part.update({a: b for a, b in summ[k]["parts"].items()})
        locs.update(summ[k]["locs"])
        one += summ[k]["one_site"]
    more = len(summ) - len(keys)
    tail = " (ほか %d 件の名前)" % more if more > 0 else ""
    site = " [1地点 %d]" % one if one else ""
    return "     %-6s %-8s %s%s || src=%s part=%s loc=%s%s" % (
        level, kind, head, tail, _fmt_counter(dict(src.most_common())),
        _fmt_counter(dict(part.most_common())), list(dict(locs.most_common(3))), site)


def _rec_line(bird: str, r: dict) -> str:
    """記録1件を1行に(鳥・関係・相手・深さ・部位・出典・引用・場所・日付・印)。"""
    flags = []
    if is_one_site(r):
        flags.append("1地点")
    if r.get("api_only"):
        flags.append("API にだけ")
    m = r.get("match") or {}
    if m and m.get("by_path") is False:
        flags.append("名前だけで一致(経路なし)")
    cit = " ".join((r.get("reference_citation") or "").split())
    if len(cit) > 100:
        cit = cit[:100] + "…"
    flag_txt = (" [" + "・".join(flags) + "]") if flags else ""
    return "      %s  %s %s [%s] part=%s | %s | %s | %s | %s%s" % (
        bird, r.get("interaction_type"), r.get("target_taxon_name"), m.get("level", "?"),
        r.get("target_body_part") or "null", short_source(r), cit, loc_str(r),
        str(r.get("event_date") or "")[:10], flag_txt)


def notable_lines(classified: dict, q3: dict) -> list:
    """植物ごとに、目立つ記録を並べる(足す・足さないの判断はしない)。"""
    out = []
    by_plant = defaultdict(list)
    for v in classified.values():
        by_plant[v["plant_id"]].append(v)
    for pid, vs in by_plant.items():
        out.append("- %s %s" % (vs[0]["plant"], vs[0]["plant_sci"]))
        n0 = len(out)
        for v in vs:
            for lv in ("S", "G"):
                for r in v["records"][lv]:
                    if group_of(r.get("interaction_type")) in ("eat", "disperse"):
                        out.append(_rec_line(v["bird"], r))
                for r in ((v.get("other_names") or {}).get("records") or {}).get(lv, []):
                    if group_of(r.get("interaction_type")) in ("eat", "disperse"):
                        bm = r.get("bird_name_match") or {}
                        label = "%s(別の名前 %s・%s)" % (v["bird"], bm.get("name"), bm.get("kind"))
                        out.append(_rec_line(label, r))
        for v in vs:
            for k, s in v["S"].items():
                if s["group"] in ("flower", "other"):
                    out.append("      %s  %s x%d [S] src=%s loc=%s%s" % (
                        v["bird"], k, s["n"], _fmt_counter(s["sources"], 3), list(s["locs"])[:2],
                        " [1地点 %d]" % s["one_site"] if s["one_site"] else ""))
        q = q3.get(pid) or {}
        for bid, g in (q.get("game_birds") or {}).items():
            for r in g["records"]:
                if r.get("in_q1q2"):
                    continue
                rr = dict(r)
                rr["interaction_type"] = r.get("bird_side_interaction_type")
                rr["target_taxon_name"] = r.get("source_taxon_name")
                rr["target_body_part"] = r.get("source_body_part")
                rr["match"] = {"level": "Q3", "by_path": True}
                label = "%s(Q3 にだけ。記録の名前 %s)" % (g["bird"], r.get("target_taxon_name"))
                out.append(_rec_line(label, rr))
        if len(out) == n0:
            out.append("      (種・属の「食べる」「種を運ぶ」も、種の記録も、Q3 にだけある記録も無い)")
    out.append("- ついでに: 除く種(Camellia japonica・Magnolia grandiflora)の「食べる」"
               "(今の組の出典に足せるかもしれない。この4種の根拠には使わない)")
    m0 = len(out)
    for v in classified.values():
        for k, s in v["excluded_species"].items():
            if s["group"] == "eat":
                out.append("      %s  %s x%d src=%s part=%s loc=%s" % (
                    v["bird"], k, s["n"], _fmt_counter(s["sources"], 3),
                    _fmt_counter(s["parts"], 3), list(s["locs"])[:2]))
    if len(out) == m0:
        out.append("      (無い)")
    return out


def render_report(meta: dict, classified: dict, q3: dict, by_id: dict) -> str:
    L = []
    w = L.append
    w("GloBI 照合 — 食べる鳥のいない植物4種(%s §5 の Q1〜Q3)" % PROPOSAL)
    w("作成: %s  道具: %s" % (meta["made"], meta["tool"]))
    w("足す・足さないの判断はしていない(企画部が §6 で表にする)。")
    w("")
    w("== 0. 取り方 ==")
    for s in meta["how"]:
        w("- " + s)
    dl = meta["dump"].get("download") or {}
    hd = meta["dump"].get("head") or {}
    sc = meta["dump"].get("scan") or {}
    szc = meta["dump"].get("size_check") or {}
    w("- 写し: %s" % meta["dump"]["url"])
    w("    Last-Modified %s / ETag %s / %s バイト / 落とした %s〜%s(つなぎ直し %d 回)" % (
        hd.get("Last-Modified"), hd.get("ETag"), hd.get("Content-Length"), dl.get("started"),
        dl.get("finished"), max(0, len(dl.get("connections") or []) - 1)))
    w("    確かめ: 大きさ %s バイト(置き場 %s)= %s / gzip を最後まで読めた(CRC・長さ)= %s" % (
        szc.get("actual"), szc.get("expected"), "一致" if szc.get("ok") else "合わない",
        sc.get("gzip_read_to_end")))
    w("    全 %s 行(解凍して %s バイト。解凍したものはディスクに置かず流しながら読んだ)から、"
      "鳥43種・植物8つの名前を含む %s 行を抜き出した(%s)" % (
          sc.get("lines"), sc.get("uncompressed_bytes"), sc.get("kept"), sc.get("finished")))
    for n in meta["dump"].get("notes") or []:
        w("    " + n)
    w("")

    w("== 1. 鳥ごとの取れた件数(11/30 と比べる) ==")
    w("  写し = 観察ごとの記録+(組の数)。API = 1回の問い合わせの行数(1024 は上限で切れた)。")
    w("  %-4s %-14s %-30s %-22s %-14s %-24s %s" % ("土地", "鳥", "学名", "写し", "API", "11/30", "写し/11/30(観察)"))
    for bid, c in meta["bird_counts"].items():
        api = "%s+%s%s" % (c["api_obs"], c["api_agg"], "*" if c["api_capped"] else "")
        ratio = ""
        prev = c.get("2026_11_30")
        if prev and prev.startswith("obs"):
            try:
                p_obs = int(prev[3:].split("+")[0])
                d_obs = int(c["dump"][3:].split("+")[0])
                ratio = "%.2f" % (d_obs / p_obs) if p_obs else ""
            except ValueError:
                ratio = ""
        w("  %-4s %-14s %-30s %-22s %-14s %-24s %s" % (
            "ky" if c["biome"] == "kyoto" else "ch", c["bird"], c["bird_sci"], c["dump"], api,
            prev or "(11/30 は取っていない)", ratio))
    w("  * = API は 1024 行で切れた(全件は写しから)")
    w("")
    w("  API と写しの突き合わせ(鳥ごと。鍵 = 関係・相手の名前・データセット・出典・緯度経度・日付)")
    w("    全部の行: API の観察の行のうち写しにあった数 / 無かった数。写しの記録のうち API に無かった数")
    w("    照合に当たった記録(4種の種・属・科・除く種): 両方に / API にだけ / 写しにだけ")
    w("    API が 1024 行で切れた鳥(*)では、写しにだけある分は API が返さなかった分")
    seen = set()
    for key, v in classified.items():
        bid = v["bird_id"]
        if bid in seen or not v.get("api_check"):
            continue
        seen.add(bid)
        ac = v["api_check"]
        ar = ac.get("all_rows") or {}
        w("    %-14s%s 全部: API %d 行 → 写しに %d・無い %d / 写し %d 件(API に無い %d)"
          "  照合: 両方 %d・API にだけ %d・写しにだけ %d" % (
              v["bird"], "*" if ac["api_capped"] else " ", ar.get("api_rows", 0),
              ar.get("api_rows_found_in_dump", 0), ar.get("api_rows_not_in_dump", 0),
              ar.get("dump_rows", 0), ar.get("dump_rows_not_in_api", 0),
              ac["matched_in_both"], ac["only_in_api"], ac["only_in_dump"]))
    w("")

    w("== 2. 植物ごとの集計(記録の数。分け × 一致の深さ。()内は鳥の数) ==")
    labels = dict(GROUPS)
    for pid, pp in meta["per_plant"].items():
        sample = next(v for v in classified.values() if v["plant_id"] == pid)
        w("- %s %s(%s)" % (sample["plant"], sample["plant_sci"], "京都" if sample["biome"] == "kyoto" else "シャーロット"))
        w("    %-24s %s" % ("", "  ".join("%-12s" % labels[g] for g, _ in GROUPS)))
        for lv, name in (("S", "種(異名を含む)"), ("G", "属"), ("F_only", "科だけ"), ("X", "除く種(記録だけ)")):
            cells = []
            for g, _ in GROUPS:
                n = pp[lv]["records"].get(g, 0)
                nb = len(pp[lv]["birds"].get(g, []))
                cells.append("%-12s" % ("%d(%d)" % (n, nb)))
            w("    %-24s %s" % (name, "  ".join(cells)))
    w("")

    w("== 3. 組ごとの明細(11/30 と同じ書き方。[分け] 土地 鳥 <- 植物) ==")
    w("  分け: 1=種で食べる / 2G=属で食べる / 2F=科だけで食べる / 4=食べる以外だけ / 3=記録なし")
    order = {"1": 0, "2G": 1, "2F": 2, "4": 3, "3": 4}
    for key, v in sorted(classified.items(), key=lambda kv: (order[kv[1]["cat"]], kv[1]["biome"], kv[1]["plant_id"], kv[0])):
        w("[%s] %s %s <- %s (%s x %s)  写し %s / API %s / 11/30 %s" % (
            v["cat"], "ky" if v["biome"] == "kyoto" else "ch", v["bird"], v["plant"],
            v["bird_sci"], v["plant_sci"], v["whole_mode"], v["whole_mode_api"],
            v["whole_mode_2026_11_30"]))
        for lv in ("S", "G", "F_only", "excluded_species"):
            summ = v[lv]
            if not summ:
                continue
            for g, label in GROUPS:
                part = {k: s for k, s in summ.items() if s["group"] == g}
                if part:
                    w(_group_line("X" if lv == "excluded_species" else lv, g, part))
        api_only = sum(1 for lv in ("S", "G", "F_only", "X") for r in v["records"][lv] if r.get("api_only"))
        if api_only:
            w("     (API にだけあった記録 %d を足した)" % api_only)
    w("")

    w("== 3b. data.py の学名ではない名前での記録(本体の数・分けには入れていない) ==")
    w("  名前 = §5 の異名・別種の表と、API が同じ鳥に数えた名前(API の行の source_taxon_name)。")
    w("  写しでは、これらの名前の記録は data.py の学名の経路に入っていないことがある。")
    w("  鳥ごとの名前と、写しの記録の数:")
    for bid, c in meta["bird_counts"].items():
        if c.get("other_names"):
            w("    %-14s %s" % (c["bird"], "; ".join(
                "%s %d 件(%s)" % (nm, o["rows_in_dump"], o["kind"]) for nm, o in c["other_names"].items())))
    w("  4種との照合に当たった記録:")
    n_hit = 0
    for key, v in sorted(classified.items()):
        on = v.get("other_names") or {}
        if not any(on.get(lv) for lv in ("S", "G", "F_only", "excluded_species")):
            continue
        n_hit += 1
        who = sorted({"%s(%s)" % (r["bird_name_match"]["name"], r["bird_name_match"]["kind"])
                      for lv in ("S", "G", "F_only", "X") for r in on["records"][lv]})
        w("  %s %s <- %s  名前: %s" % ("ky" if v["biome"] == "kyoto" else "ch", v["bird"], v["plant"],
                                       "; ".join(who)))
        for lv in ("S", "G", "F_only", "excluded_species"):
            summ = on.get(lv) or {}
            for g, label in GROUPS:
                part = {k: s for k, s in summ.items() if s["group"] == g}
                if part:
                    w(_group_line("X" if lv == "excluded_species" else lv, g, part))
    if not n_hit:
        w("    (無い)")
    w("")

    w("== 4. Q3 植物の側から(相手の経路に Aves がある記録) ==")
    for pid, q in q3.items():
        w("- %s %s(%s)  名前: %s" % (q["plant"], q["plant_sci"], q["biome"], ", ".join(q["query_names"])))
        for nm, c in q["counts"].items():
            w("    %-22s 写し %s / API %s" % (nm, c["dump"], c["api"]))
            ar = c.get("all_rows")
            if ar:
                w("    %-22s 全部: API %d 行 → 写しに %d・無い %d / 写し %d 件(API に無い %d)"
                  "  Aves: API %d・写し %d(API にだけ %d・写しにだけ %d)" % (
                      "", ar["api_rows"], ar["api_rows_found_in_dump"], ar["api_rows_not_in_dump"],
                      ar["dump_rows"], ar["dump_rows_not_in_api"], c["aves_api"], c["aves_dump"],
                      c["aves_only_in_api"], c["aves_only_in_dump"]))
        w("    Aves の記録: %d" % q["aves_records"])
        if q["game_birds"]:
            w("    ゲームの鳥(同じ土地):")
            for bid, g in q["game_birds"].items():
                w("      %-14s %-26s %d 件(Q1・Q2 にもある %d / Q3 にだけ %d) 当たり方 %s  %s" % (
                    g["bird"], g["bird_sci"], g["n"], g["in_q1q2"], g["q3_only"], g["how"],
                    " ".join("%s=%d" % (labels[k], n) for k, n in g["by_group"].items() if n)))
                for k, s in list(g["summary"].items())[:6]:
                    w("          %s x%d  src=%s loc=%s%s" % (
                        k, s["n"], _fmt_counter(s["sources"], 3), list(s["locs"])[:2],
                        " [1地点 %d]" % s["one_site"] if s["one_site"] else ""))
        else:
            w("    ゲームの鳥(同じ土地): なし")
        if q["other_birds"]:
            w("    ゲームの鳥と一致しない名前(異名か、ゲームにいない鳥か。企画部が1件ずつ見る):")
            for nm, o in q["other_birds"].items():
                w("      %-34s %3d 件  %s  %s" % (
                    nm, o["n"], " ".join("%s=%d" % (labels[k], n) for k, n in o["by_group"].items() if n),
                    "; ".join(o["note"])))
    w("")

    w("== 5. 目立つ記録(判断はしない。企画部が §6 で見る) ==")
    w("  種・属の「食べる」「種を運ぶ」は全部。種の「花を訪れる」「そのほか」はまとめて。Q3 にだけある記録も")
    for line in notable_lines(classified, q3):
        w(line)
    w("")

    w("== 6. API への問い合わせ(URL・日時) ==")
    for q in meta["api_queries"]:
        w("  %s  %-5s %-6s %-30s rows=%s%s  %s" % (
            q.get("started"), q.get("kind"), q.get("mode"), q.get("name"), q.get("rows", "失敗"),
            "(切れた)" if q.get("capped") else "", q.get("url")))
    w("")
    return "\n".join(L) + "\n"


# ===========================================================================
# selftest(純粋な関数だけ。ネットワークに出ない)
# ===========================================================================

def cmd_selftest(args) -> int:
    sz = TARGETS["kyoto"][0]
    rm, sw, sm = TARGETS["charlotte"]
    plant_path = path_elems("Plantae | Tracheophyta | Magnoliopsida | Ericales | Theaceae | Camellia | Camellia sasanqua")
    checks = [
        (path_elems("A |  | B | C "), ["A", "B", "C"]),
        (is_taxon("Turdus migratorius migratorius", [], "Turdus migratorius"), True),
        (is_taxon("Turdus", ["Aves", "Turdus"], "Turdus migratorius"), False),
        (is_taxon("x", ["Aves", "Spinus tristis"], "Spinus tristis"), True),
        (invert("eatenBy"), "eats"), (invert("flowersVisitedBy"), "visitsFlowersOf"),
        (invert("hasDispersalVector"), "dispersalVectorOf"), (invert("interactsWith"), "interactsWith"),
        (group_of("preysOn"), "eat"), (group_of("pollinates"), "flower"),
        (group_of("dispersalVectorOf"), "disperse"), (group_of("visits"), "other"),
        (match_plant("Camellia sasanqua", plant_path, sz), ("S", "Camellia sasanqua", True)),
        (match_plant("Camellia sasanqua 'Yuletide'", [], sz), ("S", "Camellia sasanqua", False)),
        (match_plant("Thea sasanqua", [], sz), ("S", "Thea sasanqua", False)),
        (match_plant("Camellia japonica", ["Plantae", "Camellia", "Camellia japonica"], sz),
         ("X", "Camellia japonica", True)),
        (match_plant("Camellia × hiemalis", [], sz), ("G", "Camellia", False)),
        (match_plant("Camellia sinensis", ["Plantae", "Theaceae", "Camellia", "Camellia sinensis"], sz),
         ("G", "Camellia", True)),
        (match_plant("Thea vigintiduopunctata", ["Animalia", "Coccinellidae", "Thea"], sz), None),
        (match_plant("Stewartia", ["Plantae", "Theaceae", "Stewartia"], sz), ("F_only", "Theaceae", True)),
        (match_plant("Acer rubrum var. drummondii", [], rm), ("S", "Acer rubrum", False)),
        (match_plant("Acer saccharinum", ["Plantae", "Sapindaceae", "Acer", "Acer saccharinum"], rm),
         ("G", "Acer", True)),
        (match_plant("Aesculus", ["Plantae", "Sapindaceae", "Aesculus"], rm), ("F_only", "Sapindaceae", True)),
        (match_plant("Andromeda arborea", [], sw), ("S", "Andromeda arborea", False)),
        (match_plant("Andromeda polifolia", ["Plantae", "Ericaceae", "Andromeda", "Andromeda polifolia"], sw),
         ("F_only", "Ericaceae", True)),
        (match_plant("Vaccinium", ["Plantae", "Ericaceae", "Vaccinium"], sw), ("F_only", "Ericaceae", True)),
        (match_plant("Magnolia glauca", [], sm), ("S", "Magnolia glauca", False)),
        (match_plant("Magnolia grandiflora", [], sm), ("X", "Magnolia grandiflora", False)),
        (match_plant("Magnolia", ["Plantae", "Magnoliaceae", "Magnolia"], sm), ("G", "Magnolia", True)),
        (match_plant("Liriodendron tulipifera", ["Plantae", "Magnoliaceae", "Liriodendron"], sm),
         ("F_only", "Magnoliaceae", True)),
        (match_plant("Cornus florida", ["Plantae", "Cornaceae"], sm), None),
        (pair_cat({"S": {"eat": 0, "other": 2}, "G": {"eat": 1}, "F_only": {}}), "2G"),
        (pair_cat({"S": {}, "G": {}, "F_only": {"other": 1}}), "4"),
        (pair_cat({"S": {}, "G": {}, "F_only": {}}), "3"),
        (is_other_name("Zenaida", ["Aves", "Zenaida"], "Zenaida"), True),
        (is_other_name("Zenaida asiatica", ["Aves", "Zenaida", "Zenaida asiatica"], "Zenaida"), False),
        (is_other_name("Picoides pubescens medianus", [], "Picoides pubescens"), True),
        (num5("44.2542491"), "44.25425"),
        (is_one_site({"latitude": 44.2542491, "longitude": -73.1240077}), True),
        (xkey({"interaction_type": "eats", "target_taxon_name": "Acer", "latitude": "1"})[4], "1.00000"),
    ]
    bad = 0
    for i, (got, want) in enumerate(checks):
        if got != want:
            bad += 1
            print("NG %d: %r != %r" % (i, got, want))
    birds = [{"id": "american_goldfinch", "sci": "Spinus tristis"},
             {"id": "shijukara", "sci": "Parus minor"}]
    for name, want in (("Carduelis tristis", ("american_goldfinch", "異名:Carduelis tristis")),
                       ("Spinus tristis", ("american_goldfinch", "data.py")),
                       ("Parus major", ("shijukara", "別種:Parus major")),
                       ("Pinicola enucleator", (None, None))):
        got = which_bird(name, [], birds)
        if got != want:
            bad += 1
            print("NG which_bird %s: %r != %r" % (name, got, want))
    print("selftest: %d 件中 NG %d" % (len(checks) + 4, bad))
    return 1 if bad else 0


def main(argv=None) -> int:
    try:
        sys.stdout.reconfigure(errors="replace")
    except AttributeError:
        pass
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    a = sub.add_parser("api", help="API に鳥43種・植物8つを問い合わせる")
    a.add_argument("--raw", required=True)
    a.add_argument("--only", default="", help="学名をカンマ区切り(試すとき)")
    a.add_argument("--force", action="store_true")
    d = sub.add_parser("dump", help="全件の写しを落として、名前を含む行を抜き出す")
    d.add_argument("--raw", required=True)
    d.add_argument("--force", action="store_true", help="手元の写しと途中のファイルを消して取り直す")
    d.add_argument("--rescan", action="store_true", help="抜き出しだけやり直す")
    d.add_argument("--keep-old", action="store_true",
                   help="置き場の写しが差し替わっていても、手元の取り終えた写しを使う")
    d.add_argument("--part-last-modified", default="",
                   help="控えの無い途中のファイルの元の Last-Modified(確かめた値を渡す)")
    c = sub.add_parser("classify", help="手元で照合して classified.json と report.txt を書く")
    c.add_argument("--raw", required=True)
    c.add_argument("--out", default=OUT_DIR)
    sub.add_parser("selftest", help="照合の関数を確かめる(ネットワークに出ない)")
    args = ap.parse_args(argv)
    return {"api": cmd_api, "dump": cmd_dump, "classify": cmd_classify,
            "selftest": cmd_selftest}[args.cmd](args)


if __name__ == "__main__":
    sys.exit(main())
