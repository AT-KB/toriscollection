/// しまってある週の手紙の読み返し(#128)。**届いたときの文面のまま**。
/// 一覧は各手紙の対象週の日付だけ(件数・達成率・未読・赤い印は無い)。読み返してもたねは出ない。
library;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../ui/theme.dart';
import 'garden_state.dart';
import 'letter_shelf.dart';

class LetterShelfDoor extends StatelessWidget {
  final Garden g;
  final DateTime? now;
  const LetterShelfDoor({super.key, required this.g, this.now});

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ListTile(
          key: const ValueKey('letter_shelf_door'),
          dense: true,
          title: Text(letterShelfEntryTitle(),
              style: const TextStyle(fontWeight: FontWeight.w700, color: kInk)),
          subtitle: Text(letterShelfEntrySub(),
              style: const TextStyle(color: kSub, fontSize: 12, height: 1.4)),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => LetterShelfPage(g: g, now: now)),
          ),
        ),
      );
}

class LetterShelfPage extends StatelessWidget {
  final Garden g;
  final DateTime? now;
  const LetterShelfPage({super.key, required this.g, this.now});

  @override
  Widget build(BuildContext context) {
    final letters = g.letters.past(now ?? DateTime.now());
    return Scaffold(
      appBar: AppBar(title: Text(letterShelfTitle())),
      body: ListView(
        key: const ValueKey('letter_shelf_list'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(letterShelfNote(),
                style: const TextStyle(color: kSub, fontSize: 12, height: 1.5)),
          ),
          for (final l in letters)
            ListTile(
              key: ValueKey('saved_letter_${l.week}'),
              title: Text(letterShelfWeek(l.start, l.end),
                  style: const TextStyle(color: kInk)),
              onTap: () => showSavedLetter(context, l),
            ),
        ],
      ),
    );
  }
}

Future<void> showSavedLetter(BuildContext context, SavedLetter l) =>
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('saved_letter'),
        title: Text(letterShelfWeek(l.start, l.end)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < l.lines.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(l.lines[i],
                      style: TextStyle(
                          fontSize: i == l.lines.length - 1 ? 12 : 14,
                          height: 1.5,
                          color: i == l.lines.length - 1 ? kSub : kInk)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('Close'))),
        ],
      ),
    );
