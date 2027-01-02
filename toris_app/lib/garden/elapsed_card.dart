/// 「はじめて会ってから◯日」のカード(issue #118)。#85 の節目カード(`milestone_card.dart`)の作法を使う。
///
/// 完全に任意。共有しなくても何も失わない。報酬・たね・期限・取り逃し表示は無い。
/// 中身は実際にあることだけ: ちびドット・現在の名前(無ければ種名)・種名・「はじめて会ってから◯日」・節目の日。
/// 来訪・関係・感情は書かない。「同じ個体」とも言わない。カードは保存せず、その場で描く。
library;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import 'elapsed_marks.dart';
import 'garden_state.dart';
import 'postcard.dart';
import 'postcard_frame.dart';
import 'seeds.dart' show kFrameCost;

bool get _ja => L10n.lang.value == Lang.ja;

/// カード1枚(4:5)。
class ElapsedCard extends StatelessWidget {
  final Garden g;
  final String birdId;
  final ElapsedMark mark;
  final double width;
  final String? frame;
  const ElapsedCard({super.key, required this.g, required this.birdId, required this.mark, this.frame, this.width = 280});

  @override
  Widget build(BuildContext context) {
    final b = (g.data.birds[birdId] as Map?) ?? const {};
    final sci = '${b['scientific'] ?? ''}'.trim();
    final species = nameOf(g.data.birds[birdId], birdId);
    final named = g.book.nameOf(birdId) != null;
    final label = named ? g.book.nameOf(birdId)! : species;
    final dt = DateTime.tryParse(mark.day);
    final sprite = g.detailSpriteFor(birdId) ?? g.spriteFor(birdId);
    final w = width;
    TextStyle s(double k, Color c, {FontWeight? fw, FontStyle? fs}) =>
        TextStyle(fontSize: w * k, color: c, fontWeight: fw, fontStyle: fs, height: 1.4);
    return SizedBox(
      width: w,
      height: w * 5 / 4,
      child: Stack(children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFBF6E4), Color(0xFFE9EDCB)],
              ),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(w * .07, w * .07, w * .07, w * .05),
              child: Column(children: [
                Expanded(
                  child: Center(
                    child: ClipRRect(
                      key: const ValueKey('elapsed_bird'),
                      borderRadius: BorderRadius.circular(w * .05),
                      child: sprite != null
                          ? Image.asset(sprite,
                              width: w * .6, height: w * .6, fit: BoxFit.contain, filterQuality: FilterQuality.none)
                          : BirdMark.forBird(b.cast<String, dynamic>(), size: w * .42),
                    ),
                  ),
                ),
                Text(elapsedMarkText(mark.days),
                    key: const ValueKey('elapsed_days'), textAlign: TextAlign.center, style: s(.05, kSub)),
                Text(label,
                    key: const ValueKey('elapsed_name'),
                    textAlign: TextAlign.center,
                    style: s(.075, kInk, fw: FontWeight.w700)),
                if (named) Text(species, textAlign: TextAlign.center, style: s(.042, kSub)),
                if (sci.isNotEmpty) Text(sci, textAlign: TextAlign.center, style: s(.036, kSub, fs: FontStyle.italic)),
                SizedBox(height: w * .03),
                Text(elapsedCardLine(label, mark.days),
                    key: const ValueKey('elapsed_line'), textAlign: TextAlign.center, style: s(.042, kInk)),
                SizedBox(height: w * .02),
                Text(elapsedCardHonesty(),
                    key: const ValueKey('elapsed_honesty'), textAlign: TextAlign.center, style: s(.032, kSub)),
                SizedBox(height: w * .03),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Flexible(
                    child: Text(elapsedCardDateLine(dt != null ? postcardDate(dt) : mark.day),
                        key: const ValueKey('elapsed_date'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: s(.034, kSub)),
                  ),
                  Flexible(
                    child: Text('Toris Collection',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: s(.032, kSub.withValues(alpha: .8))),
                  ),
                ]),
              ]),
            ),
          ),
        ),
        if (frame != null && kFrameCost.containsKey(frame))
          Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: PostcardFramePainter(frame!)))),
      ]),
    );
  }
}

/// 到達済みの節目がなければ何も出さない(空の板も、未到達の一覧も作らない)。
/// [today] は試験で固定するための差し込み口。
Future<void> showElapsedCardSheet(
  BuildContext context,
  Garden g,
  String birdId, {
  DateTime? today,
  int? days,
  PostcardSharer? sharer,
}) {
  final marks = elapsedMarksOf(g.book.of(birdId)?.firstDay, today ?? DateTime.now());
  if (marks.isEmpty) return Future.value();
  final first = marks.firstWhere((m) => m.days == days, orElse: () => marks.last).days;
  return showDialog<void>(
    context: context,
    builder: (_) => _ElapsedDialog(g: g, birdId: birdId, marks: marks, first: first, sharer: sharer ?? sharePostcardPng),
  );
}

class _ElapsedDialog extends StatefulWidget {
  final Garden g;
  final String birdId;
  final List<ElapsedMark> marks;
  final int first;
  final PostcardSharer sharer;
  const _ElapsedDialog(
      {required this.g, required this.birdId, required this.marks, required this.first, required this.sharer});

  @override
  State<_ElapsedDialog> createState() => _ElapsedDialogState();
}

class _ElapsedDialogState extends State<_ElapsedDialog> {
  final GlobalKey _boundary = GlobalKey();
  late int _days = widget.first;
  bool _busy = false;

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await capturePostcard(_boundary);
      await widget.sharer(png, postcardShareText(widget.g, widget.birdId));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(_ja ? '共有できませんでした。あとでまた試せます。' : 'Could not share. You can try again later.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final m = widget.marks.firstWhere((x) => x.days == _days, orElse: () => widget.marks.last);
    final fr = g.pocket.frames.contains(g.pocket.frame) ? g.pocket.frame : null;
    return AlertDialog(
      key: const ValueKey('elapsed_dialog'),
      title: Text(elapsedCardTitle()),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 280,
            child: RepaintBoundary(
              key: _boundary,
              child: ElapsedCard(g: g, birdId: widget.birdId, mark: m, frame: fr),
            ),
          ),
          // 到達済みの節目だけ。未到達は並べない。
          if (widget.marks.length > 1) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final x in widget.marks)
                ChoiceChip(
                  key: ValueKey('elapsed_pick_${x.days}'),
                  label: Text('${x.days}'),
                  selected: x.days == m.days,
                  onSelected: (_) => setState(() => _days = x.days),
                ),
            ]),
          ],
          const SizedBox(height: 10),
          Text(elapsedCardNote(),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, height: 1.4, color: kSub)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(_ja ? 'とじる' : 'Close')),
        FilledButton.icon(
          key: const ValueKey('elapsed_share'),
          onPressed: _busy ? null : _share,
          icon: const Icon(Icons.image_outlined, size: 18),
          label: Text(_ja ? '画像を共有' : 'Share image'),
        ),
      ],
    );
  }
}
