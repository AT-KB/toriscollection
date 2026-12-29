/// 常連さんと庭守りの見せ方(issue #74)。**図鑑の中だけ**に出す。庭には進捗を常駐させない。
/// 数字は台帳にあるものだけ。次の段までの残りは**言わない**(予告ではなく、驚きで)。
library;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../ui/theme.dart';
import 'attachment.dart' show dayKeyOf;
import 'garden_state.dart';
import 'elapsed_card.dart';
import 'elapsed_marks.dart';
import 'milestone_card.dart';
import 'regulars.dart';

/// 常連さんの名前をつける・変える。[quick] なら最初の3種向けの「候補名1タップ」。
/// 名前をつけたら true。空にすると名前が外れる(記録は残る)。
Future<bool> showRegularNameDialog(BuildContext context, Garden g, String id,
    {bool quick = false}) async {
  final species = nameOf(g.data.birds[id], id);
  if (quick) g.book.markAsked(id);
  final picked = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const ValueKey('regular_name_dialog'),
      title: Text(namePromptTitle()),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(species, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 8),
        Text(namePromptBody(), style: const TextStyle(fontSize: 13, height: 1.5, color: kSub)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final n in nameCandidates(id))
            ActionChip(
              key: ValueKey('regular_cand_$n'),
              label: Text(n),
              onPressed: () => Navigator.pop(ctx, n),
            ),
        ]),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(nameLaterLabel())),
        TextButton(
          key: const ValueKey('regular_name_other'),
          onPressed: () async {
            final c = TextEditingController(text: g.book.nameOf(id) ?? '');
            final typed = await showDialog<String>(
              context: ctx,
              builder: (c2) => AlertDialog(
                content: TextField(
                    controller: c, autofocus: true, maxLength: kRegularNameMax,
                    decoration: InputDecoration(hintText: t('Name'))),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c2), child: Text(nameLaterLabel())),
                  FilledButton(onPressed: () => Navigator.pop(c2, c.text), child: Text(t('Save'))),
                ],
              ),
            );
            if (ctx.mounted && typed != null) Navigator.pop(ctx, typed);
          },
          child: Text(nameOtherLabel()),
        ),
      ],
    ),
  );
  if (picked == null) return false;
  g.book.setName(id, picked, today: dayKeyOf(DateTime.now()));
  return true;
}

/// 図鑑の1ページの「庭の常連さん」。名前・段・ポイント・羽根・節目・正直さの一文。
class RegularCard extends StatelessWidget {
  final Garden g;
  final String id;
  final Future<void> Function() onChanged;
  const RegularCard(this.g, this.id, this.onChanged, {super.key});

  @override
  Widget build(BuildContext context) {
    final r = g.book.of(id);
    // 会った記録がまだ無い鳥には出さない(台帳に行が無いものを、あるように見せない)。
    if (r == null) return const SizedBox.shrink();
    final points = r.points;
    final tier = r.tier;
    final name = r.name;
    const sub = TextStyle(fontSize: 12, height: 1.5, color: kSub);
    // 「1年」は、はじめて会った日から数えた365日(下のカード)を正とする。既存 year1 の保存値は消さず、表示だけ畳む(#120)。
    final hideYear1 = year1ShownByElapsed(r.firstDay, DateTime.now());
    final marks = <MapEntry<String, String>>[
      for (final e in r.marks.entries)
        if (!(hideYear1 && e.key == 'year1')) e
    ]..sort((a, b) => a.key.compareTo(b.key));
    return Container(
      key: ValueKey('regular_card_$id'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
          color: const Color(0xFFF1F4E8),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE1E6D4))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            name == null
                ? (L10n.lang.value == Lang.ja ? '🪶 庭の常連さん' : '🪶 Garden regular')
                : '🪶 ${individualLabel(nameOf(g.data.birds[id], id), name)}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 4),
        // 初めて会った日・会った日数は、すぐ上の来客簿に出ている(重ねない)。
        Text(regularPointsLine(points, tier), key: ValueKey('regular_points_$id'), style: sub),
        if (r.feathers.isNotEmpty) Text(regularFeathersLine(r.feathers.length), style: sub),
        // 名前を付けた日(実際に付けた日だけ。以前からの名前・未命名では何も出さない。#134)。
        if (namedDayShown(r)) Text(namedDayLine(r.namedDay!), key: ValueKey('regular_named_$id'), style: sub),
        for (final m in marks) Text(markLine(m.key, m.value), style: sub),
        // 旧い「名前3つ」から移した名前。記録として残す(件数・達成率にしない。issue #110)。
        if (r.formerNames.isNotEmpty)
          Text(formerNamesLine(r.formerNames), key: ValueKey('regular_former_$id'), style: sub),
        // 過去の羽根からも、いつでもカードにできる(任意。しなくても何も失わない)。
        if (r.feathers.isNotEmpty)
          TextButton(
            key: ValueKey('milestone_card_$id'),
            style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: kInk, alignment: Alignment.centerLeft),
            onPressed: () => showMilestoneCardSheet(context, g, id),
            child: Text(milestoneCardEntryLabel()),
          ),
        // はじめて会ってから10/50/100/365日。**過ぎた節目があるときだけ**入口が出る(日付なし・未到達は何も出さない。#118)。
        if (elapsedMarksOf(r.firstDay, DateTime.now()).isNotEmpty)
          TextButton(
            key: ValueKey('elapsed_card_$id'),
            style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: kInk, alignment: Alignment.centerLeft),
            onPressed: () => showElapsedCardSheet(context, g, id),
            child: Text(elapsedCardEntryLabel()),
          ),
        TextButton.icon(
          key: ValueKey('regular_rename_$id'),
          style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: kInk),
          icon: const Icon(Icons.edit_rounded, size: 16),
          label: Text(name == null ? nameGiveLabel() : nameChangeLabel()),
          onPressed: () async {
            if (await showRegularNameDialog(context, g, id)) await onChanged();
          },
        ),
        const SizedBox(height: 2),
        Text(regularHonestyText(), key: ValueKey('regular_honesty_$id'), style: sub),
      ]),
    );
  }
}

/// 図鑑の上の「庭守り」の一行。ポイントが0なら出さない。**次の称号までの残りは言わない**。
class KeeperLine extends StatelessWidget {
  final Garden g;
  const KeeperLine(this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final pts = g.book.keeperPoints(g.openDays);
    if (pts <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: InkWell(
          onTap: () => showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(keeperLine(pts, keeperTierOf(pts))),
              content: Text(keeperNoteLine(), style: const TextStyle(fontSize: 13, height: 1.5, color: kSub)),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('Close')))],
            ),
          ),
          child: Text('🪧 ${keeperLine(pts, keeperTierOf(pts))}',
              key: const ValueKey('keeper_line'),
              style: const TextStyle(fontSize: 12, color: kSub)),
        ),
      ),
    );
  }
}
