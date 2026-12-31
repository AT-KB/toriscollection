# CURRENT — いまの現在地(上書きスナップショット)

> **追記しない。古い行は消して上書きする。** 履歴は `toris_collection/HANDOFF_00_最初に読む.md` の役目。
> **live の GitHub(open PR・open issue・origin/develop)と食い違ったら、live が正。** 気づいた者がこのファイルを直す(`05_運用ルール.md` §6)。

## 最終更新

- 日時: 2027-01-01 02:38 JST
- 更新者: `@claude`(issue #185 の実装。依頼者 Muse、CEO 指示)
- 基準にした develop: `999bf8a`(PR #184 マージ)

## いまの版

| 項目 | 状態 | 出どころ |
|---|---|---|
| develop の pubspec | **2.2.1+20** | `toris_app/pubspec.yaml` |
| PR #166(下書き) | **2.2.0+19** に上げる内容。pubspec 2.2.1+20 と食い違う(マージすると番号が戻る) | #166 の本文 |
| Play の公開版・審査状態 | **未確認**(リポジトリから見えない。CEO のみ確認できる) | — |
| 20 のリリースノート | `release/2.2.1-20_リリースノート_案.txt` | ファイルあり |
| 実機確認 | 未了(#148 の6点・#178・#184 など、各 HANDOFF の記載) | `HANDOFF_00` |

## 進行中(レーン別)

- **Muse 自律ループ**(develop への小改善・文書): この #185。open issue #183(英語試験の対象外10件を実文字で)の実装枝 `claude/issue-183-20261231-1623` があるが PR は未作成。
- **Duet・ローカル Claude**(CEO 直接指示の大きな変更・実機・リリース・ストア・SNS): PR #186(初日に出すものを絞る)、PR #187(STATUS.md 案。下記)が下書きで開いている。
- **CEO**: マージ判断、実機確認、Play Console、署名・AAB、外への投稿(Claude は代行しない)。

## open PR(2027-01-01 02:38 JST 時点)

| # | 目的 | base | draft | 次に要るもの |
|---|---|---|---|---|
| 165 | プライバシーポリシーにポストカード共有の一文 | **main** | はい | CEO 判断(公開ページに反映される) |
| 166 | 2.2.0+19 への番号上げ+ノート | develop | はい | 版が 2.2.1+20 と食い違う。取り込むか閉じるか CEO 判断 |
| 168 | マーケ方向性(検討)+ストア画像撮り直し指示 | develop | はい | CEO 承認待ち(「Xを主」案) |
| 170 | LP に 2.2 の節 | `release/2.2.0-19` | はい | base が #166 の枝。Play 公開後、付け替えが要る |
| 175 | Play フィーチャーグラフィック(日英) | develop | いいえ | CEO のマージ判断 |
| 186 | 初日に出すものを絞る | develop | はい | CEO の確認(原則2:消さず出す日をずらす旨が本文にある) |
| 187 | `STATUS.md` 新設案。**本 PR(`CURRENT.md`)と目的が重複** | develop | はい | CEO がどちらを正にするか決める。決まるまで片方に統合しない |

open issue は #183 ほか多数(#41〜#110 の開発部 issue は develop に実装済みでも自動で閉じていないものを含む。数は live を見る)。

## 方針

- **製品5原則**(受動的/罰しない/鳥の声と癒しは常に無料/生態に誠実/かわいさ最優先): `toris_collection/docs/team/00_共通サマリ.md`。どの部署も違反不可。
- **開発方針**: 枝は develop、`main` には書かない。コードを変えたら「壊さない検証」(`CLAUDE.md`)。承認ラインは `05_運用ルール.md` §1。マージ・Play 提出は CEO が決める。
- **SNS 方針: 【未決】**。次の3つが食い違っており、Claude は決めない。
  - `02_SNS部.md`(2026-08-21): TikTok を主戦場
  - CEO 2026-12-26:「TikTok はほぼばずってない、成長を前提にしない」
  - PR #168: X を主、TikTok は同じ動画を置くだけ(CEO 承認待ち)
  - 交渉不能のルール(`02_SNS部.md` の「SNSのルール」)は、どの案でも有効。
  - PR #187 の STATUS.md には別の計画(2026-12-31「この計画で進める」)が書かれているが、本ファイル作成時点では未マージで、CEO の言葉を確認できていない。

## CEO 判断待ち(実在するもの)

- 鳥の声 NC 36件(同梱42件中)の商用扱い: 2026-12-30 の記録は「今のまま」。再確認の要否は CEO(`HANDOFF_00` 2026-12-30)
- 素材台帳の動画22本がリポジトリに無い(`migration_audit` が rc=1 になる既知の別件)
- リリースの線引き: 19 を出すか 20 を出すか、公開日、#165 を先に取り込むか
- 実機確認の残り(#148 の6点・#178・#184 ほか)
- SNS 方針(上記「未決」)、#168・#175・#186・#187 の判断

## 次の順番

1. CEO が PR #187 と本ファイルの統合を決める(どちらかに一本化)
2. #183 の PR 化(Muse ループ)
3. #165・#166・#175 の扱いを CEO が決める → 版とリリースの線引き
4. 実機確認 → Play 提出(CEO のパソコン)

## 読む順番

1. このファイル(origin/develop の最新を fetch して読む)+ live の open PR / open issue
2. `toris_collection/HANDOFF_00_最初に読む.md`(経緯・罠・消してはいけないもの)
3. `CLAUDE.md` / `AGENTS.md`
4. `toris_collection/docs/team/`: [00 共通サマリ](toris_collection/docs/team/00_共通サマリ.md) / [01 企画部](toris_collection/docs/team/01_企画部.md) / [02 SNS部](toris_collection/docs/team/02_SNS部.md) / [03 開発部](toris_collection/docs/team/03_開発部.md) / [04 社長](toris_collection/docs/team/04_社長.md) / [05 運用ルール](toris_collection/docs/team/05_運用ルール.md) / [06 監査](toris_collection/docs/team/06_監査.md) / [07 Muse の手引き](toris_collection/docs/team/07_Muse_依頼の手引き.md)
