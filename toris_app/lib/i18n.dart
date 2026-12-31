/// 表示言語の切り替え。**英語が既定**(CEO 承認・`HANDOFF_I18N_2026-07-17.md` §1)。
/// ただし**まだ選んでいない人は端末の言語に合わせる**(CEO 2026-11-03)。
///
/// ## なぜ辞書が「英語 → 日本語」なのか
/// 現行(Streamlit)の `i18n.py` は **日本語原文 → 英訳** を持っている。
/// ところが Flutter の画面の文言は、その英訳を引き写したものではなく
/// **新しく書かれたもの**だった(2026-10-19 に 84 件を機械的に突き合わせて、
/// `i18n.py` から日本語が取れたのは **9 件だけ**)。
/// だから Flutter 側は**画面にある英語を鍵にして日本語を引く**形にしてある。
/// 鍵が英語そのものなので、辞書に無い文言は**英語のまま出る**(落ちない)。
///
/// ⚠️ **`toris_core` は日本語の原文をそのまま返す**(`badges.dart` の方針)。
/// 訳を当てるのは**表示側の仕事**で、この分担は壊さない。
///
/// ## トーン(交渉不能の原則5「かわいさ最優先」/ 原則1「受動的」)
/// 直訳しない。**急かさない。命令形を足さない。** 英語の原文が静かなら
/// 日本語も静かに。事務的な言い回しは避ける。
library;

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum Lang { en, ja }

/// 画面の文言を引く。**辞書に無ければ英語のまま返す。**
String t(String en) => L10n.t(en);

class L10n {
  /// いまの言語。画面はこれを見て建て直す(`main.dart` の `ValueListenableBuilder`)。
  static final ValueNotifier<Lang> lang = ValueNotifier<Lang>(Lang.en);

  static const _key = 'app_lang';

  /// 覚えていた言語を戻す。**読めなければ英語**(既定が EN なので安全側)。
  static Future<void> restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getString(_key);
      // ⚠️ **両方向に書く。** 「ja のときだけ日本語にする」と書いていて、
      // 試験(「英語に戻したことも覚えている」)に捕まった。起動時はたまたま
      // 英語から始まるので表には出ないが、**戻す道が無い**のは作りとして穴。
      if (v == 'ja') {
        lang.value = Lang.ja;
      } else if (v == 'en') {
        lang.value = Lang.en;
      } else if (deviceLanguage() == 'ja') {
        // まだ選んでいない人は、端末の言語に合わせる(CEO 2026-11-03)。
        // 日本語の端末で英語から始まると、切替が図鑑の奥にあって
        // 気づかれない。**保存はしない** — 選んだのは本人ではないので。
        lang.value = Lang.ja;
      }
    } catch (_) {
      // 端末の保存が読めないことがある。既定(EN)のまま続ける。
    }
  }

  /// 端末の言語。試験で差し替えられるよう窓にしてある。
  @visibleForTesting
  static String Function() deviceLanguage =
      () => ui.PlatformDispatcher.instance.locale.languageCode;

  /// 切り替えて覚える。
  static Future<void> set(Lang l) async {
    lang.value = l;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, l == Lang.ja ? 'ja' : 'en');
    } catch (_) {}
  }

  static String t(String en) =>
      lang.value == Lang.en ? en : (ja[en] ?? en);

  /// 試験から中身を見るための窓。
  static Map<String, String> get dictionary => ja;

  /// 英語 → 日本語。**鍵は画面に出ている英語そのもの。**
  static const Map<String, String> ja = {
    // ── タブ ──
    'Radio': 'ラジオ',
    'Garden': '庭',
    'Guide': '図鑑',
    'Network': 'つながり',
    'Wake': '目覚まし',
    'Sounds': '音',

    // ── 朝と夜の儀式の導線(issue #55) ──
    'Mornings: wake to the callers from your garden. Set it once, or not at all.':
        '朝は、庭に来てくれた鳥の声で。いちどセットしてもいいし、しなくてもかまいません。',
    'Nights: fall asleep to your garden. It fades out softly when the time is up.':
        '夜は、庭の声で。時間が来たら、静かに小さくなって止まります。',
    '🌅 Mornings, with your visitors': '🌅 朝は、庭の来客の声で',
    'Wake to the birds that came by. Whenever you like.':
        '来てくれた鳥の声で、そっと起きられます。気が向いたときに。',
    '🌙 Nights, with your garden': '🌙 夜は、庭の声で',
    'Play the birds you met, with a soft sleep timer.':
        '会えた鳥の声を、やさしい寝落ちタイマーつきで。',
    '🌅 Wake to this bird': '🌅 この子の声で起きる',

    // ── リワード設計(issue #64): たね ──
    'Seeds': 'たね',
    'Meet the same bird again and again, and more voices join it.':
        '同じ鳥に何度も会うほど、その鳥の声が重なっていきます。',
    // ── issue #67: 庭のかざり ──
    'Stone water basin': '石の水場',
    'A garden decoration. It does not change which birds come.':
        '庭のかざりです。来る鳥は変わりません。',
    'Garden pebbles': '置き石',
    'Grass tuft': '草むら',
    'Low fence': '小さな柵',
    'Garden decorations are only for looks. They do not change which birds come. You can put them out or put them away any time, for free.':
        'かざりは見た目だけです。来る鳥は変わりません。出すのも、しまうのも、いつでも無料です。',
    'Postcard frame': '枠',
    'No frame': '枠なし',
    'Paper border': '白いふち',
    'Leaf border': '葉っぱの角',
    'Dot border': 'ドットのふち',
    'Frames are only for looks. Putting one on or taking it off is always free.':
        '枠は見た目だけです。付けるのも外すのも、いつでも無料です。',
    'One seed arrives every day, whether you open the garden or not. They never expire.':
        'たねは、庭を開いても開かなくても、毎日1つ届きます。なくなることはありません。',
    'Not enough seeds yet. One more arrives tomorrow.':
        'たねがまだ足りません。あしたも1つ届きます。',
    'Grown before, so planting it again is free.':
        '一度芽吹いたことがあるので、また植えるのは無料です。',
    'Morning dew': '朝露',
    'A seed of morning dew': '朝露のたね',
    'Plant something now?': 'いま、なにか植えますか?',
    'Planted. Birds that may come:': '植えました。来るかもしれない鳥:',
    'Your garden is full right now.': '庭はいまいっぱいです。',
    'Days you have visited': '庭に通った日',
    'Keepsakes': '記念',
    // ── 30日以降の愛着(issue #61): 推し鳥・週の手紙 ──
    '♡ Make it my favorite': '♡ 推しにする',
    '♥ Your favorite · tap to unset': '♥ 推し · 押すと外れます',
    '📮 A letter from your garden': '📮 庭からのお手紙',
    'About last week. Read it whenever you like.':
        '先週のことです。気が向いたときに読んでください。',
    '📮 Last week in your garden': '📮 先週の庭',
    'Your favorite is here': '推しが来ています',
    'Your favorite, last to visit': '推し・さいごに来た子',

    // ── ホームウィジェット(home_widget.dart) ──
    "Today's visitor": '今日の来客',
    'Last to visit': 'さいごに来た子',
    'Your garden': 'あなたの庭',
    'Open to see who has come by.': '開くと、だれか来ているかもしれません。',

    // ── 目覚まし(alarm_page.dart) ──
    'Wake with the birds': '鳥の声で起きる',
    'Starts almost too quiet to hear, then grows.':
        '聞こえるか聞こえないかの音から始まって、少しずつ大きくなります。',
    'Mornings stopped with the birds: {n}': '鳥の声で止めた朝 {n}回',
    'Set': 'セット',
    'Turn off': '解除',
    'Turned off': '解除しました',
    'First to sing': '最初に鳴く鳥',
    'Stop the birds': '鳥を止める',
    'Your morning callers': '今朝きてくれた鳥',
    'Not set right now': 'いまはセットされていません',
    'Notifications are off (optional)': '通知はオフです(なくても使えます)',
    'Without them, stop the alarm from this screen':
        '通知がなくても、この画面から止められます',
    'Allow': '許可する',
    'Exact timing is off (optional)': '正確な時刻の許可はオフです(なくても使えます)',
    'It still rings, maybe a little off the set time':
        '鳴ります。セットした時刻から少しずれることがあります。',
    'Settings': '設定',
    'Permission needed for exact timing': '正確な時刻で鳴らすには許可が要ります',
    'Not now': 'いまはしない',
    'Open settings': '設定を開く',
    'Meet birds up close in your garden, and they join this list — and the chorus.':
        '庭で鳥と近くで出会うと、この一覧に加わって、朝のコーラスにも入ります。',

    // ── 図鑑(guide_page.dart) ──
    'By region': '地域順',
    'By rarity': 'レア度順',
    'Likes': '好きなもの',
    'Home': '好きな場所',
    'Fears': '苦手なもの',
    'Not yet in your garden.': 'まだ庭に来ていません。',
    'Watch quietly in the garden, and it may come close.':
        '庭でそっと見守ると、そばに来てくれることがあります。',
    '(from records of close relatives)': '(近縁のなかまの記録から)',
    '🖼️ See a real photo': '🖼️ 実物の画像を見る',
    '📖 Wikipedia (EN)': '📖 Wikipedia(英)',

    // ── 出会い・おかえり(popups.dart) ──
    '🪶 It came close': '🪶 そばに来てくれました',
    '🪶 Came close to you': '🪶 そばに来てくれた',
    '🐦 Seen in your garden': '🐦 姿を見た',
    '🌿 Welcome back': '🌿 おかえりなさい',
    'Newly added to your guide': '図鑑に加わりました',
    'Close': 'とじる',
    'View the garden': '庭を見る',

    // ── 庭(garden_page.dart) ──
    'A tool for today': 'きょうの道具',
    'No tool this time. It will be here tomorrow too.':
        'きょうは道具がありませんでした。あすもここにあります。',
    'Add': '足す',
    'Feeder': '餌台',
    'No one yet.': 'まだ誰も来ていません。',
    'Watch quietly': 'そっと見守る',
    // そっと見守るを1日ぶん使い切ったときの一言(garden_page)。訳が無く、日本語でも英語で出ていた(2026-12-31)。
    "🌙 You've listened closely enough for today. When a new bird comes, you can go and meet it again.":
        '🌙 きょうは、もう十分に見守りました。新しい鳥が来たら、また会いに行けます。',
    'May bring': '来るかも',
    'From an earlier version': '前の版からある植物です',
    'Birds that come for this plant have visited your garden:': 'この植物を食べに来る鳥が、庭に来てくれました:',
    'Birds linked to this plant that have visited your garden (a record, not a recommendation):': 'この植物とつながる鳥のうち、庭に来てくれた鳥(記録です。おすすめではありません):',
    'Tree': '高木',
    'Shrub': '低木',
    'Herb / groundcover': '草花・地被',
    'Water': '水辺',
    'Food for birds': '鳥の食べ物',
    'Host for insects': '虫の宿主',
    'Evergreen: looks the same all year': '常緑・一年じゅう同じ姿',
    'Now': 'いま',
    'Resting': '休み',
    'Budding': '芽ぶき・蕾',
    'In flower': '花',
    'Green': '緑',
    'In fruit': '実',
    'Autumn colour': '紅葉',
    'Fruit on bare branches': '葉が落ちて実だけ',
    '♪ Heard its voice. Not seen yet.': '♪ 声が聞こえました。まだ姿は見ていません。',
    '♪ A voice you do not know came from nearby. A trace is kept in your guide.':
        '♪ 知らない鳥の声が近くから聞こえました。図鑑に痕跡が残りました。',
    'No birds in this garden come for these yet. Try planting something else too.':
        'この庭には、これを目当てに来る鳥がまだいないようです。ほかのものも植えてみてください。',
    'Enough': 'おしまい',
    "🌙 You've watched quietly enough for today. When a new bird comes, you can go and see it again.":
        '🌙 きょうはもう十分にそっと見守りました。新しい鳥が来たら、また会いに行けます。',
    'Your land': 'あなたの土地',
    'Planted': '植えたもの',
    'Nothing planted yet.': 'まだ何も植えていません。',
    'The squirrel drew a hawk. Shy birds keep their distance.':
        'リスが鷹を呼びました。警戒心の強い鳥は近づきません。',
    'A squirrel is taking the seed.': 'リスが種を食べています。',

    // ── 出会い・おかえり(popups.dart) ──
    '✨ Nice to meet you! Newly added to your guide':
        '✨ はじめまして。図鑑に加わりました',

    // ── ラジオ(radio_page.dart) ──
    'Garden radio': '庭のラジオ',
    'Listen': '聴く',
    'Stop': '止める',
    'Birds': '鳥の声',
    'Ambience': '環境音',
    'Sleep': '寝落ち',

    // ── 環境音の名前(radio_engine.dart の kAmbienceLabel) ──
    '🌧 Rain': '🌧 雨',
    '🍃 Wind': '🍃 風',
    '💧 Stream': '💧 せせらぎ',
    '🌊 Waves': '🌊 波',
    '🏞 Lake': '🏞 湖',
    '🔥 Fire': '🔥 焚き火',
    '🕳 Cave': '🕳 洞窟',

    // ── つながり(network_page.dart) ──
    'Bird': '鳥',

    // ── チュートリアル(文言は `toris_core/src/tutorial.dart` にある。
    //    **core は触らず、表示側で包んでいる**) ──
    'Choose your land': '土地をえらぶ',
    'Charlotte or Kyoto. You can change it any time.':
        'シャーロットか京都。あとでいつでも変えられます。',
    'Plant something': '何か植えてみる',
    'Plant two things': '2つ植えてみる',
    'A new bird': 'はじめての鳥',
    '🌙 Before bed, you can play the birds you have met, with rain or a campfire. There is a sleep timer.':
        '🌙 寝る前に、会えた鳥の声を流せます。雨や焚き火の音と重ねて、寝落ちタイマーつき。',
    'Play the radio': 'ラジオを聴く',
    "🎧 Today's bird": '🎧 きょうの一羽',
    'Listen, and guess which bird it is.': '鳴き声を聴いて、どの鳥か当ててみる',
    'Play the call': '鳴き声を聴く',
    '✨ Correct!': '✨ 正解!',
    'Stop the radio to listen.': 'ラジオを止めると聴けます',
    'This bird has not visited your garden yet.': 'この鳥は、まだ庭に来ていません。',
    'New birds': '新しい鳥',
    'Want a note when a new bird comes?': 'はじめての鳥が来たら、お知らせしましょうか?',
    'Once a day at most, in the daytime. You can turn it off any time in your phone settings.':
        '1日に1回まで、昼間だけ。スマホの設定でいつでも止められます。',
    'Let me know': 'お知らせする',
    'No thanks': 'いらない',
    'Plants bring insects. Insects bring birds. Two plants bring more birds.':
        '植物が虫を呼び、虫が鳥を呼びます。2つ植えると、来る鳥が増えます。',
    'Plants bring insects. Insects bring birds.':
        '植物が虫を呼び、虫が鳥を呼びます。',
    'Insects came': '虫が来ました',
    'Birds come for these.': 'これを目当てに鳥が来ます。',
    'I see': 'なるほど',
    'No insects yet': 'まだ虫が来ていません',
    'They need the right temperature too. Another plant may help.':
        '虫は気温も選びます。もう一種類 植えると来るかもしれません。',
    'Now close the app': 'いったんアプリを閉じて',
    'Time passes on its own. Come back later and birds will have visited.':
        '時間はひとりでに進みます。あとで開くと、鳥が来ています。',
    'Start': 'はじめる',

    // ── 顔ぶれの一言(`toris_core/src/stories.dart` の固定文。同じく表示側で包む) ──
    '🐛  Insect-eaters today': '🐛  きょうは虫を食べる鳥たち',
    '🍇  Berry and nectar lovers today': '🍇  きょうは実と蜜の好きな鳥たち',
    '🍃  A bit of everything today': '🍃  きょうは何でも食べる鳥たち',
    '🐦  Each their own way today': '🐦  きょうはそれぞれの食べ方で',
    '🌡  Same climate, different tastes': '🌡  同じ気候、ちがう好み',
    '🌿  Gathered by this garden': '🌿  この庭が集めた顔ぶれ',

    // ── つながり(network_page.dart) ──
    'Plant something first.\nThen you can see who it feeds.':
        'まず何か植えてみてください。\n何を養っているかが見えます。',
    'Plant': '植物',
    'Insect': '虫',

    // ── 引っ越しコード(transfer_sheet.dart) ──
    'Move your garden': '庭を引っ越す',
    'Your garden is saved on this phone. You only need a code to move it to another one.':
        'この庭はこの端末に保存されています。別の端末に移すときだけ、コードが要ります。',
    'Copy my code': 'コードをコピー',
    // 2026-11-03 Play の審査で「ログイン画面」と判定された(LoginWall.png)。
    // アカウントが要らないことを言い切り、入れる側は「別の端末から」と限定する。
    'No account or sign-in. This is only for moving to a new phone.':
        'アカウントやログインはありません。新しい端末に移すときだけ使います。',
    'I have a code from my old phone': '前の端末のコードを持っている',
    "Paste your old phone's code here": '前の端末のコードをここに貼る',
    'Restore this garden': 'この庭に戻す',
    'Code copied.': 'コードをコピーしました。',
    'Garden restored.': '庭を戻しました。',
    "That code doesn't look right.": 'そのコードは正しくないようです。',
    'Replace this garden?': 'この庭を置きかえますか？',
    'The garden on this phone will be replaced by the one in the code.':
        'この端末の庭が、コードの中の庭に置きかわります。',
    'Cancel': 'やめる',
    'Replace': '置きかえる',

    // ── 2026-11-03 に見つけた取り残し ──
    'It kept its distance today.': 'きょうは、距離をとられました。',
    'They kept their distance today.': 'きょうは、距離をとられました。',
    "It came right up to you. A special mark in your guide.":
        'そばに来てくれました。図鑑に特別な記録が残りました。',
    "🎙 A new voice has joined the radio's cast. Come have a listen.":
        '🎙 ラジオに新しい声が加わりました。よかったら聴いてみてください。',
    'Allow "Alarms & reminders" in Android settings. '
            'Without it, the time can drift while your phone sleeps.':
        'Android の設定で「アラームとリマインダー」を許可してください。'
            '許可がないと、スマホが眠っているあいだに時刻がずれることがあります。',

    // 庭の見出しと餌台。辞書には 'Feeder' があったのに、画面が `const` のまま
    // `t()` を通っていなかった(10/20 の const の罠の取り残し)
    'Insects': '虫',
    // 庭の虫は種名を出さず、アイコンだけ(CEO 2026-11-29)。読み上げ用の一言。
    'Insects have come to your garden.': '庭に虫が来ています。',
    'Open feeder': '開いた餌台',
    'Caged feeder': 'かご型の餌台',

    // ── 土地名(ラジオの選択。庭と図鑑は biomes.json の和名を引く) ──
    'Charlotte': 'シャーロット',
    'Kyoto': '京都',

    // ── 軸「ドット絵の鳥が、本物の声で鳴く庭」(2026-11-13)──
    'Recording': '録音',
    'A bird of this land, singing.': 'この土地の鳥の声です。',
    'Birds that came': '来た鳥の図鑑',
    'Who eats what': 'だれが何を食べるか',

    // ── 目覚ましの前置きの音(alarm_page.dart)──
    'Before the birds': '鳥の前に流れる音',
    'None': 'なし',
    'The birds start right at the set time.': 'セットした時刻ちょうどに、鳥が鳴き始めます。',
    'Plays softly for a minute before the birds join in.':
        '鳥が入るまでの1分間、小さく流れます。',

    // ── ラジオが鳴らせなかったとき(radio_page.dart)──
    'Try again': 'もう一度',
    "The sound couldn't start. If the alarm is ringing, stop it and try again.":
        '音を出せませんでした。目覚ましが鳴っていたら、止めてからもう一度押してください。',

    // ── 説明戦略の一言(garden_page.dart。一度だけ出す)──
    'Birds come slowly': '鳥は、ゆっくり来ます',
    'Every few hours, someone stops by. '
            'Want to wake up to birdsong tomorrow morning?':
        '数時間ごとに、だれかが立ち寄ります。明日の朝、鳥の声で起きてみませんか?',
    'Set a birdsong alarm': '鳥の声の目覚ましをセット',
    'Later': 'あとで',
    '👂 Watch quietly, and they may come right up to you.':
        '👂 そっと見守ると、そばまで来てくれることがあります。',
    '🌿 Your garden is settling in. Rare birds come a little more often now.':
        '🌿 庭がなじんできました。珍しい鳥が、少し来やすくなります。',
    '🌱 Plant something different, and different birds will come. '
            'See "Who eats what" in the Guide.':
        '🌱 植えるものを変えると、来る鳥が変わります。だれが何を食べるかは、図鑑の「だれが何を食べるか」で見られます。',
    '🎙 Birds you meet up close sing on your radio.':
        '🎙 近くで会えた鳥は、ラジオで歌います。',
    '🎙 Birds you meet up close sing on your radio. '
            'You can also wake up to them.':
        '🎙 近くで会えた鳥は、ラジオで歌います。朝、その声で起きることもできます。',
    '🪶 The more you meet, the more they get used to you. '
            'Once they trust you, you can name them.':
        '🪶 会うほど、慣れてくれます。すっかり慣れたら、名前をつけられます。',

    // ── 慣れと名前(guide_page.dart。`core.pacing`) ──
    'Rename': '名前を変える',
    "It's used to you now": 'すっかり慣れてくれました',
    'Give it a name. It will show up in your garden and guide.':
        '名前をつけてあげてください。庭と図鑑に出ます。',
    'Name': '名前',
    'Save': '保存',

    // ── 図鑑の「こわいもの」(`toris_core` の kPredatorLabels。core は触らず表示側で包む) ──
    'Hawks': 'タカ',
    'Owls': 'フクロウ',
    'Falcons': 'ハヤブサ',
    'Snakes': 'ヘビ',
    'Crows and jays': 'カラスとカケス',
    'Shrikes': 'モズ',
    'Cats': 'ネコ',
    'Raccoons': 'アライグマ',
    'Weasels': 'イタチ',
    'Foxes': 'キツネ',
    'Squirrels': 'リス',
    'Mice and rats': 'ネズミ',
    '📖 Wikipedia (JA)': '📖 Wikipedia',

    // ── きょうの道具(広告リワード。garden_page.dart / ads.dart) ──
    "Today's tool is used up. Another one tomorrow.":
        'きょうの道具は使いました。あすまた届きます。',
    'Watch a short ad and one tool is set out in your garden for 6 hours. '
            'Once a day. Skipping it changes nothing — '
            'the voices, the radio and your guide stay just the same.':
        '短い広告を見ると、道具がひとつ庭に置かれて、6時間だけ効きます(1日1回)。'
            '見なくても何も変わりません。鳥の声も、ラジオも、図鑑もそのままです。',
    'One of these, picked at random:': 'このうちどれかひとつが届きます:',
    // 道具の名前(`toris_core` の kItemNames。core は触らず表示側で包む)
    'A top-up of seed': '種の継ぎ足し',
    'Hummingbird feeder': 'ハチドリ用の餌台',
    'Suet feeder': '脂の餌台',
    'Bird bath': '水浴び場',
    'Nyjer seed feeder': 'ニジャーの餌台',
    'Squirrel baffle': 'リスよけ',
    // 道具の効き目(ads.dart の kItemEffects)。**計算にあることだけ言う**(原則4)
    'Seed-eating birds come a little more often.':
        '種や実を食べる鳥が、少し来やすくなります。',
    'Birds that come stay a little longer.': '来た鳥が、少し長くいてくれます。',
    'Keeps squirrels off the open feeder, so the hawk that follows them '
            'stays away and shy birds come closer.':
        '開いた餌台にリスが来なくなり、リスを追うタカも寄りません。'
            '用心深い鳥が近づきやすくなります。',

    // ── 本物の写真(credits.dart。「庭の見た目」F、2026-11-29)──
    // 写真の下の1行は「📷 写真: 撮影者 · ライセンス · Wikimedia Commons」。
    // 撮影者名・ライセンス名・Wikimedia Commons は訳さない(固有の名前)。
    'Photo': '写真',
    'Photo credits': '写真のクレジット',
    'Photos from Wikimedia Commons, resized for this app.':
        'Wikimedia Commons の写真を、縮小して使っています。',
    'Resized': '縮小して使用',
    'Recording credits': '録音のクレジット',
    'Bird songs are recordings from xeno-canto.':
        '鳥の声は xeno-canto の録音です。録音者・ライセンス・出典を載せています。',

    // ── 言語の切り替え(guide_page.dart の先頭) ──
    'Language': '言語',
    'English': 'English',
    '日本語': '日本語',
  };
}

/// ── 種と土地の名前 ─────────────────────────────────────────
///
/// 和名は `data.py` の `name` を `tools/export_data.py` が運んだもの
/// (CEO 2026-11-03「全部実装するまで変更申請はしない」)。**こちらで訳を起こさない。**
/// 和名が無ければ英名のまま出る(落ちない)。

/// 種・土地の表示名。日本語なら `name`、それ以外は [enKey](土地は `name_en`)。
String nameOf(Object? entry, String id, {String enKey = 'english'}) {
  final m = entry is Map ? entry : const {};
  if (L10n.lang.value == Lang.ja) {
    final ja = m['name'];
    if (ja is String && ja.isNotEmpty) return ja;
  }
  final en = m[enKey];
  return en is String && en.isNotEmpty ? en : id;
}

/// 庭のデータを持たない画面(目覚まし)のための、鳥ID → 和名の控え。
/// 起動時に `registerSpeciesNames` で birds.json から入れる。
final Map<String, String> _speciesJa = {};

void registerSpeciesNames(Map<String, dynamic> birds) {
  birds.forEach((id, b) {
    final ja = b is Map ? b['name'] : null;
    if (ja is String && ja.isNotEmpty) _speciesJa[id] = ja;
  });
}

/// 鳥ID と英名から表示名を引く。日本語で和名が無ければ英名。
String speciesName(String id, String english) =>
    L10n.lang.value == Lang.ja ? (_speciesJa[id] ?? english) : english;

/// ── 可変文(辞書で引けないもの)────────────────────────────────
///
/// ⚠️ **日本語はここに置く。** 画面側に直接書くと、監査の
/// 「英語を選んでいる人に日本語が漏れる」に正しく引っかかる
/// (関数の中は、呼び出し側の言語分岐から離れてしまうため)。
/// `toris_core` が英語で組み立てている文は、**同じ材料から**ここで組み直す。
/// core は触らない — Python との突き合わせを壊さないため。

/// 留守のあいだの立ち寄りの要約。`toris_core` の `summarizeEvents` と
/// **同じ材料・同じ区切り**。英語は「1回なら once / それ以外は N times」と
/// 単複が変わるが、日本語は助数詞なので「N回」で揃う。
String summaryJa(List<String> birdIdsInOrder, String Function(String) nameOf) {
  if (birdIdsInOrder.isEmpty) return '';
  final n = birdIdsInOrder.length;
  final species = birdIdsInOrder.toSet();
  if (species.length == 1) {
    final name = nameOf(species.first);
    return n == 1 ? '$name が1回 立ち寄りました' : '$name が$n回 立ち寄りました';
  }
  return '$n回の立ち寄り(${species.length}種)';
}

/// 留守のあいだの見出し。`toris_core` の `awayHeadline` に当たる。
String awayHeadlineJa(String summary) => '🌙 留守のあいだに: $summary';

/// 道具が効いているあいだの1行。英語は「name — 3h left」。
String itemLeftJa(String name, int hours) => '$name — あと$hours時間';

/// 道具を受け取った直後の知らせ。英語は「name — for the next 6 hours.」。
String itemPlacedJa(String emoji, String name) =>
    '$emoji $name — これから6時間、効きます。';

/// 道具が選べない理由。`toris_core` の `itemUnavailableReason` と**同じ分岐**。
/// 事実だけを言い、責める言い方にしない(原則2)。
String itemUnavailableJa(String itemId, String emoji, String name) =>
    switch (itemId) {
      'squirrel_baffle' => '$emoji $name — まだ守る餌台がありません'
          '(開いた餌台を置くと使えます)。',
      'feeder' => '$emoji $name — まだ継ぎ足す餌台がありません'
          '(餌台を置くと使えます)。',
      'hummingbird_feeder' => '$emoji $name — この庭にはハチドリが'
          '住んでいないので使えません(シャーロットの庭で効きます)。',
      _ => '$emoji $name — いまこの庭に、効く相手の鳥がいません。',
    };

/// まだ誰にも会っていないときのラジオ。英語は土地名が文の途中に入る。
String radioEmptyJa(String biomeId) =>
    '${biomeId == 'kyoto' ? '京都' : 'シャーロット'}で鳥に出会うと、'
    'ここでその声が聴けます。';

/// おやすみタイマーの終わり。英語は「Until 23:30」。
String untilJa(String time) => '$time まで';

/// 留守のあいだに去った鳥。英語は「names set off on their way」。
/// 文は `i18n.py` の出荷済みの日本語原文(「{names} は旅立っていきました」)。
String departuresJa(List<String> names) =>
    '🕊 ${names.join('、')} は旅立っていきました';

/// 撹乱の一文。`toris_core` の `disturbanceStory` と**同じ分岐**。
/// 文は `i18n.py` の日本語原文。呼び名も `DISTURBANCES` の原文(嵐・落雷・伐採)。
String disturbanceStoryJa(String type, String icon, List<String> lost) {
  final label =
      const {'storm': '嵐', 'lightning': '落雷', 'logging': '伐採'}[type] ?? '嵐';
  return lost.isEmpty
      ? '$icon $labelが庭を通り過ぎたが、植物は持ちこたえた。'
      : '$icon $labelが庭を通り過ぎ、${lost.join('、')}が倒れた。';
}

/// 慣れの1行。[dots] は ●●○○○○、[left] はあと何回で名前をつけられるか。
String tameLine(String dots, int left) => L10n.lang.value == Lang.ja
    ? '慣れ $dots  あと$left回 近くで会うと、名前をつけられます'
    : 'Trust $dots  Meet it up close $left more '
        '${left == 1 ? 'time' : 'times'} to give it a name';

/// 名前のある子の呼び方。「ルリツグミのピョンタ」/「Pyonta the Eastern Bluebird」。
String individualLabel(String species, String name) =>
    L10n.lang.value == Lang.ja ? '$speciesの$name' : '$name the $species';

/// 名前をつけるボタン。[n] は何羽目か(1〜3)。
String nameSlotLabel(int n) => L10n.lang.value == Lang.ja
    ? (n == 1 ? '名前をつける' : '$n羽目に名前をつける')
    : (n == 1 ? 'Give it a name' : 'Name bird #$n');

/// 図鑑の「???」に出す、呼ぶためのヒント(機能の戦略 F2、2026-11-18)。
/// [plant] は植物名。[insect] があれば、その虫を通して来る(間接)。
String plantHintLine(String plant, {String? insect}) =>
    L10n.lang.value == Lang.ja
        ? (insect == null
            ? '🌱 $plantを植えると、来やすくなります'
            : '🌱 $plantを植えると$insectが来て、それを目当てに来ます')
        : (insect == null
            ? '🌱 Plant $plant and it is more likely to come'
            : '🌱 Plant $plant: $insect will come, and it comes for them');

/// 植えるものはもう足りていて、あとは待つだけの「???」。
String plantHintWait() => L10n.lang.value == Lang.ja
    ? '🌱 いまの庭にも来ることがあります。のんびり待ちましょう'
    : '🌱 It may visit your garden as it is. Take your time';

/// 新しい鳥の知らせの本文(機能の戦略 F4)。
String newBirdNoticeBody(String bird) => L10n.lang.value == Lang.ja
    ? '$birdが、はじめて庭に来ていました'
    : '$bird visited your garden for the first time';

/// きょうの一羽:外れたとき。
String dailyWrongLine(String bird) => L10n.lang.value == Lang.ja
    ? 'ちがいました。正解は$bird'
    : 'Not quite. It was $bird';

/// きょうの一羽:答えたあとのカード。
String dailyDoneLine(String bird, bool ok) => L10n.lang.value == Lang.ja
    ? 'きょうは$birdでした${ok ? '。正解 ✨' : ''}。また明日'
    : "Today's bird was $bird${ok ? ' ✨' : ''}. See you tomorrow";

/// きょうの一羽:当てた日の合計(減らない)。
String dailyTotalLine(int n) => L10n.lang.value == Lang.ja
    ? '当てた日: $n日'
    : 'Days you guessed right: $n';

/// 庭のなじみの段が上がった(毎日続く仕組み D4)。合計なので減らない。
String familiarLevelLine(int lv) => L10n.lang.value == Lang.ja
    ? '🌿 庭のなじみが $lv になりました。珍しい鳥が、また少し来やすくなります。'
    : '🌿 Your garden is now familiar level $lv. Rare birds come a little more often.';

/// 会った日数の節目(10・30・100日)。原文は `toris_core` の badges。
String badgeMomentLine(String bird, int threshold, String icon) {
  if (L10n.lang.value == Lang.ja) {
    final tmpl = switch (threshold) {
      100 => '{bird}とはすっかり顔なじみです。',
      30 => '{bird}とはよく会う仲になりました。',
      _ => '{bird}とはおなじみになってきました。',
    };
    return '$icon ${tmpl.replaceAll('{bird}', bird)}(会った日 $threshold日)';
  }
  final tmpl = switch (threshold) {
    100 => '{bird} is an old friend now.',
    30 => 'You and {bird} meet often now.',
    _ => "You're getting to know {bird}.",
  };
  return '$icon ${tmpl.replaceAll('{bird}', bird)} ($threshold days together)';
}

/// 次の名前の枠まで。
String nextNameLine(int left) => L10n.lang.value == Lang.ja
    ? 'あと$left回 近くで会うと、もう1羽に名前をつけられます(3羽まで)'
    : 'Meet it up close $left more ${left == 1 ? 'time' : 'times'} '
        'to name one more (up to 3)';

/// 庭のなじみの1行。[next] は次の段まであと何日(最上段なら null)。
String familiarityLine(int level, int days, int? next) {
  final ja = L10n.lang.value == Lang.ja;
  if (ja) {
    return next == null
        ? '🌿 庭のなじみ Lv$level(通った日 $days日)· 珍しい鳥がいちばん来やすい庭です'
        : '🌿 庭のなじみ Lv$level(通った日 $days日)· あと$next日で、珍しい鳥が少し来やすくなります';
  }
  return next == null
      ? '🌿 Garden familiarity Lv$level ($days days) · rare birds come most easily now'
      : '🌿 Garden familiarity Lv$level ($days days) · $next more '
          '${next == 1 ? 'day' : 'days'} until rare birds come a little more often';
}

/// 「◯日ぶりですね」。時間は画面側が持っているので、文だけを組む。
String awayLeadJa(double hoursAway) => hoursAway >= 48
    ? '${(hoursAway / 24).floor()}日ぶりですね。留守のあいだに —'
    : 'しばらくぶりですね。留守のあいだに —';

// ── 30日以降の愛着(issue #61): 推し鳥・週の手紙・見つけたつながり ──────────
// 責めない・急かさない・読まなくても何も失わない。事実(記録にあること)だけを言う。

/// 手紙の日付。「12月21日」/「Dec 21」。
String letterDay(DateTime d) => L10n.lang.value == Lang.ja
    ? '${d.month}月${d.day}日'
    : '${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]} ${d.day}';

String _joinNames(List<String> names) =>
    L10n.lang.value == Lang.ja ? names.join('、') : names.join(', ');

String letterOpening(String from, String to) => L10n.lang.value == Lang.ja
    ? '$fromから$toまでの、庭のようすです。'
    : 'Here is your garden, $from to $to.';

String letterVisited(List<String> names) => L10n.lang.value == Lang.ja
    ? '庭に来てくれた鳥: ${_joinNames(names)}(${names.length}種)'
    : 'Birds that visited: ${_joinNames(names)} (${names.length} ${names.length == 1 ? 'kind' : 'kinds'})';

String letterClose(List<(String, int)> birds) {
  final ja = L10n.lang.value == Lang.ja;
  final parts = [
    for (final b in birds) ja ? '${b.$1}(${b.$2}回)' : '${b.$1} (${b.$2}×)'
  ];
  return ja
      ? 'そばに来てくれた鳥: ${parts.join('、')}'
      : 'Birds that came close: ${parts.join(', ')}';
}

String letterFavorite(String name) => L10n.lang.value == Lang.ja
    ? '♥ 推しの$nameにも、会えた週でした。'
    : '♥ You saw your favorite, $name, this week.';

String letterLinksHead() => L10n.lang.value == Lang.ja
    ? 'あなたの庭で、新しく見つかったつながり:'
    : 'New connections found in your garden:';

String letterMore(int n) => L10n.lang.value == Lang.ja
    ? '• ほか$n件'
    : '• and $n more';

String letterClosing() => L10n.lang.value == Lang.ja
    ? 'ここに書いたのは、庭であったことだけです。読まなくても、庭はそのままです。'
    : 'This is only what happened in your garden. Nothing is lost if you do not read it.';

/// 見つかったつながり1件。「ルリツグミとナンテン(植物)」。
String linkFoundText(String bird, String food, {required bool insect}) =>
    L10n.lang.value == Lang.ja
        ? '$birdと$food(${insect ? '虫' : '植物'})'
        : '$bird and $food (${insect ? 'insect' : 'plant'})';

/// 推しが来てくれたとき。[days] は会えた日数(2日以上なら添える)。
String favoriteArrivalText(String name, int days) {
  if (L10n.lang.value == Lang.ja) {
    return '♥ 推しの$nameが、来てくれました。${days >= 2 ? '(会えた日 $days日目)' : ''}';
  }
  return '♥ Your favorite, $name, came by.${days >= 2 ? ' (day $days of meeting)' : ''}';
}

/// 植えてから初めて来てくれた日の一文(#132)。順序と実績だけ。「呼んだ」「来やすくなった」とは言わない。
String plantedFirstText(String plant, String bird) => L10n.lang.value == Lang.ja
    ? '$plantを植えてから、初めて$birdが来てくれました。'
    : '$bird visited for the first time since you planted the $plant.';

/// 久しぶりに会えた常連さんの一文(#136)。事実(会えた日の間隔)だけ。
/// 待っていた・寂しかった・理由(渡り等)は言わない。
String reunionText(String bird, int days) => L10n.lang.value == Lang.ja
    ? '$birdとは、$days日ぶりに会えました。'
    : 'You met $bird again, $days days since last time.';

/// 図鑑の「つながり」の合計。**数だけ**(全体の何%かは言わない)。
String linkTotalLine(int n) => L10n.lang.value == Lang.ja
    ? '🔗 見つけたつながり: $n(まだ知らないつながりも、きっとあります)'
    : '🔗 Connections found: $n (there are surely more to find)';

/// 1羽ぶん。見つかったものだけ並べる。
String linkBirdLine(List<String> names) => L10n.lang.value == Lang.ja
    ? 'あなたの庭で見つけたつながり: ${names.join('、')}'
    : 'Connections found in your garden: ${names.join(', ')}';


/// ラジオの合唱の見せ方(issue #67)。会った鳥の数と、いま重なっている声の数。
/// 会った数だけ(分母は出さない。issue #142)。
String chorusText(int met, int species, int voices) =>
    L10n.lang.value == Lang.ja
        ? '🎶 この土地で会った鳥 $met種 ・ いま $species 種、$voices 羽ぶんの声'
        : '🎶 Birds met here: $met · now $species species, $voices voices';

/// 図鑑の見出しの数。会った種数だけ(分母は出さない。issue #142)。
String guideCountText(int found) =>
    L10n.lang.value == Lang.ja ? '$found種' : '$found species';

// ── リワード設計(issue #64): たね ──

/// 庭の「たね n」。
String seedPocketText(int n) => L10n.lang.value == Lang.ja ? '🌱 たね $n' : '🌱 Seeds $n';

/// かざり・枠の値段(植物には値段が無い。issue #108)。
String seedCostText(int c) => '🌱 $c';

/// 開いたときに届いたたね(おかえりの板に一行)。
String seedGainText(int n) => L10n.lang.value == Lang.ja
    ? '🌱 たねが $n つ届きました'
    : '🌱 $n seed${n == 1 ? '' : 's'} arrived';

/// 週の手紙を読んだときのたね。
String seedLetterText(int n) => L10n.lang.value == Lang.ja
    ? '🌱 お手紙のお礼に、たねが $n つ届きました'
    : '🌱 $n seeds came with the letter';

/// 目覚ましで起きた朝の「朝露のたね」。
String seedMorningText(int n) => L10n.lang.value == Lang.ja
    ? '🌱 朝露のたねが $n つ、庭に落ちました'
    : '🌱 $n seed of morning dew fell into your garden';

/// 記念の日。累計の開いた日数(連続ではない)。休んでも減らない。
String milestoneText(int days) => L10n.lang.value == Lang.ja
    ? '🪶 庭に通った日が $days 日になりました'
    : '🪶 You have visited your garden on $days days';

// ── 長期の記録(issue #75): 庭のこよみ・多様性・回数クラブ・タイムカプセル ──────
// 実際にあったことだけ。急かさない・責めない。期限切れも、残り日数も、「あと◯」も言わない。

String _lj(String ja, String en) => L10n.lang.value == Lang.ja ? ja : en;

String calEntryTitle() => _lj('🗓 庭のこよみと記録', '🗓 Your garden almanac');
String calEntrySub() => _lj(
  '初鳴き・初花・多様さ・来訪の節目・未来への手紙。記録があれば、庭の歩みとつながりの庭も。見たいときだけ。',
  'First songs, first blooms, variety, visit milestones, letters to the future — and, once there is something to show, your garden’s walk and connected garden. Only when you want to look.',
);
String calTitle() => _lj('庭のこよみ', 'Garden almanac');
String calNote() => _lj(
  'ここにあるのは、あなたの庭で実際にあったことだけです。この機能が入る前のことは書いてありません。減ったり、消えたりもしません。',
  'Only what really happened in your garden is here. Nothing before this feature is written, and nothing ever shrinks or expires.',
);
String calSongHead() => _lj(
  '🐦 初鳴き(その年はじめて声を聞いた日)',
  '🐦 First songs (the first day of each year you heard a bird)',
);
String calSongNote() => _lj(
  '庭に来てくれた日・声が聞こえた日を書いています(アプリを開いたときに分かった日です)。',
  'Days a bird came or its voice was heard, as noticed when you opened the app.',
);
String calBloomHead() => _lj(
  '🌸 初花・初実り(その年はじめて見た日)',
  '🌸 First blooms and fruits (the first day of each year you saw them)',
);
String calBloomNote() => _lj(
  '庭に植えたものが、咲いている・実っている月にアプリを開いた日です。季節の絵を出しているときだけ書かれます。',
  'The day you opened the app in a month when a plant of yours was blooming or fruiting. Only recorded while seasonal plant forms are shown.',
);
String calNothing() => _lj(
  'まだ記録はありません。ここは、庭で何かあったときに自然に増えます。',
  'Nothing yet. This fills in by itself as things happen in the garden.',
);
String calYear(int y) => _lj('$y年', '$y');
String calDay(String ymd) {
  final p = ymd.split('-');
  final m = int.parse(p[1]), d = int.parse(p[2]);
  return L10n.lang.value == Lang.ja
      ? '$m月$d日'
      : '${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][m - 1]} $d';
}

String calDayFull(String ymd) {
  final p = ymd.split('-');
  return L10n.lang.value == Lang.ja
      ? '${p[0]}年${int.parse(p[1])}月${int.parse(p[2])}日'
      : '${calDay(ymd)}, ${p[0]}';
}

String calBloomLabel(String name) => _lj('$name(花)', '$name (bloom)');
String calFruitLabel(String name) => _lj('$name(実)', '$name (fruit)');

String divHead() => _lj('🌷 庭の多様さ', '🌷 Garden variety');
/// 会った種数だけ(%は出さない。issue #142)。
String divBuilding(int met) => _lj(
  'これまでに会った鳥 $met種',
  '$met species met so far',
);
String divFull(String land) => _lj(
  '🌸 満開 — $landの庭は、多様な鳥でにぎわっています。ここから先を追いかけなくて大丈夫です。',
  '🌸 Full bloom — your $land garden is alive with variety. There is nothing more to chase.',
);
String divFullOn(String ymd) => _lj(
  '満開になった日: ${calDayFull(ymd)}',
  'Full bloom reached: ${calDayFull(ymd)}',
);
String divWhy() => _lj(
  'ふやすのは回数ではなく、種類です。同じ鳥が何度来ても数字は動きません。会った種は減らないので、数字も下がりません。',
  'It grows with kinds of birds, not visits. The same bird coming again changes nothing, and since met species never go away, it never drops.',
);

String clubHead() => _lj('🎟 来訪の節目(回数クラブ)', '🎟 Visit milestones');
String clubNote() => _lj(
  '来てくれた回数の節目を、届いた日と一緒に残しています。この機能が入ってからの回数です。目標や残りの回数は出しません。',
  'Milestones of visits, kept with the day they were reached. Counted since this feature arrived. No targets or counts-to-go are shown.',
);
String clubGarden(int n) => _lj('庭全体で $n回', '$n visits in the whole garden');
String clubSpecies(String name, int n) =>
    _lj('$name $n回クラブ', '$name · $n visits club');
String clubOne(int n) => _lj('🎟 $n回クラブ', '🎟 $n-visit club');

String capHead() =>
    _lj('✉️ 未来の自分への手紙(種のタイムカプセル)', '✉️ Letter to the future (time capsule)');
String capNote() => _lj(
  '手紙に封をして、未来の日付まで待ちます。日が来てからは、いつ開いてもかまいません。逃しても何も起きません。いつでも取り消せます。',
  'Seal a letter until a future date. Once the day comes, open it whenever you like; missing it costs nothing, and you can discard it any time.',
);
String capSealButton() => _lj('封をする', 'Seal a letter');
String capHint() => _lj('未来の自分へ、ひとこと', 'A few words to your future self');
String capPickDate() => _lj('開ける日を選ぶ', 'Pick the day to open');
String capSealed(String ymd) =>
    _lj('${calDayFull(ymd)}に開けます', 'Opens on ${calDayFull(ymd)}');
String capReady(String ymd) => _lj(
  '開けられます(${calDayFull(ymd)}から)',
  'Ready to open (since ${calDayFull(ymd)})',
);
String capOpenedOn(String ymd) =>
    _lj('${calDayFull(ymd)}に開けました', 'Opened on ${calDayFull(ymd)}');
String capSealedOn(String ymd) =>
    _lj('封をした日: ${calDayFull(ymd)}', 'Sealed on ${calDayFull(ymd)}');
String capThen(int met, int visits) => _lj(
  '封をしたときの庭: 会った鳥 $met種・数えた来訪 $visits回',
  'Your garden then: $met species met, $visits visits counted',
);
String capNow(int met, int visits) => _lj(
  'いまの庭: 会った鳥 $met種・数えた来訪 $visits回',
  'Your garden now: $met species met, $visits visits counted',
);
String capDiscard() => _lj('取り消す', 'Discard');
String capDiscardAsk() => _lj(
  'この手紙を取り消しますか? 元には戻せません。',
  'Discard this letter? It cannot be brought back.',
);
String capCancel() => _lj('やめる', 'Cancel');
String capClose() => _lj('閉じる', 'Close');
String capErr(String why) => switch (why) {
  'empty' => _lj('手紙が空です。', 'The letter is empty.'),
  'full' => _lj(
    '封をできる手紙は$kCapsuleCapHintまでです。開いたものを取り消すと空きます。',
    'You can keep up to $kCapsuleCapHint letters. Discard an opened one to make room.',
  ),
  'past' => _lj('開ける日は、明日以降にしてください。', 'Pick a day from tomorrow on.'),
  'far' => _lj('開ける日は、3年先までです。', 'Pick a day within 3 years.'),
  _ => _lj('封をできませんでした。', 'Could not seal it.'),
};
const int kCapsuleCapHint = 12;

// ── しまってある週の手紙(#128) ──
String letterShelfEntryTitle() => L10n.lang.value == Lang.ja ? '📮 しまってある手紙' : '📮 Letters kept';
String letterShelfEntrySub() => L10n.lang.value == Lang.ja
    ? '届いたときの文面のまま、とってあります。見たいときだけ。'
    : 'Kept just as they arrived. Only when you want to look.';
String letterShelfTitle() => L10n.lang.value == Lang.ja ? 'しまってある手紙' : 'Letters kept';
String letterShelfNote() => L10n.lang.value == Lang.ja
    ? '届いた手紙を、届いたときの文面のままとってあります。作り直したものではありません。'
    : 'Each letter is kept as it arrived, not rebuilt afterwards.';
String letterShelfWeek(DateTime a, DateTime b) =>
    '${letterDay(a)} – ${letterDay(b)}';
