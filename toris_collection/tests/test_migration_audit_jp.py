"""
test_migration_audit_jp.py - 「英語を選んでいる人に日本語が漏れる」判定の見張り(issue #179)

実行: python toris_collection/tests/test_migration_audit_jp.py (pytest でも可。stdlib のみ)

`tools/migration_audit.py` の `jp_leaks()` に作り物の Dart ソースを渡して確かめる:
  1. 分岐している行(`ja ? ..` / `_ja ? ..` / `if (ja) {..}` の中 / 日本語側だけの表)は誤検知しない。
  2. **わざと壊すと落ちる**: 分岐の無い日本語、`ja` という語が近くに有るだけの行、
     else 側(英語側)に書いた日本語、使い道の分岐が無い日本語表は、ちゃんと指摘する。
  3. 実在の Dart(`toris_app/lib`)がいま合格する。
"""
import os
import sys

HERE = os.path.dirname(__file__)
sys.path.insert(0, os.path.join(HERE, "..", "..", "tools"))

import migration_audit as ma  # noqa: E402


def leaks(src: str, rel: str = "toris_app/lib/garden/x.dart"):
    return ma.jp_leaks(rel, src.splitlines(keepends=True))


def test_guarded_forms_pass():
    assert leaks("final ja = L10n.lang.value == Lang.ja;\nfinal s = ja ? 'こんにちは' : 'Hello';\n") == []
    assert leaks("bool get _ja => L10n.lang.value == Lang.ja;\nString f() => _ja ? '庭' : 'Garden';\n") == []
    assert leaks("String f() => _ja\n    ? '庭の歩み'\n    : 'Garden walk';\n") == []
    assert leaks("final b = _ja ? '・' : '· ';\n") == []


def test_if_ja_block_passes_even_when_long():
    body = "".join(f"  final l{i} = 1;\n" for i in range(12))
    src = ("String f(bool ja) {\n  if (ja) {\n" + body +
           "    return 'いまの庭では、つながっています。';\n  }\n  return 'English';\n}\n")
    assert leaks(src) == []


def test_ja_only_table_passes_only_when_all_uses_are_guarded():
    ok = ("const _candJa = ['モモ', 'ソラ'];\nconst _candEn = ['Momo', 'Sora'];\n"
          "List<String> f() {\n  final list = L10n.lang.value == Lang.ja ? _candJa : _candEn;\n  return list;\n}\n")
    assert leaks(ok) == []
    bad = ("const _candJa = ['モモ', 'ソラ'];\n"
           "List<String> f() {\n  return _candJa;\n}\n")
    assert [t for _, t in leaks(bad)] == ["モモ", "ソラ"]


def test_data_match_is_not_display():
    assert leaks("bool f(String name) => name.contains('水田');\n") == []


def test_breaking_it_is_caught():
    # 分岐が無い日本語(今回の実漏れ markLine と同じ形)
    assert [t for _, t in leaks("String line(String k) => '・$k';\n")] == ["・$k"]
    # `ja` という語が近くに有るだけ(分岐ではない)
    assert leaks("final ja = true;\nfinal s = 'こんにちは';\n") != []
    # 分岐から離れた所に書いた日本語(else 側の取り違えは構文では見分けられない。
    # それは英語ロケールで実際に文字を出す Dart の試験 `english_no_japanese_test.dart` が見る)
    assert leaks("final s = ja\n    ? 'Hello'\n    : 'Hello';\n\n\n\n\n\nfinal t = 'こんにちは';\n") != []
    # 辞書の外の if (!ja) 以外のブロック
    assert leaks("String f(bool x) {\n  if (x) {\n    return '庭';\n  }\n  return 'a';\n}\n") != []


def test_dictionary_file_is_exempt():
    assert leaks("const m = {'a': '庭'};\n", rel="toris_app/lib/i18n.dart") == []


def test_real_app_sources_pass():
    problems = [p for p in ma.screen_audit() if "日本語が漏れる" in p]
    assert problems == [], "\n".join(problems[:10])


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_") and callable(fn):
            fn()
            print("ok", name)
