/// ポップアップ2つ。`app.py` の `_obs_dialog` / `_welcome_dialog` の移植。
///
/// **想定で作らず、あった仕組みをそのまま移した**(CEO 2026-08-16)。
/// 現行の作りで、写して意味のある決まりごと:
///
///  1. **一度に開くのは1つだけ。出会い(儀式直後)が「おかえり」より優先。**
///     (Python: `if ritual_flash: ... elif welcome_popup: ...`)
///  2. **「おかえり」は、留守のあいだに何かあった時だけ出す。** 毎回は出さない。
///  3. 「はじめまして」の判定は **図鑑への新規登録(discovered)かどうか**。
///     観察回数では見ない — 回数で見ると、既に図鑑に載っている鳥にまで
///     「はじめての観察!」が出てしまう(Python のコメントに残っている不一致)。
///  4. 来た鳥は **6件まで**、去った鳥は **5件まで**(名前は重複を除く)。
///  5. 留守が長いほど言い方が変わる: 48時間以上 → 「{n}日ぶり」、
///     2時間以上 → 「しばらくぶり」、それ未満 → 何も言わない。
///  6. 来た鳥がいれば、最後に**ラジオへ誘う**(会う→聴くの輪を閉じる)。
///
/// 文言は出荷済みの英語(`i18n.py` の TRANSLATIONS)をそのまま使う。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:toris_core/toris_core.dart' as core;

import '../credits.dart';
import '../i18n.dart';
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import 'arrival_beats.dart';
import 'garden_state.dart';
import 'milestone_card.dart';
import 'regulars.dart' show BondEvent;
import 'why_came.dart';
import 'postcard.dart';
import 'silhouette.dart';

/// 出会えた鳥1件。
class MetBird {
  final String id;

  /// **図鑑に新しく載った**か(観察回数ではない)。
  final bool first;
  const MetBird(this.id, this.first);
}

/// 留守のあいだの出来事。
class AwayReport {
  final double hoursAway;
  final List<MetBird> arrivals;

  /// 去った鳥の**表示名**(重複を除いた順)。
  final List<String> departures;

  /// 撹乱で倒れた植物の表示名。
  final List<String> lostPlants;

  /// 起きた撹乱の一文(`disturbance_story`)。倒れなかった回も語る。
  final List<String> disturbanceStories;

  /// 立ち寄りの要約(`summarize_events`)。無ければ空。
  final String summary;
  const AwayReport({
    required this.hoursAway,
    required this.arrivals,
    required this.departures,
    required this.lostPlants,
    this.disturbanceStories = const [],
    this.summary = '',
    this.heard = 0,
    this.beat = ArrivalBeat.none,
    this.familiar,
    this.favorite,
    this.quietVisit = false,
    this.seedGain = 0,
    this.milestones = const [],
    this.bondLines = const [],
    this.bondEvents = const [],
  });

  /// 開いたときに届いたたね(毎日ぶん・初めて会った鳥ぶん)。**この板を出すかには効かない**(出すときに一行添える)。
  final int seedGain;

  /// 迎えた記念の日(累計の開いた日数。3/7/14/30)。
  final List<int> milestones;

  /// なかよしの段が上がった・節目を迎えた一行(issue #74。**起きたことだけ**。この板を出すかには効かない)。
  final List<String> bondLines;

  /// 同じ出来事(羽根のカードの入口用。節目の mark は含まない)。
  final List<BondEvent> bondEvents;

  /// 推し(issue #61)が実際に来てくれたときの一文(`favoriteArrivalLine`)。来訪の仕組みは変えない。
  final String? favorite;

  /// 声→着地の2コマにする1羽(`planArrivalBeat`)。none なら今までどおりの行。
  final ArrivalBeat beat;

  /// 知っている顔の一文(`familiarLine`)。実際に起きた来訪・庭にいる顔だけから組む。
  final String? familiar;

  /// 新種も来訪も無い日に、その日はじめて開いて、しばらく留守だったとき、知っている顔の一文だけで出す板。
  final bool quietVisit;

  /// 留守のあいだに声が聞こえた鳥の数(名前は明かさない)。**この板を出すかには効かない**(出すときに一行だけ添える)。
  final int heard;

  /// **何かあった時だけ出す。** 毎回は出さない(Python と同じ条件)。
  bool get worthShowing =>
      arrivals.isNotEmpty ||
      departures.isNotEmpty ||
      lostPlants.isNotEmpty ||
      disturbanceStories.isNotEmpty ||
      milestones.isNotEmpty ||
      (quietVisit && familiar != null);
}

Widget _plate(Garden g, String birdId, double size) {
  final sprite = g.spriteFor(birdId);
  if (sprite != null) {
    return Image.asset(sprite,
        width: size, height: size, filterQuality: FilterQuality.none);
  }
  return BirdMark.forBird(
      (g.data.birds[birdId] as Map?)?.cast<String, dynamic>(), size: size);
}

/// 名前のある子が来たら「ルリツグミのピョンタ」(`Garden.labelFor`)。
String _name(Garden g, String birdId) => g.labelFor(birdId);

/// 🪶 出会えた。儀式のあと。
/// 一度きりの一言の札。お知らせの下に、静かに1つだけ出す。
Widget _hintCard(String text) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F1DE),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text,
          style: const TextStyle(fontSize: 13, height: 1.45, color: kInk)),
    );

/// 名前をつける / 変える。[rename] があれば変える(空にすると外れる)。
/// 図鑑と、6回目に近くで会えたその場の両方から呼ぶ。
Future<bool> showNameDialog(BuildContext context, Garden g, String id,
    {String? rename}) async {
  final c = TextEditingController(text: rename ?? '');
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t("It's used to you now")),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          _plate(g, id, 48),
          const SizedBox(width: 12),
          Expanded(
              child: Text(nameOf(g.data.birds[id], id),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: kInk))),
        ]),
        const SizedBox(height: 12),
        Text(t('Give it a name. It will show up in your garden and guide.'),
            style: const TextStyle(fontSize: 14, height: 1.5, color: kSub)),
        const SizedBox(height: 8),
        TextField(
          controller: c,
          autofocus: true,
          maxLength: 12,
          decoration: InputDecoration(hintText: t('Name')),
        ),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: Text(t('Later'))),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text), child: Text(t('Save'))),
      ],
    ),
  );
  if (name == null) return false;
  if (rename != null) {
    g.renameNickname(id, rename, name);
  } else {
    g.addNickname(id, name);
  }
  return true;
}

Future<void> showMetBirdPopup(
    BuildContext context, Garden g, List<MetBird> met, {String? hint}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('🪶 It came close')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // **1羽なら、撮れる1枚にする**(2026-11-17 CEO「コンセプトが強く出るように、
            // マーケ素材をとって発する」)。大きいドット絵・名前・学名・録音者が
            // 一画面に収まり、後ろでは儀式の声が鳴り続けている。これがそのまま
            // ストアの1枚目と動画の冒頭になる。
            if (met.length == 1)
              _metMoment(g, met.single)
            else
              for (final m in met) _metRow(g, m),
            if (hint != null) _hintCard(hint),
          ],
        ),
      ),
      actions: [
        // 出会えた1羽は、ポストカードにできる(任意。閉じても何も失わない)。
        if (met.length == 1)
          TextButton.icon(
            key: const ValueKey('met_postcard'),
            onPressed: () {
              Navigator.pop(ctx);
              showPostcardSheet(context, g, birdId: met.single.id, onChanged: g.save);
            },
            icon: const Icon(Icons.photo_camera_outlined, size: 18),
            label: Text(L10n.lang.value == Lang.ja ? 'ポストカード' : 'Postcard'),
          ),
        FilledButton(
            onPressed: () => Navigator.pop(ctx), child: Text(t('Close'))),
      ],
    ),
  );
}

String _metLine(MetBird m) => m.first
    ? t('✨ Nice to meet you! Newly added to your guide')
    : t("It came right up to you. A special mark in your guide.");

String? _scientific(Garden g, String id) {
  final s = '${(g.data.birds[id] as Map?)?['scientific'] ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

Widget _credit(String id, {bool center = false}) {
  final line = creditLine(id);
  if (line == null) return const SizedBox.shrink();
  return Text(line,
      textAlign: center ? TextAlign.center : TextAlign.start,
      style: const TextStyle(fontSize: 13, height: 1.4, color: kInk));
}

/// 撮れる1枚の絵。**大きい絵(`_detail.png`、1024px)があればそちら**。
/// 64px の庭用の絵は、`fit` を付けないと拡大されない(Image の既定は縮小だけ)。
Widget _momentPlate(Garden g, String birdId, double size) {
  final sprite = g.detailSpriteFor(birdId) ?? g.spriteFor(birdId);
  if (sprite == null) return _plate(g, birdId, size);
  // 大きい絵は白地の正方形なので、角を丸めてカードになじませる。
  return ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: Image.asset(sprite,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none),
  );
}

Widget _metMoment(Garden g, MetBird m) {
  final sci = _scientific(g, m.id);
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: SizedBox(
      width: double.infinity,
      child: Column(
        children: [
          _momentPlate(g, m.id, 200),
          const SizedBox(height: 12),
          Text(_name(g, m.id),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w700, color: kInk)),
          if (sci != null)
            Text(sci,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 13, fontStyle: FontStyle.italic, color: kSub)),
          const SizedBox(height: 10),
          _credit(m.id, center: true),
          const SizedBox(height: 8),
          Text(_metLine(m),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, height: 1.4, color: kSub)),
        ],
      ),
    ),
  );
}

Widget _metRow(Garden g, MetBird m) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _plate(g, m.id, 56),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_name(g, m.id),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700, color: kInk)),
                _credit(m.id),
                const SizedBox(height: 4),
                Text(_metLine(m),
                    style: const TextStyle(
                        fontSize: 13, height: 1.4, color: kSub)),
              ],
            ),
          ),
        ],
      ),
    );

/// 来た鳥の1行(着地したあとの姿)。2コマの2コマ目も、2コマにしない鳥もこれ。
Widget _arrivalRow(Garden g, MetBird a) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _plate(g, a.id, 44),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              // 来た瞬間に図鑑へ載る(出会いの再設計 2026-12-27。「耳を澄ます」は登録の条件ではない)。
              a.first
                  ? (L10n.lang.value == Lang.ja
                      ? '✨ ${_name(g, a.id)}が来てくれた! ${t('Newly added to your guide')}'
                      : '✨ ${_name(g, a.id)} came to visit! ${t('Newly added to your guide')}')
                  : (L10n.lang.value == Lang.ja
                      ? '${_name(g, a.id)}が来てくれていました'
                      : '${_name(g, a.id)} had come by'),
              style: const TextStyle(fontSize: 14, height: 1.4, color: kInk),
            ),
          ),
        ],
      ),
    );

/// 来訪レシート(issue #73)。「ナンテンの実を食べに、ヒヨドリが来ました。」食物網でつながるときだけ。
/// つながりが無ければ何も出さない(でっち上げない)。
Widget _receiptLine(Garden g, MetBird a) {
  final s = receiptSentence(g, a.id);
  if (s == null) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(left: 56, bottom: 10),
    child: Text(s,
        key: ValueKey('receipt_${a.id}'),
        style: const TextStyle(fontSize: 12.5, height: 1.4, color: kSub)),
  );
}

/// 来た鳥の1行 + 来訪レシート。名前を含むので、2コマのときは着地したあと(`landed`)にだけ出る。
Widget _arrivalWithReceipt(Garden g, MetBird a) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [_arrivalRow(g, a), _receiptLine(g, a)],
    );

/// 声→着地の2コマ(issue #51)。1コマ目は「♪ 声が聞こえます…」(シルエット+♪+文言。消音でも伝わる)、
/// 2コマ目は着地した姿([landed])。**もう起きた来訪の見せ方**で、到来の仕組みには触れない。
/// タップで2コマ目へ飛ばせる。動きを減らす設定のときは1コマ目を出さない。
class _ArrivalReveal extends StatefulWidget {
  final Garden g;
  final MetBird bird;
  final ArrivalBeat beat;
  final Widget landed;
  const _ArrivalReveal(
      {super.key,
      required this.g,
      required this.bird,
      required this.beat,
      required this.landed});

  @override
  State<_ArrivalReveal> createState() => _ArrivalRevealState();
}

class _ArrivalRevealState extends State<_ArrivalReveal> {
  Timer? _timer;
  bool _landed = false;
  bool _started = false;

  void _land() {
    _timer?.cancel();
    if (mounted && !_landed) setState(() => _landed = true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _landed = true;
      return;
    }
    _timer = Timer(Duration(milliseconds: widget.beat.firstFrameMs), _land);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ja = L10n.lang.value == Lang.ja;
    final voice = Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        key: const ValueKey('arrival_voice_frame'),
        children: [
          BirdChip(widget.g, widget.bird.id, seen: false, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              ja
                  ? '♪ 声が聞こえます…(タップで姿を見る)'
                  : '♪ A voice drifts in… (tap to see)',
              style: const TextStyle(fontSize: 14, height: 1.4, color: kSub),
            ),
          ),
        ],
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _land,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        child: _landed
            ? KeyedSubtree(
                key: const ValueKey('arrival_landed_frame'),
                child: widget.landed)
            : voice,
      ),
    );
  }
}

/// 🌿 おかえりなさい。留守のあいだの出来事。
///
/// **「Lost」「Left」はここにだけ出す**(CEO 2026-08-16「ガーデンの lost left
/// とかはポップにだけあればいい」)。庭の画面に常設すると、痩せたことを
/// ずっと突きつけることになる。
Future<void> showWelcomeBackPopup(
    BuildContext context, Garden g, AwayReport r, {String? hint}) {
  final h = r.hoursAway;
  final ja = L10n.lang.value == Lang.ja;
  final lead = h >= 48
      ? (ja
          ? awayLeadJa(h)
          : "It's been ${(h / 24).floor()} days. While you were away —")
      : (h >= 2
          ? (ja
              ? awayLeadJa(h)
              : "It's been a little while. While you were away —")
          : null);

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('🌿 Welcome back')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (lead != null) ...[
              Text(lead,
                  style: const TextStyle(fontSize: 13, color: kSub)),
              const SizedBox(height: 8),
            ],
            // 立ち寄りの要約(1種なら名前で、複数種なら件数と種数で)
            if (r.summary.isNotEmpty) ...[
              Text(
                  ja
                      ? awayHeadlineJa(r.summary)
                      : core.awayHeadline(r.summary),
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600, color: kInk)),
              const SizedBox(height: 12),
            ],
            // 来た鳥は6件まで
            for (final a in r.arrivals.take(6))
              if (r.beat.birdId == a.id)
                _ArrivalReveal(
                  key: ValueKey('arrival_reveal_${a.id}'),
                  g: g,
                  bird: a,
                  beat: r.beat,
                  landed: _arrivalWithReceipt(g, a),
                )
              else
                _arrivalWithReceipt(g, a),
            // 推しが来てくれたとき(実際の来訪だけ)。
            if (r.favorite != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(r.favorite!,
                    key: const ValueKey('favorite_line'),
                    style: const TextStyle(
                        fontSize: 13, height: 1.45, fontWeight: FontWeight.w600, color: kInk)),
              ),
            // 知っている顔の一文(実際に起きた来訪・いまの庭だけから)。
            if (r.familiar != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(r.familiar!,
                    key: const ValueKey('familiar_line'),
                    style: const TextStyle(fontSize: 13, height: 1.45, color: kInk)),
              ),
            // 声が聞こえた(まだ姿は見ていない)。名前は明かさず、図鑑に痕跡が残ったことだけ。
            if (r.heard > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                    t('♪ A voice you do not know came from nearby. A trace is kept in your guide.'),
                    style: const TextStyle(fontSize: 13, height: 1.4, color: kSub)),
              ),
            // 記念の日と、届いたたね(いずれも実際にあったことだけ)。
            for (final m in r.milestones)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(milestoneText(m),
                    key: ValueKey('milestone_$m'),
                    style: const TextStyle(fontSize: 13, height: 1.45, color: kInk)),
              ),
            for (final l in r.bondLines)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(l,
                    key: const ValueKey('bond_line'),
                    style: const TextStyle(fontSize: 13, height: 1.45, color: kInk)),
              ),
            for (final e in r.bondEvents)
              if (e.mark == null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    key: ValueKey('bond_card_${e.bird}_${e.tier}'),
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: kInk),
                    onPressed: () => showMilestoneCardSheet(context, g, e.bird, tier: e.tier, live: true),
                    child: Text(milestoneCardEntryLabel(), style: const TextStyle(fontSize: 13)),
                  ),
                ),
            if (r.seedGain > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(seedGainText(r.seedGain),
                    key: const ValueKey('seed_gain_line'),
                    style: const TextStyle(fontSize: 13, height: 1.45, color: kSub)),
              ),
            // 去った鳥は5件まで
            if (r.departures.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                    L10n.lang.value == Lang.ja
                        ? departuresJa(r.departures.take(5).toList())
                        : '🕊 ${r.departures.take(5).join(', ')} set off on their way',
                    style: const TextStyle(fontSize: 13, color: kSub)),
              ),
            // 撹乱は**一文で語る**。倒れなかった回も語る — 黙ると、
            // 嵐が来たこと自体が無かったことになる。
            for (final story in r.disturbanceStories)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(story,
                    style: const TextStyle(
                        fontSize: 13, height: 1.45, color: kSub)),
              ),
            // ⚠️ 前はここで、鳥が来るたびに「ラジオに新しい声が加わりました」と
            // 出していた。**ラジオで鳴くのは近くで会えた鳥だけ**なので、来ただけの
            // 鳥では嘘になる(2026-11-08 に気づいた)。代わりに、その時いちばん
            // 役に立つ一言を**一度だけ**出す(説明戦略。`garden_page` が選ぶ)。
            if (hint != null) ...[
              const SizedBox(height: 14),
              _hintCard(hint),
            ],
          ],
        ),
      ),
      actions: [
        // 来てくれた鳥を、ポストカードにできる(任意。閉じても何も失わない。issue #73 の導線)。
        if (r.arrivals.isNotEmpty && postcardBirds(g).isNotEmpty)
          TextButton.icon(
            key: const ValueKey('away_postcard'),
            onPressed: () {
              Navigator.pop(ctx);
              final pick = r.arrivals
                  .map((a) => a.id)
                  .firstWhere(postcardBirds(g).contains, orElse: () => postcardBirds(g).first);
              showPostcardSheet(context, g, birdId: pick, onChanged: g.save);
            },
            icon: const Icon(Icons.photo_camera_outlined, size: 18),
            label: Text(L10n.lang.value == Lang.ja ? 'ポストカード' : 'Postcard'),
          ),
        FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('View the garden'))),
      ],
    ),
  );
}

/// ✨ 最初の1羽が、植えた直後にその場で来てくれた(issue #49)。
/// 「なぜ来たか」は食物網の辺だけ(植物を食べる / 植物につく虫を食べる)。声は呼び出し側が鳴らす。
Future<void> showFirstBirdPopup(BuildContext context, Garden g, String birdId,
    {String? plant, bool viaInsect = false}) {
  final ja = L10n.lang.value == Lang.ja;
  final name = _name(g, birdId);
  // 来訪レシートと同じ言い方(部位つき)。つながりを引けなければ、いままでの言い方。
  final why = receiptSentence(g, birdId) ??
      (plant == null
      ? null
      : (ja
          ? (viaInsect
              ? '$plantにつく虫を目当てに、来てくれました。'
              : '$plantを食べに、来てくれました。')
          : (viaInsect
              ? 'It came for the insects on your $plant.'
              : 'It came to eat your $plant.')));
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const ValueKey('first_bird_popup'),
      title: Text(ja ? '✨ $nameが来てくれた!' : '✨ $name came to visit!'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _momentPlate(g, birdId, 160),
            const SizedBox(height: 10),
            if (why != null)
              Text(why,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, height: 1.45, color: kInk)),
            const SizedBox(height: 6),
            Text(t('Newly added to your guide'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: kSub)),
          ],
        ),
      ),
      actions: [
        FilledButton(
            onPressed: () => Navigator.pop(ctx), child: Text(t('View the garden'))),
      ],
    ),
  );
}
