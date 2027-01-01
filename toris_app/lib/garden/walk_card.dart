/// 庭の歩みのポストカード(issue #97)。庭の歩み(#93)の直近の出来事を、共有できる1枚の絵にする。
///
/// **完全に任意**。共有しなくても何も失わない(報酬・期限・取り逃し表示・「あと○件」は無い)。
/// 画像は端末の中だけで作る(`capturePostcard`)。外へ出るのは共有先を選んだときだけ。
/// 生成・共有は節目カード/今日の庭と同じ仕組みを再利用する(新しい送信・計測・画像素材は足さない)。
///
/// 中身は `gardenWalk` の**日付のある記録だけ**。日付は作らない・因果は言わない。
/// 記録が1件も無いときは入口自体を出さない(無理にカードを作らない。判断理由は設計文書)。
/// 件数・連続日数は載せない。ちびドットは出来事に出てくる鳥(最大3羽・重複なし)を大きく。
/// 絵の無い種は `BirdMark` の代役表示(新規ちびドットは作らない)。
library;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import 'garden_state.dart';
import 'garden_walk.dart';
import 'postcard.dart';
import 'postcard_frame.dart';
import 'seeds.dart' show kFrameCost;

bool get _ja => L10n.lang.value == Lang.ja;

/// カードに載せる行の最大数(多いほど競う見せ方にならないよう、少なめに固定)。
const int kWalkCardLines = 5;

/// カードに写すちびドットの最大数。
const int kWalkCardBirds = 3;

/// カードにする記録。新しい日が先で、[offset] 件目から [kWalkCardLines] 件。
/// 既定(offset 0)は今まで通り最新の先頭 [kWalkCardLines] 件。[offset] を進めると古い行を選べる
/// (issue #160。1枚に載る行数は変えない=絵の割り付けはそのまま)。範囲外は丸めず空にする。
/// 空なら入口を出さない。
List<WalkEntry> walkCardEntries(Garden g, {List<String> stoppedDays = const [], int offset = 0}) {
  final all = gardenWalk(g, stoppedDays: stoppedDays).entries;
  final o = offset < 0 ? 0 : offset;
  return all.skip(o).take(kWalkCardLines).toList();
}

/// [offset] より古い行がまだあるか(件数は言わない)。
bool walkCardHasOlder(Garden g, {List<String> stoppedDays = const [], int offset = 0}) =>
    gardenWalk(g, stoppedDays: stoppedDays).entries.length > (offset < 0 ? 0 : offset) + kWalkCardLines;

/// 絵に写す鳥(載せる行に出てくる鳥。重複なし・最大 [kWalkCardBirds])。
List<String> walkCardBirds(Garden g, List<WalkEntry> es) {
  final out = <String>[];
  for (final e in es) {
    if (e.kind == WalkKind.firstMet || e.kind == WalkKind.bond || e.kind == WalkKind.mark) {
      if (!out.contains(e.id) && g.data.birds[e.id] != null) out.add(e.id);
    }
    if (out.length >= kWalkCardBirds) break;
  }
  return out;
}

String walkCardEntryLabel() => _ja ? '📮 この歩みを1枚にする' : '📮 Make a card from this walk';
String walkCardTitle() => _ja ? '📮 庭の歩みのカード' : '📮 Garden walk card';
String walkCardHeading() => _ja ? '庭の歩み' : 'Garden walk';
String walkCardOlderLabel() => _ja ? '⏪ もっと前の日へ' : '⏪ Earlier days';
String walkCardNewerLabel() => _ja ? '新しい日へ ⏩' : 'Later days ⏩';
String walkCardNote() => _ja
    ? '共有は、えらんだときだけ。しなくても、記録はなくなりません。'
    : 'Sharing is only if you choose. Your records stay either way.';

/// カード1枚(4:5)。
class WalkCard extends StatelessWidget {
  final Garden g;
  final double width;
  final String? frame;
  final List<String> stoppedDays;
  final int offset;
  const WalkCard(
      {super.key, required this.g, this.frame, this.width = 280, this.stoppedDays = const [], this.offset = 0});

  @override
  Widget build(BuildContext context) {
    final es = walkCardEntries(g, stoppedDays: stoppedDays, offset: offset);
    final ids = walkCardBirds(g, es);
    final w = width;
    TextStyle s(double k, Color c, {FontWeight? fw}) =>
        TextStyle(fontSize: w * k, color: c, fontWeight: fw, height: 1.4);
    Widget bird(String id) {
      final b = (g.data.birds[id] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
      final sprite = g.detailSpriteFor(id) ?? g.spriteFor(id);
      final size = ids.length == 1 ? w * .46 : (ids.length == 2 ? w * .36 : w * .29);
      return sprite != null
          ? Image.asset(sprite,
              key: ValueKey('walkcard_bird_$id'),
              width: size,
              height: size,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none)
          : BirdMark.forBird(b, size: size * .8);
    }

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
                Text('🧭 ${walkCardHeading()}',
                    key: const ValueKey('walkcard_title'),
                    textAlign: TextAlign.center,
                    style: s(.06, kInk, fw: FontWeight.w700)),
                if (ids.isNotEmpty)
                  Expanded(
                    child: Row(
                      key: const ValueKey('walkcard_birds'),
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [for (final id in ids) bird(id)],
                    ),
                  )
                else
                  const Spacer(),
                for (var i = 0; i < es.length; i++)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: w * .008),
                    child: Text('${calDay(es[i].day)}  ${walkLine(es[i], g)}',
                        key: ValueKey('walkcard_line_$i'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: s(.036, kInk)),
                  ),
                SizedBox(height: w * .025),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text('Toris Collection', style: s(.032, kSub.withValues(alpha: .8))),
                ),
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

Future<void> showWalkCardSheet(BuildContext context, Garden g,
    {PostcardSharer? sharer, List<String> stoppedDays = const []}) {
  if (walkCardEntries(g, stoppedDays: stoppedDays).isEmpty) return Future.value();
  return showDialog<void>(
    context: context,
    builder: (_) => _WalkCardDialog(g: g, sharer: sharer ?? sharePostcardPng, stoppedDays: stoppedDays),
  );
}

class _WalkCardDialog extends StatefulWidget {
  final Garden g;
  final PostcardSharer sharer;
  final List<String> stoppedDays;
  const _WalkCardDialog({required this.g, required this.sharer, this.stoppedDays = const []});

  @override
  State<_WalkCardDialog> createState() => _WalkCardDialogState();
}

class _WalkCardDialogState extends State<_WalkCardDialog> {
  final GlobalKey _boundary = GlobalKey();
  bool _busy = false;
  int _offset = 0; // 0=最新(既定)。古い行を選ぶときだけ進む(#160)

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await capturePostcard(_boundary);
      await widget.sharer(png, walkCardShareText());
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
    final fr = g.pocket.frames.contains(g.pocket.frame) ? g.pocket.frame : null;
    return AlertDialog(
      key: const ValueKey('walkcard_dialog'),
      title: Text(walkCardTitle()),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 280,
            child: RepaintBoundary(key: _boundary, child: WalkCard(g: g, frame: fr, stoppedDays: widget.stoppedDays, offset: _offset)),
          ),
          // 任意の出口。件数・ページ数・進捗は出さない。
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            if (_offset > 0)
              TextButton(
                key: const ValueKey('walkcard_newer'),
                onPressed: () => setState(() => _offset = _offset >= kWalkCardLines ? _offset - kWalkCardLines : 0),
                child: Text(walkCardNewerLabel()),
              )
            else
              const SizedBox.shrink(),
            if (walkCardHasOlder(g, stoppedDays: widget.stoppedDays, offset: _offset))
              TextButton(
                key: const ValueKey('walkcard_older'),
                onPressed: () => setState(() => _offset += kWalkCardLines),
                child: Text(walkCardOlderLabel()),
              ),
          ]),
          const SizedBox(height: 6),
          Text(walkCardNote(),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, height: 1.4, color: kSub)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(_ja ? 'とじる' : 'Close')),
        FilledButton.icon(
          key: const ValueKey('walkcard_share'),
          onPressed: _busy ? null : _share,
          icon: const Icon(Icons.image_outlined, size: 18),
          label: Text(_ja ? '画像を共有' : 'Share image'),
        ),
      ],
    );
  }
}
