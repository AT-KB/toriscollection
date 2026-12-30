/// 庭の歩み(issue #93)。庭のこよみから入る**見たい人だけの**ページ。読むだけ。
///
/// 庭の画面には出さない・通知しない・赤い印を付けない。連続日数も空白の強調も「あと○件」も無い。
library;

import 'package:flutter/material.dart';

import '../alarm/alarm.dart';
import '../i18n.dart';
import '../ui/theme.dart';
import 'garden_state.dart';
import 'garden_walk.dart';
import 'walk_card.dart';

/// 庭のこよみの先頭に置く入口(1行)。
class GardenWalkDoor extends StatelessWidget {
  final Garden g;
  final StoppedDaysLoader? loadStoppedDays;
  const GardenWalkDoor({super.key, required this.g, this.loadStoppedDays});

  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    color: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    child: ListTile(
      key: const ValueKey('walk_door'),
      dense: true,
      title: Text(
        walkEntryTitle(),
        style: const TextStyle(fontWeight: FontWeight.w700, color: kInk),
      ),
      subtitle: Text(
        walkEntrySub(),
        style: const TextStyle(color: kSub, fontSize: 12, height: 1.4),
      ),
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => GardenWalkPage(g: g))),
    ),
  );
}

/// 止めた朝の日付一覧を読む窓(試験で差し替える)。読み取り失敗・旧ネイティブは空。
typedef StoppedDaysLoader = Future<List<String>> Function();
Future<List<String>> loadStoppedDaysDefault() async => (await Alarm.stoppedMornings()).days;

class GardenWalkPage extends StatefulWidget {
  final Garden g;
  final StoppedDaysLoader? loadStoppedDays;
  const GardenWalkPage({super.key, required this.g, this.loadStoppedDays});

  @override
  State<GardenWalkPage> createState() => _GardenWalkPageState();
}

class _GardenWalkPageState extends State<GardenWalkPage> {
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
      // 読めなくても節目の行が出ないだけ。画面は壊さない。
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final w = gardenWalk(g, stoppedDays: _stopped);
    final kids = <Widget>[
      _note(walkNote()),
      if (w.entries.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            walkEmpty(),
            key: const ValueKey('walk_empty'),
            style: const TextStyle(fontSize: 13, height: 1.5, color: kSub),
          ),
        ),
    ];
    if (w.entries.isNotEmpty) {
      // 入口は静かに1か所だけ。記録が無いときは出さない(無理にカードを作らない)。
      kids.add(Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: const ValueKey('walk_card_door'),
          onPressed: () => showWalkCardSheet(context, g, stoppedDays: _stopped),
          child: Text(walkCardEntryLabel()),
        ),
      ));
    }
    String? year;
    for (var i = 0; i < w.entries.length; i++) {
      final e = w.entries[i];
      final y = e.day.substring(0, 4);
      if (y != year) {
        year = y;
        kids.add(
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 2),
            child: Text(
              calYear(int.parse(y)),
              key: ValueKey('walk_year_$y'),
              style: const TextStyle(fontWeight: FontWeight.w800, color: kInk),
            ),
          ),
        );
      }
      kids.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(
            '${calDay(e.day)}  ${walkLine(e, g)}',
            key: ValueKey('walk_${i}_${e.kind.name}'),
            style: const TextStyle(fontSize: 13.5, height: 1.45, color: kInk),
          ),
        ),
      );
    }
    if (w.hasUndated) {
      kids.add(
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Text(
            walkUndatedNote(),
            key: const ValueKey('walk_undated'),
            style: const TextStyle(fontSize: 12, height: 1.5, color: kSub),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(walkTitle())),
      body: ListView(
        key: const ValueKey('walk_list'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: kids,
      ),
    );
  }

  Widget _note(String s) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      s,
      style: const TextStyle(fontSize: 12, height: 1.5, color: kSub),
    ),
  );
}
