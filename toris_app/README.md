# toris_app — Flutter 版(移行中)

**移行の目的そのもの(目覚まし・通知・端末連携)を最初に立てる**ための本体。
図鑑・庭・ラジオは現行版(Streamlit)が動いているので後回し
(提案書 §4「移行中、何も出荷できなくなる」のを避ける)。

## いま入っているもの

- **目覚まし**: 時刻と鳥を選んでセット/解除。設定状態の表示。
  Android 12+ の「正確なアラーム」が未許可なら、設定画面へ案内する。

## ネイティブ側は Capacitor 版からそのまま移した

| ファイル | 出所 | 変更 |
|---|---|---|
| `BirdAlarmService.java` | android_app | パッケージ名のみ |
| `BirdAlarmSounds.java` | android_app | パッケージ名のみ |
| `BirdAlarmReceiver.java` | android_app | パッケージ名と action 文字列のみ |
| `AlarmChannel.kt` | **新規** | `BirdAlarmBridge`(@JavascriptInterface)の置き換え |

787行の native のうち **325行はそのまま**動いた。Capacitor にも WebView にも
依存していなかったため。置き換えが要ったのは、Web から呼ぶための橋(138行)だけ。

出所の `android_app/`(Capacitor 版。Play の 1.0.x)は、2026-12-26 の棚卸しで木から外した
(Play の 2.0.0 以降はこの `toris_app` から作っている。中身は git の履歴 fcf0aea 以前に残る)。

## ⚠ パッケージ名

いまは `com.toriscollection.toris_app`。製品版は `com.toriscollection.app`。
**わざと別にしてある** — 同じにすると、開発中のビルドが実機の Play 版を潰す。
切り替え(提案書 §3 ステップ3)のときに製品版の名前へ変える。
そのときは**セーブコードの互換**を必ず守ること(`toris_core` で双方向確認済み)。

## ビルド

```sh
flutter build apk --release
flutter test
```

OneDrive 配下では `build` と `.dart_tool` を外へのジャンクションにしないと
Gradle が落ちる。同期がビルド中のファイルを掴むため、Gradle が中間ディレクトリを消せず、
こう落ちる:

```
Unable to delete directory '...\build\app\intermediates\assets\debug\mergeDebugAssets'
```

`build` の場所を Gradle 側で変えると、今度は Flutter 本体が APK を見つけられない。
そこで **`build` を OneDrive の外へのジャンクションにする**(管理者権限は不要。`.dart_tool` も同じ):

```sh
rmdir /s /q build
mklink /J build "%LOCALAPPDATA%\toris_flutter_build"
```

(この説明は、もとは音のスパイク `flutter_spike/README.md` にあった。スパイクは 2026-12-26 の棚卸しで
木から外したので、ここへ写した。)

## まだ無いもの

通知の実行時許可の要求(Android 13+)、端末再起動後の再設定、睡眠データ連携
(Health Connect)、ラジオ、図鑑、庭。
