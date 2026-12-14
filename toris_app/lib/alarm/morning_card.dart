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

import 'package:flutter/material.dart';

import '../credits.dart';
import '../garden/garden_state.dart' show Garden;
import '../i18n.dart';
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import 'alarm.dart';

/// 1枚に書く日付。月/日 の数字だけ。
String morningDateLine(DateTime d) => '${d.month}/${d.day}';

/// 鳥の絵。大きい絵(`_detail.png`)があればそちら。無ければ庭の絵を拡大する。
Widget _plate(String id, double size) {
  final path = Garden.detailIds.contains(id)
      ? 'assets/sprites/${id}_detail.png'
      : 'assets/sprites/$id.png';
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

/// 目覚ましを止めたあとに出す。鳴いた鳥がいなければ何もしない。
Future<void> showMorningCard(BuildContext context, List<String> birds,
    {DateTime? now}) async {
  if (birds.isEmpty) return;
  final date = now ?? DateTime.now();
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('Your morning callers'), textAlign: TextAlign.center),
      content: SingleChildScrollView(
          child: MorningCard(birds: birds, date: date)),
      actions: [
        FilledButton(
            onPressed: () => Navigator.pop(ctx), child: Text(t('Close'))),
      ],
    ),
  );
}
