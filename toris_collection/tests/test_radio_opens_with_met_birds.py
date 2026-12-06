"""
test_radio_opens_with_met_birds.py - 会った鳥がいる土地でラジオを開いても落ちない(2026-12-03)

実行: python3 toris_collection/tests/test_radio_opens_with_met_birds.py
または: pytest toris_collection/tests/test_radio_opens_with_met_birds.py
依存: streamlit(アプリと同じ)。AppTest でラジオの部品だけをヘッドレスに描く。

## なぜ
`radio.render_radio` の開始前の画面(鳥のチップ+「コレクション N 羽」)で、
`len(observed_in_biome)` と**関数名**を数えていた。2026-08-21 に変数名を
`observed_in_biome_ids` に変えたときの取り残しで、会った鳥がいる土地でラジオを開くと
TypeError で落ちていた。鳴き声のキー(xeno-canto)がある環境でだけ、この行まで来る。

ここでは鳴き声のキーがある状態を差し替えで作る(開始前の画面はネットにつながない)ので、
キーの無い環境でも回せる。
"""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

from streamlit.testing.v1 import AppTest  # noqa: E402

_APP_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))


# ⚠️ この関数の中は **ASCII だけ**で書く。AppTest.from_function は関数の中身を一時ファイルに
# 書き出して読み直すが、Windows では既定の文字コードで書かれて UTF-8 で読めず、
# **何も描かずに例外も記録しない**(at.exception が空のまま通ってしまう)。
# だから下の試験は「例外が無い」だけでなく「コレクション N 羽が出ている」まで見る。
# 中の _KeyIsSet は、鳴き声のキーがある状態の差し替え(開始前の画面までは音を取りに行かない)。
def _radio_script(app_dir, biome, met):
    import sys as _sys
    if app_dir not in _sys.path:
        _sys.path.insert(0, app_dir)
    import data as _data
    import radio as _radio

    class _KeyIsSet:
        @staticmethod
        def is_enabled():
            return True

    _radio.xc_client = _KeyIsSet()
    observed = {b: {"count": 2, "first": "2026-12-01", "last": "2026-12-02"} for b in met}
    _radio.render_radio(biome_id=biome, observed=observed, birds_data=_data.BIRDS)


def _run(biome, met):
    at = AppTest.from_function(_radio_script, args=(_APP_DIR, biome, met), default_timeout=60)
    at.run()
    return at


def test_radio_opens_in_charlotte_with_met_birds():
    at = _run("charlotte", ["blue_jay", "northern_cardinal"])
    assert not at.exception, [str(e.value) for e in at.exception]
    text = " ".join(str(m.value) for m in at.markdown)
    assert "Collection: 2 birds" in text or "コレクション 2 羽" in text, text[:300]


def test_radio_opens_in_kyoto_with_met_birds():
    at = _run("kyoto", ["shijukara", "mejiro", "uso"])
    assert not at.exception, [str(e.value) for e in at.exception]
    text = " ".join(str(m.value) for m in at.markdown)
    assert "Collection: 3 birds" in text or "コレクション 3 羽" in text, text[:300]


if __name__ == "__main__":
    test_radio_opens_in_charlotte_with_met_birds()
    test_radio_opens_in_kyoto_with_met_birds()
    print("OK: 会った鳥がいる土地でラジオを開いても落ちない")
