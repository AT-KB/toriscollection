/// きょうの一羽(戦略 統合版 P1、CEO 2026-11-19「今日の1羽はOK」)。
///
/// 庭の画面の小さなカードと、当てっこの画面。1日1問・30秒。
/// 選び方は `toris_core/lib/src/daily_bird.dart`(Python と同じ)。毎朝の投稿動画と同じ鳥。
///
/// 守ること:
///  - 鳴らすのは**答えの鳥の本物の録音**(試聴。ラジオでも儀式でもない)。
///  - 答えても、来やすさ・会った回数・図鑑は変えない。連続正解は数えない。
///  - 外れても何も減らない。通知もしない。開いたときにあるだけ。
///  - 答え合わせは**ちびドット(大きく、整数倍)+本物の写真**(2026-11-29「庭の見た目」§9)。
///    図鑑の会った鳥の詳細は今までどおり大きい絵+写真。
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:toris_core/toris_core.dart' as core;

import '../credits.dart';
import '../i18n.dart';
import '../radio/radio_engine.dart' show radioIsPlaying;
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import 'chibi.dart';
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

/// 答え合わせのちびドットは、庭の1ドットの何倍で描くか(仕様 §9-2「庭の4倍」。
/// Pixel 6a で1ドット20物理px、18ドットの鳥で約137論理px)。
const int kRevealDotMultiplier = 4;

/// 写真の幅(論理px)。ドット絵が主役なので小さく。大きい鳥のときは横に詰める。
const double kRevealPhotoMax = 112;
const double kRevealPhotoMin = 80;
const double kRevealGap = 10;

/// 答え合わせの倍率(庭の1ドットの何倍か)。**整数のまま**。
///
/// 庭の4倍を基本にし、いちばん幅の広い鳥([widestDots])と写真(最小
/// [kRevealPhotoMin])が横に並ばないほど狭い画面のときだけ下げる。倍率は鳥ごとに
/// 変えない(変えると、大きい鳥が小さい鳥より小さく見えて、大きさの順番が崩れる)。
int revealMultiplier({
  required double contentWidth,
  required double gardenDot,
  required int widestDots,
}) {
  for (var m = kRevealDotMultiplier; m > 1; m--) {
    if (widestDots * m * gardenDot + kRevealGap + kRevealPhotoMin <= contentWidth) {
      return m;
    }
  }
  return 1;
}

/// 答え合わせの絵。**ちびドットと本物の写真を並べる**(「この子は、本物はこう」)。
/// ちびドットが主役なので大きく(庭のドットの整数倍)、写真は横に小さく。
/// 候補は写真がある鳥だけ(§9 Q4)だが、写真が無ければちびドットだけを出す。
Widget _answerArt(BuildContext context, Garden g, String id) {
  final chibi = g.chibiFor(id);
  final size = g.chibiSizeOf(id);
  if (chibi == null || size == null) {
    // ちびドットが無い鳥は候補に入らない。念のための代役(今までの絵)。
    if (photoPathFor(id) == null) return _plate(g, id, 160);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _plate(g, id, 128),
        const SizedBox(width: kRevealGap),
        Flexible(child: BirdPhoto(id, width: kRevealPhotoMax, maxHeight: 112)),
      ],
    );
  }
  final dpr = MediaQuery.devicePixelRatioOf(context);
  final gardenDot = gardenDotPhysical(dpr) / dpr;
  // 答え合わせは AlertDialog の中。中身の幅 = 画面 − 外の余白40×2 − 内の余白24×2。
  final content = MediaQuery.sizeOf(context).width - 128;
  final widest = Garden.chibiDots.values.fold(size.w, (a, s) => max(a, s.w));
  final dot = gardenDot *
      revealMultiplier(
          contentWidth: content, gardenDot: gardenDot, widestDots: widest);
  final art = PixelSnap(
    child: ChibiImage(chibi,
        key: ValueKey('daily_chibi_$id'), size: size, dot: dot),
  );
  if (photoPathFor(id) == null) return art;
  final photoW = (content - size.w * dot - kRevealGap)
      .clamp(kRevealPhotoMin, kRevealPhotoMax)
      .toDouble();
  return Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      art,
      const SizedBox(width: kRevealGap),
      Flexible(child: BirdPhoto(id, width: photoW, maxHeight: 112)),
    ],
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
                _answerArt(ctx, g, q.answer),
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
                // 写真の撮影者・ライセンス・出典(写真がある鳥だけ)。
                if (photoPathFor(q.answer) != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: PhotoCreditLine(q.answer,
                        align: TextAlign.center, size: 11),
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
