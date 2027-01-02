/// 今朝きてくれた鳥の1枚(CEO 2026-11-18 承認)。
///
/// 戦略 `2026-11-18_戦略_季節と遊ぶ人の1枚で広げる.md` 方針2「遊んでいる人の1枚を
/// 入口にする」。旅かえるの写真、Pokémon Sleep の朝の結果に当たるもの。
/// 毎朝違い、目覚ましを使う人にだけ届く。
///
/// 守ること:
///  - **出すのは、ネイティブが実際に音を足した鳥だけ**(`Alarm.ringingBirds`)。
///    予定の鳥を出すと、鳴いていない鳥の名前が出る(原則4)。
///  - 日付は数字だけ(`11/18`)。言語の切り替えに左右されない。
library;

import 'dart:async' show unawaited;

import 'package:flutter/material.dart';

import '../credits.dart';
import '../garden/attachment.dart' show dayKeyOf;
import '../garden/first_bird.dart' show birdsForPlant;
import '../garden/why_came.dart' show receiptSentence;
import '../garden/garden_state.dart' show Garden;
import '../garden/seeds.dart' show kSeedMorning;
import '../garden/silhouette.dart' show BirdChip;
import '../i18n.dart';
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import 'alarm.dart';

/// 1枚に書く日付。月/日 の数字だけ。
String morningDateLine(DateTime d) => '${d.month}/${d.day}';

/// 鳥の絵。大きい絵(`_detail.png`)があればそちら。無ければ庭の絵、それも無ければちびドットを拡大する。
Widget _plate(String id, double size) {
  final path = Garden.detailIds.contains(id)
      ? 'assets/sprites/${id}_detail.png'
      : (Garden.spriteIds.contains(id) || !Garden.chibiDots.containsKey(id))
          ? 'assets/sprites/$id.png'
          : 'assets/sprites/chibi/$id.png';
  return ClipRRect(
    borderRadius: BorderRadius.circular(size >= 120 ? 16 : 10),
    child: Image.asset(path,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        errorBuilder: (_, _, _) =>
            BirdMark(size: size * 0.8, color: const Color(0xFF8A9A7B))),
  );
}

Widget _credit(String id, {double size = 12}) {
  final line = creditLine(id);
  if (line == null) return const SizedBox.shrink();
  return Text(line,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: size, height: 1.35, color: kSub));
}

/// 1枚の中身。1羽なら大きく、2〜3羽なら並べる。
class MorningCard extends StatelessWidget {
  final List<String> birds;
  final DateTime date;
  const MorningCard({super.key, required this.birds, required this.date});

  @override
  Widget build(BuildContext context) {
    final one = birds.length == 1;
    return SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(morningDateLine(date),
              style: const TextStyle(
                  fontSize: 13, letterSpacing: 0.8, color: kSub)),
          const SizedBox(height: 12),
          if (one) ...[
            _plate(birds.single, 200),
            const SizedBox(height: 12),
            Text(alarmBirdName(birds.single),
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w700, color: kInk)),
            const SizedBox(height: 8),
            _credit(birds.single, size: 13),
          ] else
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 16,
              children: [
                for (final b in birds)
                  SizedBox(
                    width: 104,
                    child: Column(children: [
                      _plate(b, 96),
                      const SizedBox(height: 8),
                      Text(alarmBirdName(b),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: kInk)),
                      const SizedBox(height: 4),
                      _credit(b, size: 11),
                    ]),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// 朝の植栽3択(issue #64)。**採点しない・時刻で変えない**: 庭にまだ植わっていない植物のうち、
/// 植えられるもの(植栽は常に無料)から、**まだ会っていない鳥につながる数が多い順**に最大 [max] 件。
/// 並べ方は「つながる鳥」という事実だけ(来訪の確率には触れない)。庭がいっぱいなら空。
List<String> morningChoices(Garden g, {int max = 3}) {
  if (g.planted.length >= g.maxPlants) return const [];
  final scored = <({String id, int fresh})>[];
  for (final p in g.availablePlants) {
    if (g.planted.contains(p)) continue;
    final birds = birdsForPlant(g, p);
    final fresh = birds
        .where((b) => !(g.discovered.contains(b) || (g.observed[b] ?? 0) > 0))
        .length;
    scored.add((id: p, fresh: fresh));
  }
  scored.sort((a, b) {
    final c = b.fresh.compareTo(a.fresh);
    if (c != 0) return c;
    return a.id.compareTo(b.id);
  });
  return [for (final e in scored.take(max)) e.id];
}

/// 朝レシート(issue #73): **きのうから今朝までに**庭に来てくれた鳥と、その因果の一文(最大 [max] 件)。
///
/// 来訪の記録(`GardenLog`)は**日付だけ**で時刻を持たないので、「昨夜〜今朝」は
/// 「きのうと今日の記録」として言う(夜中の来訪だけを切り出すとは言わない)。
/// 因果の一文は食物網でつながるときだけ(`receiptSentence`)。つながりが無い鳥は、一文なしで名前だけ。
/// **採点しない**。来た鳥が1羽もいなければ空(何も言わない)。
List<({String bird, String? sentence})> morningReceipts(Garden g, DateTime now,
    {int max = 3}) {
  final today = dayKeyOf(now);
  final yesterday = dayKeyOf(DateTime(now.year, now.month, now.day - 1));
  final seen = <String>[];
  for (final e in g.log.events) {
    if (e.close) continue;
    if (e.day != today && e.day != yesterday) continue;
    if (!g.data.birds.containsKey(e.bird) || seen.contains(e.bird)) continue;
    seen.add(e.bird);
  }
  return [
    for (final b in seen.take(max)) (bird: b, sentence: receiptSentence(g, b)),
  ];
}

/// 目覚ましを止めたあとに出す。鳴いた鳥がいなければ何もしない。
///
/// [garden] があれば、**朝露のたね**(1日1回)を庭に落とし、その場で植えるものを3つ見せる
/// (関係プレビュー付き)。**起床時刻・スヌーズ・睡眠時間では変えない**。植えなくても何も失わない。
Future<void> showMorningCard(BuildContext context, List<String> birds,
    {DateTime? now, Garden? garden, VoidCallback? onChanged}) async {
  if (birds.isEmpty) return;
  final date = now ?? DateTime.now();
  final g = garden;
  final gained = g != null && g.pocket.grantMorning(date);
  if (gained) {
    g.save().ignore();
    onChanged?.call();
  }
  return showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setCard) {
      return AlertDialog(
        title: Text(t('Your morning callers'), textAlign: TextAlign.center),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          MorningCard(birds: birds, date: date),
          if (g != null) ..._receiptRows(g, date),
          if (g != null) ...[
            const SizedBox(height: 14),
            if (gained)
              Text(seedMorningText(kSeedMorning),
                  key: const ValueKey('morning_seed_line'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, height: 1.45, color: kSub)),
            ..._pickRows(ctx, g, setCard, onChanged),
          ],
        ])),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(ctx), child: Text(t('Close'))),
        ],
      );
    }),
  );
}

/// 止めた記録(ネイティブの `stopped_days`)に**今日**が入っているか。issue #209。
///
/// 「止めた」ことの証拠であって「起きた」証明ではない(#148 の線引き)。
/// 過去の日は今日の朝に数えない(さかのぼって渡さない)。
bool stoppedTodayIn(Iterable<String> stoppedDays, DateTime now) =>
    stoppedDays.contains(dayKeyOf(now));

/// アプリが閉じていて、通知から止めた朝に、あとから**朝露のたね＋植栽3択**を届ける(issue #209)。
///
/// 届けるのは、ネイティブが「今日止めた」と記録しているときだけ。鳴いた鳥は残っていないので
/// 「今朝の1枚」(鳥の写真)は作らない(推測で作らない)。朝露は `grantMorning` の1日1回のままで、
/// アプリ内で止めた朝に渡してあれば何も出さない(二重に渡さない・二重に出さない)。
/// 量・上限は変えない。失敗しても例外は出さず、何も起きなかったことにする(fail-open)。
/// 出したら true。
Future<bool> showMorningFromStopRecord(BuildContext context,
    {required List<String> stoppedDays,
    String? birdsDay,
    List<String> birds = const [],
    DateTime? now,
    Garden? garden,
    VoidCallback? onChanged}) async {
  try {
    final g = garden;
    final date = now ?? DateTime.now();
    if (g == null || !stoppedTodayIn(stoppedDays, date)) return false;
    if (!g.pocket.grantMorning(date)) return false;
    g.save().ignore();
    onChanged?.call();
    // 今朝の1枚(issue #211): ネイティブが「今日」に実際に鳴らしたと記録した鳥がいるときだけ。
    // 日付が今日でなければ出さない(さかのぼらない)。朝露と同じ1回の中でしか出ないので二重にならない。
    final callers = birdsDay == dayKeyOf(date) ? birds : const <String>[];
    if (!context.mounted) return true;
    unawaited(showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setCard) {
        return AlertDialog(
          title: Text(
              callers.isEmpty ? t('Good morning') : t('Your morning callers'),
              textAlign: TextAlign.center),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (callers.isNotEmpty) ...[
              MorningCard(birds: callers, date: date),
              const SizedBox(height: 14),
            ],
            Text(seedMorningText(kSeedMorning),
                key: const ValueKey('morning_seed_line'),
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 13, height: 1.45, color: kSub)),
            ..._pickRows(ctx, g, setCard, onChanged),
          ])),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(ctx), child: Text(t('Close'))),
          ],
        );
      }),
    ));
    return true;
  } catch (_) {
    return false;
  }
}

/// 植栽3択の行。植えたら、その行だけ「植えました」に変わる(閉じなくてよい)。
List<Widget> _pickRows(BuildContext ctx, Garden g, StateSetter setCard,
    VoidCallback? onChanged) {
  final choices = morningChoices(g);
  if (choices.isEmpty) return const [];
  return [
    const SizedBox(height: 10),
    Text(t('Plant something now?'),
        textAlign: TextAlign.center,
        style: const TextStyle(
            fontSize: 14, fontWeight: FontWeight.w600, color: kInk)),
    for (final p in choices)
      ListTile(
        key: ValueKey('morning_pick_$p'),
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Text('${g.data.plants[p]?['icon'] ?? '🌱'}',
            style: const TextStyle(fontSize: 22)),
        title: Text(nameOf(g.data.plants[p], p),
            style: const TextStyle(fontSize: 15, color: kInk)),
        subtitle: Wrap(spacing: 4, children: [
          for (final b in birdsForPlant(g, p).take(4))
            BirdChip(g, b,
                seen: g.discovered.contains(b) || (g.observed[b] ?? 0) > 0,
                size: 24),
        ]),
        onTap: () async {
          if (!g.plant(p)) return;
          await g.save();
          onChanged?.call();
          setCard(() {});
        },
      ),
  ];
}

/// 朝レシートの行(きのうから今朝までの来訪)。無ければ空。
List<Widget> _receiptRows(Garden g, DateTime date) {
  final rs = morningReceipts(g, date);
  if (rs.isEmpty) return const [];
  return [
    const SizedBox(height: 14),
    Text(L10n.lang.value == Lang.ja ? 'きのうから、庭に来てくれた鳥' : 'Visitors since yesterday',
        key: const ValueKey('morning_receipt_head'),
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kInk)),
    const SizedBox(height: 4),
    for (final r in rs)
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
            r.sentence ??
                (L10n.lang.value == Lang.ja
                    ? '${_gardenBirdName(g, r.bird)}が来てくれました。'
                    : '${_gardenBirdName(g, r.bird)} visited.'),
            key: ValueKey('morning_receipt_${r.bird}'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, height: 1.45, color: kSub)),
      ),
  ];
}

String _gardenBirdName(Garden g, String id) => nameOf(g.data.birds[id], id);
