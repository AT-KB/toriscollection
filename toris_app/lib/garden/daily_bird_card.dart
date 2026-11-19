/// きょうの一羽(戦略 統合版 P1、CEO 2026-11-19「今日の1羽はOK」)。
///
/// 庭の画面の小さなカードと、当てっこの画面。1日1問・30秒。
/// 選び方は `toris_core/lib/src/daily_bird.dart`(Python と同じ)。毎朝の投稿動画と同じ鳥。
///
/// 守ること:
///  - 鳴らすのは**答えの鳥の本物の録音**(試聴。ラジオでも儀式でもない)。
///  - 答えても、来やすさ・会った回数・図鑑は変えない。連続正解は数えない。
///  - 外れても何も減らない。通知もしない。開いたときにあるだけ。
library;

import 'package:flutter/material.dart';
import 'package:toris_core/toris_core.dart' as core;

import '../credits.dart';
import '../i18n.dart';
import '../radio/radio_engine.dart' show radioIsPlaying;
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import 'garden_state.dart';

class DailyBirdCard extends StatelessWidget {
  final Garden g;
  final Future<void> Function() onChanged;
  const DailyBirdCard(this.g, {super.key, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final q = g.dailyQuiz();
    if (q == null) return const SizedBox.shrink();
    final done = g.answeredToday(q);
    final name = nameOf(g.data.birds[q.answer], q.answer);
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        title: Text(t("🎧 Today's bird"),
            style: const TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: Text(
          done
              ? dailyDoneLine(name, g.quizPick == q.answer)
              : t('Listen, and guess which bird it is.'),
          style: const TextStyle(fontSize: 13, color: kSub),
        ),
        trailing: Icon(done ? Icons.check_circle_rounded : Icons.chevron_right,
            color: done ? kGreen : kSub),
        onTap: () async {
          await showDailyBirdDialog(context, g, q);
          await onChanged();
        },
      ),
    );
  }
}

Future<void> _play(BuildContext context, String birdId) async {
  if (radioIsPlaying.value) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t('Stop the radio to listen.'))));
    return;
  }
  await playPreview(birdId, seconds: 6);
}

Widget _plate(Garden g, String id, double size) {
  final path = g.detailSpriteFor(id) ?? g.spriteFor(id);
  if (path == null) {
    return BirdMark.forBird((g.data.birds[id] as Map?)?.cast<String, dynamic>(),
        size: size);
  }
  return ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: Image.asset(path,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none),
  );
}

/// 当てっこの画面。答えたあとは、答え合わせだけを見せる。
Future<void> showDailyBirdDialog(
    BuildContext context, Garden g, core.DailyBirdQuiz q) {
  // 開いたらすぐ鳴らす(問いは音から始まる)。答えたあとも、もう一度聴ける。
  _play(context, q.answer);
  return showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      final done = g.answeredToday(q);
      final name = nameOf(g.data.birds[q.answer], q.answer);
      final ok = g.quizPick == q.answer;
      final hint = g.discovered.contains(q.answer) ? null : g.plantHintFor(q.answer);
      return AlertDialog(
        title: Text(t("🎧 Today's bird"), textAlign: TextAlign.center),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: () => _play(ctx, q.answer),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(t('Play the call')),
              ),
              const SizedBox(height: 12),
              if (!done)
                for (final c in q.choices)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonal(
                        onPressed: () {
                          g.answerDaily(q, c);
                          setState(() {});
                        },
                        child: Text(nameOf(g.data.birds[c], c)),
                      ),
                    ),
                  )
              else ...[
                Text(ok ? t('✨ Correct!') : dailyWrongLine(name),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700, color: kInk)),
                const SizedBox(height: 12),
                _plate(g, q.answer, 160),
                const SizedBox(height: 8),
                Text(name,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700, color: kInk)),
                if (creditLine(q.answer) case final line?)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(line,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: kSub)),
                  ),
                if (!g.discovered.contains(q.answer)) ...[
                  const SizedBox(height: 10),
                  Text(t('This bird has not visited your garden yet.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: kSub)),
                  if (hint != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(hint.line,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 13, color: kInk)),
                    ),
                ],
                const SizedBox(height: 10),
                Text(dailyTotalLine(g.quizCorrect),
                    style: const TextStyle(fontSize: 12, color: kSub)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () {
                stopPreview();
                Navigator.pop(ctx);
              },
              child: Text(t('Close'))),
        ],
      );
    }),
  );
}
