/// 記録の入口の表示条件(#126)。庭のこよみ(long_record_page)と庭画面が**同じ関数**を見る。
/// 条件を複製しない。ここを直せば両方が揃う。
library;

import 'package:flutter/material.dart';

import '../ui/theme.dart';
import 'connection_garden.dart' show connectionGarden, connEntryTitle;
import 'connection_garden_page.dart';
import '../i18n.dart' show letterShelfEntryTitle;
import 'garden_state.dart';
import 'garden_walk.dart' show gardenWalk, walkEntryTitle;
import 'garden_walk_page.dart';
import 'letter_shelf.dart';
import 'letter_shelf_page.dart';

/// 庭の歩み: 並べる行があるときだけ。
bool hasWalkRecord(Garden g) => gardenWalk(g).entries.isNotEmpty;

/// つながりの庭: 線があるときだけ。
bool hasConnectionRecord(Garden g) => !connectionGarden(g).isEmpty;

/// 庭画面の静かな文字の入口。どちらも無ければ何も出さない。
/// 件数・達成率・赤い印・未読・通知は付けない。
class GardenRecordLinks extends StatelessWidget {
  final Garden g;

  /// 試験で「今日」を差し替えるための窓。
  final DateTime? now;
  const GardenRecordLinks({super.key, required this.g, this.now});

  @override
  Widget build(BuildContext context) {
    final walk = hasWalkRecord(g);
    final conn = hasConnectionRecord(g);
    final letters = hasPastLetters(g, now);
    if (!walk && !conn && !letters) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        children: [
          if (letters)
            TextButton(
              key: const ValueKey('past_letters_link'),
              style: TextButton.styleFrom(foregroundColor: kSub),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                    builder: (_) => LetterShelfPage(g: g, now: now)),
              ),
              child: Text(letterShelfEntryTitle()),
            ),
          if (walk)
            TextButton(
              key: const ValueKey('garden_walk_link'),
              style: TextButton.styleFrom(foregroundColor: kSub),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => GardenWalkPage(g: g)),
              ),
              child: Text(walkEntryTitle()),
            ),
          if (conn)
            TextButton(
              key: const ValueKey('connection_garden_link'),
              style: TextButton.styleFrom(foregroundColor: kSub),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ConnectionGardenPage(g: g),
                ),
              ),
              child: Text(connEntryTitle()),
            ),
        ],
      ),
    );
  }
}
