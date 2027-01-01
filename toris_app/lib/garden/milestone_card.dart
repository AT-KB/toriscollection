/// 節目ポストカード(issue #85)。なかよしの段が上がって羽根を置いていった場面を、共有できる1枚の絵にする。
///
/// **完全に任意**。共有しなくても何も失わない(報酬・期限・取り逃し表示は無い)。
/// 画像は端末の中だけで作る(`capturePostcard`)。外へ出るのは共有先を選んだときだけ。
///
/// 中身は台帳に**実際にあること**だけ: ちびドット・名前(無ければ種名)・種名・段・羽根・日付。
/// 来訪レシートの一文は、**いま起きた来訪**(live)で、その鳥がいまも庭にいて食物網でつながるときだけ。
/// 過去の羽根からつくるときは出さない(過去の来訪の理由は記録していないので、言わない)。
/// 日付が無い羽根(前の版の記録から移したもの)に日付は作らない。
/// 関係・つがい・感情は書かない。「同じ個体」とも言わない(1種1羽の常連さんに託した記録、という正直さの線を保つ)。
///
/// 名前: **カードをつくった(開いた)時点の現在の名前**に追随する。カード自体は保存しない(その場で描く)ので、
/// 名前を変えたあとに開き直せば新しい名前になる。共有済みの画像は端末の外にあるので変わらない。
library;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import 'garden_state.dart';
import 'postcard.dart';
import 'regulars.dart';
import 'seeds.dart' show kFrameCost;
import 'postcard_frame.dart';
import 'why_came.dart';

bool get _ja => L10n.lang.value == Lang.ja;

/// 羽根の1行(「なじみ」の羽根)。
String featherCardTier(int tier) => _ja ? '${bondTierName(tier)}の羽根' : '${bondTierName(tier)} feather';

/// 羽根を置いていった一文(起きたことだけ)。
String featherCardLine(String label, int tier) => _ja
    ? '$labelと「${bondTierName(tier)}」になり、羽根を1枚、置いていきました。'
    : 'You and $label became "${bondTierName(tier)}". It left a feather behind.';

/// 日付が無い羽根に添える一言(日付は作らない)。
String featherNoDateLine() => _ja ? '前の版の記録から移した羽根です。' : 'Carried over from an earlier version.';

String milestoneCardEntryLabel() => _ja ? '📮 羽根のカードをつくる' : '📮 Make a feather card';
String milestoneCardTitle() => _ja ? '📮 羽根のカード' : '📮 Feather card';
String milestoneCardNote() => _ja
    ? '共有は、えらんだときだけ。しなくても、羽根も記録もなくなりません。'
    : 'Sharing is only if you choose. Your feathers and records stay either way.';

/// 台帳の羽根(段の小さい順)。
List<Feather> feathersOf(Garden g, String birdId) {
  final f = [...?g.book.of(birdId)?.feathers]..sort((a, b) => a.tier.compareTo(b.tier));
  return f;
}

/// カード1枚(4:5)。見た目はここだけで決める。[live] = いま起きた段上がりから開いた。
class MilestoneCard extends StatelessWidget {
  final Garden g;
  final String birdId;
  final Feather feather;
  final bool live;
  final double width;
  final String? frame;
  const MilestoneCard({
    super.key,
    required this.g,
    required this.birdId,
    required this.feather,
    this.live = false,
    this.frame,
    this.width = 280,
  });

  @override
  Widget build(BuildContext context) {
    final b = (g.data.birds[birdId] as Map?) ?? const {};
    final sci = '${b['scientific'] ?? ''}'.trim();
    final species = nameOf(g.data.birds[birdId], birdId);
    final named = g.book.nameOf(birdId) != null;
    final receipt = (live && g.visiting.contains(birdId)) ? receiptSentence(g, birdId) : null;
    final dt = feather.day.isEmpty ? null : DateTime.tryParse(feather.day);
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
                      key: const ValueKey('milestone_bird'),
                      borderRadius: BorderRadius.circular(w * .05),
                      child: sprite != null
                          ? Image.asset(sprite,
                              width: w * .66,
                              height: w * .66,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.none)
                          : BirdMark.forBird(b.cast<String, dynamic>(), size: w * .45),
                    ),
                  ),
                ),
                Text('🪶 ${featherCardTier(feather.tier)}',
                    key: const ValueKey('milestone_tier'), textAlign: TextAlign.center, style: s(.045, kSub)),
                Text(named ? g.book.nameOf(birdId)! : species,
                    key: const ValueKey('milestone_name'),
                    textAlign: TextAlign.center,
                    style: s(.075, kInk, fw: FontWeight.w700)),
                if (named) Text(species, textAlign: TextAlign.center, style: s(.042, kSub)),
                if (sci.isNotEmpty)
                  Text(sci, textAlign: TextAlign.center, style: s(.036, kSub, fs: FontStyle.italic)),
                SizedBox(height: w * .03),
                Text(featherCardLine(named ? g.book.nameOf(birdId)! : species, feather.tier),
                    key: const ValueKey('milestone_line'),
                    textAlign: TextAlign.center,
                    style: s(.042, kInk)),
                if (receipt != null) ...[
                  SizedBox(height: w * .02),
                  Text(receipt,
                      key: const ValueKey('milestone_receipt'),
                      textAlign: TextAlign.center,
                      style: s(.04, kInk)),
                ],
                SizedBox(height: w * .035),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Flexible(
                    child: Text(
                        dt != null ? postcardDate(dt) : featherNoDateLine(),
                        key: const ValueKey('milestone_date'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: s(.034, kSub)),
                  ),
                  Flexible(
                    child: Text('Toris Collection',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: s(.032, kSub.withValues(alpha: .8))),
                  ),
                ]),
              ]),
            ),
          ),
        ),
        if (frame != null && kFrameCost.containsKey(frame))
          Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: PostcardFramePainter(frame!))),
          ),
      ]),
    );
  }
}

/// 節目カードの板。[tier] の羽根を先に出す(無ければ最新の羽根)。羽根が無ければ何も出さない。
Future<void> showMilestoneCardSheet(
  BuildContext context,
  Garden g,
  String birdId, {
  int? tier,
  bool live = false,
  PostcardSharer? sharer,
}) {
  final fs = feathersOf(g, birdId);
  if (fs.isEmpty) return Future.value();
  final first = fs.firstWhere((f) => f.tier == tier, orElse: () => fs.last).tier;
  return showDialog<void>(
    context: context,
    builder: (_) => _MilestoneDialog(g: g, birdId: birdId, first: first, live: live, sharer: sharer ?? sharePostcardPng),
  );
}

class _MilestoneDialog extends StatefulWidget {
  final Garden g;
  final String birdId;
  final int first;
  final bool live;
  final PostcardSharer sharer;
  const _MilestoneDialog(
      {required this.g, required this.birdId, required this.first, required this.live, required this.sharer});

  @override
  State<_MilestoneDialog> createState() => _MilestoneDialogState();
}

class _MilestoneDialogState extends State<_MilestoneDialog> {
  final GlobalKey _boundary = GlobalKey();
  late int _tier = widget.first;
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
    final fs = feathersOf(g, widget.birdId);
    final f = fs.firstWhere((x) => x.tier == _tier, orElse: () => fs.last);
    // 持っている枠だけ付ける(買わせない・試し見もしない)。
    final fr = g.pocket.frames.contains(g.pocket.frame) ? g.pocket.frame : null;
    return AlertDialog(
      key: const ValueKey('milestone_dialog'),
      title: Text(milestoneCardTitle()),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 280,
            child: RepaintBoundary(
              key: _boundary,
              child: MilestoneCard(
                  g: g, birdId: widget.birdId, feather: f, live: widget.live && f.tier == widget.first, frame: fr),
            ),
          ),
          if (fs.length > 1) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final x in fs)
                ChoiceChip(
                  key: ValueKey('milestone_pick_${x.tier}'),
                  label: Text(bondTierName(x.tier)),
                  selected: x.tier == f.tier,
                  onSelected: (_) => setState(() => _tier = x.tier),
                ),
            ]),
          ],
          const SizedBox(height: 10),
          Text(milestoneCardNote(),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, height: 1.4, color: kSub)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(_ja ? 'とじる' : 'Close')),
        FilledButton.icon(
          key: const ValueKey('milestone_share'),
          onPressed: _busy ? null : _share,
          icon: const Icon(Icons.image_outlined, size: 18),
          label: Text(_ja ? '画像を共有' : 'Share image'),
        ),
      ],
    );
  }
}
