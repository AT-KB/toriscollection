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

/// 庭の歩み: 並べる行があるときだけ(#156)。歩みの組み立て([gardenWalk])をそのまま見るので、
/// 行の種類が増えても入口と食い違わない。止めた朝の節目の行は [stoppedDays] があるときだけ数える
/// (読めない・旧ネイティブは空 = 節目の行も入口も出ない)。
bool hasWalkRecord(Garden g, {List<String> stoppedDays = const []}) =>
    gardenWalk(g, stoppedDays: stoppedDays).entries.isNotEmpty;

/// つながりの庭: 線があるときだけ。
bool hasConnectionRecord(Garden g) => !connectionGarden(g).isEmpty;

/// 庭画面の静かな文字の入口。どちらも無ければ何も出さない。
/// 件数・達成率・赤い印・未読・通知は付けない。
class GardenRecordLinks extends StatefulWidget {
  final Garden g;

  /// 試験で「今日」を差し替えるための窓。
  final DateTime? now;

  /// 止めた朝の日付を読む窓(試験で差し替える)。
  final StoppedDaysLoader? loadStoppedDays;
  const GardenRecordLinks(
      {super.key, required this.g, this.now, this.loadStoppedDays});

  @override
  State<GardenRecordLinks> createState() => _GardenRecordLinksState();
}

class _GardenRecordLinksState extends State<GardenRecordLinks> {
  List<String> _stopped = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await (widget.loadStoppedDays ?? loadStoppedDaysDefault)();
      if (mounted && d.isNotEmpty) setState(() => _stopped = d);
    } catch (_) {
      // 読めなければ節目の行も入口も出ないだけ。画面は壊さない。
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final now = widget.now;
    final walk = hasWalkRecord(g, stoppedDays: _stopped);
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
                MaterialPageRoute<void>(builder: (_) => GardenWalkPage(g: g, loadStoppedDays: widget.loadStoppedDays)),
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
