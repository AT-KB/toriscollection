# 英語試験の対象外のうち widget 直書き20件と `_receiptRows` を、描かれた文字で見る(issue #190 / #183 の宿題)

## 結論
- 対象外39件を実コードで数え直した: **widget/State 直書き20・`_receiptRows` 1・補助(言語判定/文字を作らない)8・非公開の補助4・データ名/言語列挙など6 = 39**(#183 の数字と**一致**)。
- widget test の**最小の土台**(`english_coverage_test.dart` の `_widgetProbes`。組んで描いた画面の全 `Text` を英語・日本語で集める)を作り、**3件**を描かれた文字で見る試験へ移した: `_receiptRows`(別枠の1件)・widget 直書きから `SeasonSetsCard`・`RegularCard`(2件)。
- 対象外 **39 → 36**、実文字 **150 → 153**(関数 150 + 描画 3)。分岐宣言の総数は **189 のまま**(189 = 153 + 36)。
- **英語側に実際に日本語が漏れていたものは 0 件**。
- 本体(`lib/`・`toris_core`)の差分は **0**。変えたのは `toris_app/test/english_coverage_test.dart` と文書だけ。
- **実機確認は未了**。

## 1. 数字(前後)
| | #183 後 | 今回 |
|---|---|---|
| 言語で分岐する宣言 | 189 | 189 |
| 実文字(関数を呼ぶ) | 150 | 150 |
| 実文字(描いた画面の `Text`) | 0 | **3** |
| 理由付き対象外 | 39 | **36** |

対象外36の内訳: widget/State 直書き **18**(20−2)・補助(言語判定/文字を作らない)8・非公開の補助4・データ名/言語列挙など6・`_receiptRows` 0(移した)。試験が `_exemptCount=36` で固定している。

## 2. 移した3件(関数/Widget・出る画面・組んだ状態)
| 対象 | 出る画面 | 試験で組んだ状態(実データ+実操作だけ) |
|---|---|---|
| `alarm/morning_card.dart#_receiptRows` | 朝の1枚「きのうから来た鳥」 | 京都の庭に植物を1本植え、つながりのある鳥(部位つき)とつながりの無い鳥(`visited.` の代わりの一文)を**昨日の来訪**として `log.addVisit` し、`showMorningCard` を開く(目覚ましを止める操作そのまま) |
| `garden/season_sets_card.dart#SeasonSetsCard` | 図鑑の季節のセット | 冬の組を全部 `discovered`(そろった)・別の季節の組に1羽(途中)・残り(未着手)。季節の中/外は `now` で。開いて描く |
| `garden/regulars_ui.dart#RegularCard` | 図鑑の「庭の常連さん」 | 台帳に点・羽根・節目(`days10`)を記録。名前なし/名前あり(`setName`)の2枚 |

見るもの: 英語では描かれた `Text` に日本語(全角記号含む)が1文字も無い/日本語では日本語が出て、英語と別の文になる。組みが壊れて何も描かれなかった場合は `StateError`(静かに通さない)。

## 3. 移せなかった widget 直書き(18件)と次に要る土台
どれも**本体を変えずに**、同じ土台に足すものを足せば届くと見立てているが、今回は無理に広げなかった(各画面の描画に別の準備が要り、1回で全部やると壊れた時に原因が見えなくなる)。見立ては読んで付けたもので、組んで確かめてはいない。

| 件 | 対象 | 次に要る土台 |
|---|---|---|
| 2 | `alarm_page.dart#_AlarmPageState`・`_ReliabilityCard` | 権限・アラームのプラグイン(MethodChannel)の差し替え |
| 2 | `elapsed_card.dart#_ElapsedDialogState`・`milestone_card.dart#_MilestoneDialogState` | 節目のある庭(`RegularCard` と同じ組み)+板の描画(PNG 化は押した時だけ) |
| 1 | `garden_page.dart#_GardenPageState` | 庭の画面全体(絵・タイマー・プラグイン)。最後 |
| 3 | `guide_page.dart#_Entry`・`_OutLinks`・`_Row` | ガイド画面を組む+外部リンク(url_launcher)の差し替え |
| 5 | `popups.dart#_ArrivalRevealState`・`_arrivalRow`・`showFirstBirdPopup`・`showMetBirdPopup`・`showWelcomeBackPopup` | ポップアップを開く操作(既存の `popups_test` と同じ組み)+ドット絵の読み込み |
| 1 | `postcard.dart#_PostcardDialogState` | ポストカードを開く操作+画像の保存/共有の差し替え |
| 1 | `walk_card.dart#_WalkCardDialogState` | 庭の歩みの記録+板の描画 |
| 1 | `week_letter_door.dart#showWeekLetter` | 週の手紙の記録のある庭 |
| 1 | `radio_page.dart#_RadioPageState` | 音声のプラグインの差し替え |
| 1 | `main.dart#TorisApp` | 起動全体(初期化・プラグイン) |

次の周期の優先案: ①`MilestoneDialog`/`ElapsedDialog`/`Postcard`/`WalkCard`/`Popups`(いまの土台に近い・庭の組みは既存)→ ②`Guide`・`WeekLetter` → ③プラグインが要る `Alarm`・`Radio`・`TorisApp`・`GardenPage`。

## 4. 壊して落ちることを確認した(戻して緑)
英語側に日本語を混ぜて、描画の試験(と静的検査)が赤になった:
- `morning_card.dart` の `'… visited.'` → `'… 来た.'` → `_receiptRows` が赤(実際に描かれた `Black-faced Bunting 来た.` を検出)。
- `morning_card.dart` の `'Visitors since yesterday'` → `'… 昨日'` → 赤。
- `season_sets_card.dart` の英語の一文に「は」→ 赤(`Small sets by season. Nothing you met は ever lost.`)。
- `regulars_ui.dart` の `'🪶 Garden regular'` → `'🪶 Garden 常連'` → 赤。
すべて戻して緑(`lib/` の差分は 0 に戻した)。

## 5. 保っているもの
- 件数固定: `_exemptCount=36`・`_probeCount=150`・`_widgetProbeCount=3`、`目録 = 対象外 + 実文字 + 描画`。
- 列挙漏れ検査(新しい文言関数を足すと赤)・古い登録の検査・重なり検査(描画の鍵も対象外/関数の実文字と重ならない)。

## 6. 検証
- flutter analyze **0** / `english_coverage_test` **11 通過** / flutter test **758 通過・3 失敗**。**3 失敗は今回の変更と無関係**(`detail_sprite_test`・`chibi_fallback_test`・`sprite_from_detail_test`。変更を外した develop `1d70e1e` でも同じ3件が落ちる。#189 で全43種に詳細画がそろったため、「絵の無い種」を前提にした試験が古くなったとみられる。別件として切り分け、今回は直していない)。
- toris_core dart test **68 通過** / pytest **244 通過**。
- ネイティブのコンパイル確認: この環境では回していない(`lib/`・ネイティブの差分は0)。
- 実機確認は未了(確認済みとは書かない)。

---

## 7. 続き(issue #195): 残る widget 直書き18件のうち15件を移した

**数字**: 対象外 36 → **21**・実文字 153 → **168**(関数 150 + 描画 18)・総数 **189 のまま**。英語に日本語が漏れていたものは **0 件**。`lib/` の差分は 0(変えたのは `toris_app/test/english_coverage_test.dart` と文書)。

| 移した(15) | 描いた状態(実データ+実操作だけ) |
|---|---|
| `_MilestoneDialogState` | 羽根2枚の鳥で節目の板を開く(段の選び・共有ボタン・注記) |
| `_ElapsedDialogState` | 会って59日の鳥で経過日数の板を開く(10・50日) |
| `_WalkCardDialogState` | 記録8羽の庭で板を開き「もっと前」まで押す |
| `_PostcardDialogState` | つながりのある鳥でポストカードの板を開く(共有は押さない) |
| `showWeekLetter` | 先週来た鳥のいる庭で手紙を開く(たね付き) |
| `showFirstBirdPopup` | つながりあり・無し(植物から/虫から)の最初の1羽の板 |
| `showMetBirdPopup` | 1羽・複数羽 |
| `showWelcomeBackPopup`・`_ArrivalRevealState`・`_arrivalRow` | おかえりの板。声の1コマ目とタップで着地した2コマ目 |
| `_Entry`・`_Row`・`_OutLinks` | 図鑑で会えた鳥・まだの鳥の札を開く(行・外へのリンクまで) |
| `_AlarmPageState`・`_ReliabilityCard` | `toris/alarm` の返事だけ差し替え、鳴っている最中・許可不足・止めた朝・「セット」で出る案内の板 |

言語ボタン(`LangButton`)の中の `Text` だけは `_drawn` で数えない(「日本語」は言語の自称で、対象外に理由つきで載せてある。ほかは全部見る)。

### 残した3件と、要る土台(試験は緩めていない)
| 対象 | 残す理由 | 必要な土台 |
|---|---|---|
| `_GardenPageState` | 庭の画面全体(絵・タイマー・広告/ラジオ/通知のプラグイン・非同期の読み込み)。分岐が画面の多くの状態に散る | `tutorial_flow_test` の組みを流用し、状態ごと(初日・植えた後・留守のあと・今日の庭ポストカードの入口)に描いた文字を集める土台 |
| `_RadioPageState` | `RadioEngine` が SoLoud(FFI の音声)を直接呼び、差し替える口が無い | 音声エンジンの差し込み口(**本体の変更**)。試験側だけでは移せない |
| `TorisApp` | `HomeShell` が起動全体を持つ | 上の2つの土台が先 |

### 壊して落ちることを確認した(戻して緑)
`popups.dart` の英語 `had come by` を `来た` に → おかえりの板3件が赤(`Black-faced Bunting 来た`)。`walk_card.dart` の英語 `Close` を `閉じる` に → 庭の歩みの板が赤。戻して緑。

### 検証
flutter analyze 0 / flutter test **778 通過・0 失敗**(763 + 15) / toris_core dart test 68 通過 / pytest 244 通過 / migration_audit の「画面」は指摘なし。素材台帳22件(`marketing/phase-1/SNS部/素材/*.mp4` が無い)は別件で、今回触っていない。実機確認は未了。
