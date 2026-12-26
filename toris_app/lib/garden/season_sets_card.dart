/// 図鑑の「季節のセット」(issue #73)。空欄(影)と開始済み(カラー)が一目で見える。
/// 数え方・文言・守ること → `season_sets.dart`。取り逃し罰なし・期限なし・赤い印なし。
library;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../ui/theme.dart';
import 'garden_state.dart';
import 'season_sets.dart';
import 'silhouette.dart';

class SeasonSetsCard extends StatelessWidget {
  final Garden g;

  /// 試験で「今日」を差し替えるための窓。
  final DateTime? now;
  const SeasonSetsCard({super.key, required this.g, this.now});

  @override
  Widget build(BuildContext context) {
    final sets = seasonSets(g);
    if (sets.isEmpty) return const SizedBox.shrink();
    final today = now ?? DateTime.now();
    // いまの季節の組を先に。ほかは季節の順のまま。
    final ordered = [
      ...sets.where((s) => inSeason(g, s, today)),
      ...sets.where((s) => !inSeason(g, s, today)),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Card(
        key: const ValueKey('season_sets'),
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 14),
            title: Text(L10n.lang.value == Lang.ja ? '🍂 季節のセット' : '🍂 Season sets',
                style: const TextStyle(fontWeight: FontWeight.w700, color: kInk)),
            subtitle: Text(
                L10n.lang.value == Lang.ja
                    ? '季節ごとの小さな組。集め切らなくても、会った記録は消えません。'
                    : 'Small sets by season. Nothing you met is ever lost.',
                style: const TextStyle(fontSize: 12, color: kSub, height: 1.4)),
            children: [
              for (final s in ordered) _SetRow(g, s, today),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}

class _SetRow extends StatelessWidget {
  final Garden g;
  final SeasonSet set;
  final DateTime now;
  const _SetRow(this.g, this.set, this.now);

  @override
  Widget build(BuildContext context) {
    final met = metCount(g, set);
    final here = inSeason(g, set, now);
    return Padding(
      key: ValueKey('season_set_${set.season.name}'),
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      child: Opacity(
        opacity: here || met > 0 ? 1 : 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(setTitle(set),
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600, color: kInk)),
              ),
              Text(setCount(met, set.birds.length),
                  key: ValueKey('season_count_${set.season.name}'),
                  style: const TextStyle(fontSize: 13, color: kInk)),
            ]),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final b in set.birds) BirdChip(g, b, seen: metBird(g, b), size: 34),
            ]),
            const SizedBox(height: 4),
            Text(setNote(g, set, now),
                key: ValueKey('season_note_${set.season.name}'),
                style: const TextStyle(fontSize: 12, height: 1.4, color: kSub)),
          ],
        ),
      ),
    );
  }
}
