/// 庭の「お手紙」の入口(issue #61)。先週(月〜日)に**実際にあったこと**だけを、庭で読める。
///
/// 守ること:
///  - **記録がある週だけ**出る。何も無かった週は、何も出さない(「何も無かった」と責めない)。
///  - 赤い印・未読の数・連続日数は無い。読まなくても何も失わない。押さなくても何も起きない。
///  - 通知は送らない(この版では。送るなら本人が選んだときだけ。設計文書を参照)。
library;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../ui/theme.dart';
import 'attachment.dart';
import 'garden_state.dart';
import 'seeds.dart';

class WeekLetterDoor extends StatelessWidget {
  final Garden g;

  /// 試験で「今日」を差し替えるための窓。
  final DateTime? now;

  /// 手紙を読んでたねが届いたあと、庭の表示を更新してもらう。
  final VoidCallback? onChanged;
  const WeekLetterDoor({super.key, required this.g, this.now, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final letter = weekLetter(g, now ?? DateTime.now());
    if (letter == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ListTile(
          key: const ValueKey('week_letter_door'),
          title: Text(t('📮 A letter from your garden'),
              style: const TextStyle(fontWeight: FontWeight.w700, color: kInk)),
          subtitle: Text(t('About last week. Read it whenever you like.'),
              style: const TextStyle(color: kSub, height: 1.4)),
          onTap: () async {
            await showWeekLetter(context, g, letter);
            onChanged?.call();
          },
        ),
      ),
    );
  }
}

Future<void> showWeekLetter(BuildContext context, Garden g, WeekLetter l) {
  final lines = letterParagraphs(g, l);
  // 読んだ週に1回だけ、たねが届く(読まなくても何も失わない。急かさない)。
  final gift = g.pocket.grantLetter(l.start);
  if (gift) g.save().ignore();
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const ValueKey('week_letter'),
      title: Text(t('📮 Last week in your garden')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < lines.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(lines[i],
                    style: TextStyle(
                        fontSize: i == lines.length - 1 ? 12 : 14,
                        height: 1.5,
                        color: i == lines.length - 1 ? kSub : kInk)),
              ),
            if (gift)
              Text(seedLetterText(kSeedLetter),
                  key: const ValueKey('seed_letter_line'),
                  style: const TextStyle(fontSize: 12, height: 1.5, color: kSub)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('Close'))),
      ],
    ),
  );
}
