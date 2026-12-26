"""鳥と植物のつながりの「食べる部位」(実・種・蜜・芽)をアプリ用の小さな JSON に書き出す(issue #73)。

出典は `toris_collection/data_sources/bird_plant_links.json`(GloBI・文献で裏取り済み)。
部位が分からない組(part = null)は書かない = アプリは「食べに来た」とだけ言い、部位を足さない。
`py -3 tools/bird_plant_parts_to_app.py`(GitHub の上では python)で `toris_app/assets/data/bird_plant_parts.json` を書く。
`--check` なら書かずに、いまのファイルが出典と一致しているかだけを見る(一致しなければ 1 で終わる)。
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "toris_collection" / "data_sources" / "bird_plant_links.json"
DST = ROOT / "toris_app" / "assets" / "data" / "bird_plant_parts.json"
ALLOWED = {"fruit", "seed", "nectar", "bud"}


def build() -> dict:
    links = json.loads(SRC.read_text(encoding="utf-8"))["links"]
    out = {}
    for l in links:
        part = l.get("part")
        if part in ALLOWED:
            out[f"{l['bird']}|{l['plant']}"] = part
    return dict(sorted(out.items()))


def render(d: dict) -> str:
    return json.dumps(d, ensure_ascii=False, indent=1) + "\n"


if __name__ == "__main__":
    text = render(build())
    if "--check" in sys.argv:
        ok = DST.exists() and DST.read_text(encoding="utf-8") == text
        print("OK" if ok else "DIFF: python tools/bird_plant_parts_to_app.py を回す")
        sys.exit(0 if ok else 1)
    DST.write_text(text, encoding="utf-8")
    print(f"wrote {DST} ({len(build())} pairs)")
