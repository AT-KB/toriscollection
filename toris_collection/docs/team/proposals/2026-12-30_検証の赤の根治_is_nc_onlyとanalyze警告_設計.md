# 検証の赤の根治: is_nc_only 試験1件 + analyze 警告2件(2026-12-30・issue #162)

## 判定(根拠付き)

| 対象 | 判定 | 根拠 |
|---|---|---|
| `test_is_nc_only_true_when_all_recordings_nc` | **試験の前提が環境依存(製品バグではない)** | `xc_client.is_nc_only()` は先頭で `not is_enabled()`(APIキー無し)なら False を返す(`xc_client.py` 111行〜)。キーファイルのあるローカルでは通り、キーの無い CI では False になり落ちる。判定ロジック(全録音NCなら True・商用可が1件でもあれば False・録音0件は False)は仕様どおりで、他4件の試験も同じ仕様を確認済み。 |
| `credits_test.dart:25` unnecessary_cast | 無害だが直せる | `(e as Map)` の直後なので `e` は Map に昇格済み。2つ目の `as Map` は不要。 |
| `widget_test.dart:137` unnecessary_non_null_assertion | 無害だが直せる | `keys` は非 null の List。`!` は無効。 |

## 変更(最小)
- `tests/test_xc_client.py`: `_KeyPresent`(ダミーキーを一時的に入れ、必ず戻す)を追加し、`COMMERCIAL_ONLY=True` の3件で使う。`search_recordings` はパッチ済みでネットワークへは出ない。期待値は1つも緩めていない。skip・削除・抑制なし。
- `credits_test.dart` の余分な `as Map`、`widget_test.dart` の `keys!` を除去(挙動不変)。
- 製品コード(`xc_client.py` ほか)・`toris_core`・`toris_app/lib`・ネイティブは差分0。確率・閾値・文言・共有カードは不変。

## 数字(前→後)
- pytest: 236 通過 / 1 失敗 → **237 通過 / 0 失敗**
- flutter analyze: 2 件 → **0 件**
- flutter test: 725 通過・失敗0 → 725 通過・失敗0(維持)
- toris_core dart test: 68 通過 → 68 通過
- migration_audit: 全 OK / ネイティブのコンパイル確認: 通過
- 壊して確認: `is_nc_only` の `return seen_total > 0` を `return False` にすると、該当試験が再び赤(戻して緑)。警告は元の2行に戻せば再発する(analyze の規則による)。

## 反対側の懸念
判定を変えることでライセンス表示が誤らないか → **判定コードは1行も変えていない**ので、表示は変わらない。変えたのは試験の前提だけ。むしろ従来は、キー無し環境で「NC-only の判定」が試験されず(他の件は False 期待で空振りに通る)、判定が壊れても CI が気づけない穴があった。今回の `_KeyPresent` で、その3件が本当に判定を通るようになった。

## 見つかった事実(提案として止まる・勝手に何もしていない)
同梱録音 `toris_app/assets/birds/_credits.json` 42件のライセンス内訳(自分で集計): by-nc-sa 4.0 = 26、by-nc-nd 4.0 = 8、by-nc-sa 3.0 = 2(計 **36件が非商用 NC**)、by-sa 4.0 = 5、by 4.0 = 1。広告・課金などの商用化をする場合、NC 録音は使えない。これは既知の論点(`04_社長.md` 「鳴き声の権利」、`2026-07-05_ライセンス監査結果.md`)で、**声の削除・差し替え・有料化はしていない**。商用化の前に、商用可へ絞る(36件の差し替え・再録音探し)か、非商用のまま配る範囲に留めるかの CEO 判断が要る。影響範囲=36/42件(約86%)。

## 実機確認ポイント(未了。済んだとは書かない)
- 声が今まで通り鳴る(製品コード無変更なので変わらないはず)
- クレジット表示が変わらない
- #148 の実機確認6点は未了のまま
