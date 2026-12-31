# migration_audit 指摘108件の分類と、英語画面への日本語漏れ(issue #179)

2026-12-31 / 開発部 / 承認: CEO の自律エンハンス委任(2026-12-27「全部go」)の範囲。

## 結論

- 108件を**1件ずつ読んで分類した**。実際に英語画面へ日本語が出る**実漏れは1件**(`markLine` の全角中黒「・」)。
- 残り107件は、英語の人には出ない行(誤検知)だった。**audit の判定が古かった**のが原因。
- 実漏れ1件を直し、判定の前提を実態に合わせて直し、**画面の日本語漏れの指摘は108 → 0**。
- audit 全体はまだ rc=1。**素材台帳の22件(下記)が別に残っている**。これは今回の108件とは別物で、触っていない。

## 1. 一次情報(audit の判定基準)

`tools/migration_audit.py` の `screen_audit()`。`toris_app/lib/**/*.dart` の文字列リテラルに日本語(ひらがな・カタカナ・漢字)があれば指摘。
辞書 `i18n.dart` と、**元の式 `L10n.lang.value == Lang.ja` が数行以内に文字どおりある行**だけを許していた。

現在の develop で数え直した結果: **画面の指摘 108件**(日本語漏れ判定107 + データ1)。#164 の報告と**一致**(差0)。
ファイル別(日本語漏れ判定107): regulars.dart 35 / garden_walk.dart 12 / walk_card.dart 9 / milestone_card.dart 8 /
connection_garden.dart 6 / elapsed_marks.dart 6 / why_came.dart 6 / arrival_beats.dart 4 / popups.dart 4 / postcard.dart 4 /
elapsed_card.dart 3 / guide_page.dart 3 / plant_ledger.dart 2 / plant_season.dart 2 / plant_niche.dart 1 /
species_milestone.dart 1 / stopped_milestone.dart 1。データ1: `bird_plant_parts.json` が差分テスト側に無い。

## 2. 分類(前後の数字)

| 区分 | 件数 | 中身 |
|---|---|---|
| (a) 実漏れ | **1箇所**(リテラル2) | `regulars.dart` `markLine`: 英語でも行頭に全角の中黒「・」が出る(図鑑の常連さんの節目の行) |
| (b) 日本語で正しい | 0 | (日本語側の文言はすべて(c)に含まれる。独立の(b)は無し) |
| (c) 判定の誤検知 | **106件** | 下の4種 |
| (d) 判定が日本語ではないデータの指摘 | 1件 | `bird_plant_parts.json` が fixtures に無い |

(c) の4種:
1. **別名で分岐している行 約89件**: `final ja = L10n.lang.value == Lang.ja;` / `bool get _ja => ...` に一度受けて
   `ja ? '日本語' : 'English'` と書く。同じ条件なのに、判定は元の式の文字どおりの一致しか見ていなかった。(arrival_beats, connection_garden, elapsed_*, garden_walk, guide_page, milestone_card, plant_ledger, popups, postcard, walk_card, species/stopped_milestone, regulars の大半)
2. **`if (ja) { ... }` ブロックの中 2件**: `why_came.dart` の、行数が多くて4行では届かない所。
3. **日本語側だけの表 14件**: `_candJa`(名前候補8)・`keeperTitle` の `ja` 配列(6)。使う所はすべて `ja ? ... : ...` の中。
4. **表示ではない文字 3件**: `plant_niche.dart` の `name.contains('水田')`(`plants.json` の日本語名との照合。画面には出ない)1件、
   `plant_season.dart` の `kSeasonExcluded` の理由文2件(画面に出ない。画面は `t('Evergreen: looks the same all year')`。試験が長さだけ見る)。

**英語ロケールで実際に文字を出して確かめた**(`toris_app/test/english_no_japanese_test.dart`): 上の(c)は、構文の読みだけでなく実際の出力で日本語が出ないことを確認。

## 3. 直したもの

- (a) `markLine` の行頭の印を `_ja ? '・' : '· '` に。**日本語は従来どおり「・」**(試験で固定)。英語の文言の意味・数字・条件は変えていない。
- (c) 判定 `jp_leaks()` を、**別名の分岐・`if (ja)` ブロック・日本語側だけの表(使う所が全部分岐のときだけ)・`.contains('…')` の照合**を認めるように直した。
  認めないもの: 分岐の無い行、`ja` という語が近くに有るだけの行、分岐から離れた日本語、使い道に分岐が無い日本語表。
  → 理由: 判定の前提が実態(別名で受ける書き方が標準になっていた)と合っていなかった。**指摘を消すための除外ではない**:
  同じ関数に作り物のソースを渡す試験で「見逃さない・誤検知しない」を両方固定した(`toris_collection/tests/test_migration_audit_jp.py`)。
- (c)4 `kSeasonExcluded` の理由文は、画面に出ない開発メモなので英語に直した(意味は同じ)。audit は文字列が画面に出るかを構文では知れないため。
- (d) `tools/bird_plant_parts_to_app.py` が fixtures にも同じものを書き、`--check` も両方を見るようにした(`export_data.py` の他のデータと同じ約束)。
  `toris_core/test/fixtures/bird_plant_parts.json` を追加(アセットと同一・62組)。
- #164 の設計文書の検証欄「migration_audit 通過(NG 0)」は事実ではなかったので、「通っていない(rc=1・108件)」と直した。

## 4. 残ったもの(audit は緑になっていない)

audit 全体は **rc=1 のまま**。残りは「主張と素材」22件: `marketing/phase-1/SNS部/素材/` の動画 22本(f01〜s13 の mp4)を素材台帳が指しているが、**リポジトリにファイルが無い**。
108件とは別の問題(SNS部の素材台帳)で、台帳の行を消すか素材を戻すかは SNS 部・CEO の判断。audit を緩めて消すことはしていない。画面は 0。

## 5. 反対側の懸念

- **英語化で文言の温度が変わらないか**: 英語に変えたのは行頭の印1つ(「・」→「· 」、`ledgerBirdLine` が既に使う区切りと同じ)と、画面に出ない開発メモだけ。ユーザーに見える英語の文章は新規に書いていない。
- **記録文言を後から書き換えていないか**: 書き換えていない。保存された記録・過去の文言には触れていない(表示の印だけ)。
- **audit が緩んでいないか**: 分岐を認める条件は構文で限定し、壊すと落ちる試験を付けた。構文で見分けられない「else 側の取り違え」は、英語ロケールで実際の文字を見る Dart の試験が受け持つ(2層)。
- 判定の限界: `ja` の分岐の**else 側**に日本語を書いても構文では通る。上の Dart 試験は列挙した関数しか見ない。新しい文言関数の列挙漏れは #181 で機械の試験(`english_coverage_test.dart`)が落とす。

## 6. 検証

flutter analyze 警告0 / flutter test 745通過・失敗0 / toris_core dart test 68通過 / pytest 244通過・失敗0 / ネイティブのコンパイル確認 OK /
migration_audit: 画面 108 → 0、全体 rc=1(素材台帳22件が残る)。
壊して確認: `markLine` を戻すと audit(2件の指摘)も Dart 試験(2件)も落ちる。
変更なし: toris_core 全体、`garden_state` の確率部分、ネイティブ、来訪・なかよし・庭守り・たね・季節・寄り添い・手紙・節目・止めた朝の判定、共有カードの生成、声・クレジット表示。

## 7. 実機確認ポイント(未了。確認済みとは書かない)

1. 英語ロケールで図鑑の常連さんカードを開き、節目の行頭が「· 」で、日本語の文字が1つも出ない。
2. 日本語ロケールで同じ行が今までどおり「・会えた日が10日になった」の形。
3. 英語ロケールで庭・図鑑・庭の歩み・共有カード・つながりの庭を一巡して日本語が漏れない(ただし鳥・植物の名前はデータ由来で、英語名が無いものは別問題)。
4. #148 の実機確認6点は未了のまま。
