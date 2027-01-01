/// 今日の庭ポストカード(issue #53)。庭の今の様子を、共有できる1枚の絵にする。
///
/// **完全に任意**。共有しなくても何も失わない(報酬も、声や来訪の人質も無い)。
/// **画像は端末の中だけで作る**(`RepaintBoundary` の書き出し)。外へ出るのは、
/// 利用者が共有先を選んだときだけ(OS の共有シート。こちらから送信はしない)。
///
/// 1枚の中身: ちびドットの鳥(大きく)・名前(種名)・学名・「なぜ来たか」の一文
/// (食物網でつながるときだけ。無ければ行ごと出さない)・日付・小さくアプリ名。
/// 個人情報(名前・端末・位置)は入れない。
///
/// 既存の「共有」アイコン(右上、`Icons.ios_share_rounded`)は**引っ越しコード**なので、
/// こちらは別の絵(カメラ)・別の名前(「ポストカード」)・別の場所(庭の絵の下 + 出会えた板)にする。
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../i18n.dart';
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import 'garden_state.dart';
import 'postcard_frame.dart';
import 'seeds.dart' show kFrameCost, kFrameDots, kFrameLeaf, kFramePaper;
import 'why_came.dart';

/// ポストカードにできる鳥。**いま庭にいて、図鑑に載っている鳥**(会えた順に近くで会った鳥を先に)。
List<String> postcardBirds(Garden g) {
  final ids = [
    for (final b in g.visiting)
      if (g.discovered.contains(b) || (g.observed[b] ?? 0) > 0) b,
  ];
  ids.sort((a, b) {
    final oa = (g.observed[a] ?? 0) > 0 ? 0 : 1;
    final ob = (g.observed[b] ?? 0) > 0 ? 0 : 1;
    return oa != ob ? oa.compareTo(ob) : a.compareTo(b);
  });
  return ids;
}

/// 日付の書き方(日本語は「2026年12月25日」、英語は「Dec 25, 2026」)。
String postcardDate(DateTime d) {
  if (L10n.lang.value == Lang.ja) return '${d.year}年${d.month}月${d.day}日';
  const m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${m[d.month - 1]} ${d.day}, ${d.year}';
}

/// 共有の文に付けるハッシュタグ(1つだけ。日英共通。一般タグは付けない)。
const String kShareTag = '#TorisCollection';

/// OS の共有シートに画像と一緒に渡す、初期の文。共有先で利用者が直せる前提。
///
/// 実際に起きたことだけ(鳥が庭に来てくれた)。「今日」とは言わないので、過去の記録
/// からの共有でも偽りにならない。鳥の名前は**種名だけ**(個体につけた名前・利用者の
/// 名前・位置・端末は入れない)。現在の言語で出す。文が落ちる共有先でも画像だけで完結する。
String postcardShareText(Garden g, String birdId) {
  final name = nameOf(g.data.birds[birdId], birdId);
  return L10n.lang.value == Lang.ja
      ? '$nameが庭に来てくれました $kShareTag'
      : '$name visited my garden $kShareTag';
}

/// 庭の歩みカード(鳥が1羽に決まらない)の共有文。
String walkCardShareText() => L10n.lang.value == Lang.ja
    ? '庭に来てくれた鳥たちの記録 $kShareTag'
    : 'Birds that visited my garden $kShareTag';

/// 共有の中身(画像のバイト列を OS の共有シートへ渡す)。テストでは差し替える。
typedef PostcardSharer = Future<void> Function(Uint8List png, String text);

Future<void> sharePostcardPng(Uint8List png, String text) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [
        XFile.fromData(png, mimeType: 'image/png', name: 'toris_postcard.png'),
      ],
      fileNameOverrides: const ['toris_postcard.png'],
      // 初期文。共有先で利用者が編集・削除できる。空なら添えない。
      text: text.isEmpty ? null : text,
    ),
  );
}

/// ポストカード1枚(縦長 4:5)。見た目はここだけで決める(プレビューも書き出しも同じ物)。
class PostcardCard extends StatelessWidget {
  final Garden g;
  final String birdId;
  final DateTime date;

  /// カードの幅(論理px)。高さは 5/4 倍。文字・余白・絵はこの幅の割合で決める
  /// (プレビューと書き出しで同じ見た目)。
  final double width;

  /// 枠(`kFrameCost` の鍵)。null = 枠なし。見た目だけ。
  final String? frame;
  const PostcardCard({
    super.key,
    required this.g,
    required this.birdId,
    required this.date,
    this.frame,
    this.width = 280,
  });

  @override
  Widget build(BuildContext context) {
    final b = (g.data.birds[birdId] as Map?) ?? const {};
    final sci = '${b['scientific'] ?? ''}'.trim();
    final why = whySentence(g, birdId, here: g.visiting.contains(birdId));
    final sprite = g.detailSpriteFor(birdId) ?? g.spriteFor(birdId);
    final w = width;
    return SizedBox(
      width: w,
      height: w * 5 / 4,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFF1F7E6), Color(0xFFDCEBC8)],
                ),
              ),
              child: Builder(
                builder: (context) {
                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      w * .07,
                      w * .07,
                      w * .07,
                      w * .05,
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: Center(
                            child: ClipRRect(
                              key: const ValueKey('postcard_bird'),
                              borderRadius: BorderRadius.circular(w * .05),
                              child: sprite != null
                                  ? Image.asset(
                                      sprite,
                                      width: w * .72,
                                      height: w * .72,
                                      fit: BoxFit.contain,
                                      filterQuality: FilterQuality.none,
                                    )
                                  : BirdMark.forBird(
                                      b.cast<String, dynamic>(),
                                      size: w * .5,
                                    ),
                            ),
                          ),
                        ),
                        Text(
                          g.labelFor(birdId),
                          key: const ValueKey('postcard_name'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: w * .075,
                            fontWeight: FontWeight.w700,
                            color: kInk,
                          ),
                        ),
                        if (sci.isNotEmpty)
                          Text(
                            sci,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: w * .04,
                              fontStyle: FontStyle.italic,
                              color: kSub,
                            ),
                          ),
                        if (why != null) ...[
                          SizedBox(height: w * .035),
                          Text(
                            why,
                            key: const ValueKey('postcard_why'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: w * .045,
                              height: 1.45,
                              color: kInk,
                            ),
                          ),
                        ],
                        SizedBox(height: w * .04),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                postcardDate(date),
                                key: const ValueKey('postcard_date'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: w * .036,
                                  color: kSub,
                                ),
                              ),
                            ),
                            Flexible(
                              child: Text(
                                'Toris Collection',
                                key: const ValueKey('postcard_app'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: w * .032,
                                  color: kSub.withValues(alpha: .8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          if (frame != null && kFrameCost.containsKey(frame))
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  key: const ValueKey('postcard_frame'),
                  painter: PostcardFramePainter(frame!),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// カードを画像にする(端末の中だけ)。[pixelRatio] 3 で、幅 320dp なら 960px。
Future<Uint8List> capturePostcard(
  GlobalKey boundaryKey, {
  double pixelRatio = 3,
}) async {
  final boundary =
      boundaryKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// ポストカードの板。[birdId] を先頭に、いま庭にいる鳥をえらべる。
/// 共有ボタンを押すまで、何も外へは出ない。「とじる」で何も失わない。
Future<void> showPostcardSheet(
  BuildContext context,
  Garden g, {
  String? birdId,
  PostcardSharer? sharer,
  DateTime? now,
  Future<void> Function()? onChanged,
}) {
  final birds = postcardBirds(g);
  if (birdId != null && !birds.contains(birdId)) birds.insert(0, birdId);
  if (birds.isEmpty) return Future.value();
  final first = birdId ?? birds.first;
  return showDialog<void>(
    context: context,
    builder: (_) => _PostcardDialog(
      g: g,
      birds: birds,
      first: first,
      sharer: sharer ?? sharePostcardPng,
      onChanged: onChanged,
      date: now ?? DateTime.now(),
    ),
  );
}

class _PostcardDialog extends StatefulWidget {
  final Garden g;
  final List<String> birds;
  final String first;
  final PostcardSharer sharer;
  final DateTime date;
  final Future<void> Function()? onChanged;
  const _PostcardDialog({
    required this.g,
    required this.birds,
    required this.first,
    required this.sharer,
    required this.date,
    this.onChanged,
  });

  @override
  State<_PostcardDialog> createState() => _PostcardDialogState();
}

class _PostcardDialogState extends State<_PostcardDialog> {
  final GlobalKey _boundary = GlobalKey();
  late String _bird = widget.first;
  bool _busy = false;

  /// 見ている枠。持っている枠か、まだ迎えていない枠の**試し見**(買うまで共有には載せない)。
  late String? _frame = widget.g.pocket.frame;

  bool get _owned => _frame == null || widget.g.pocket.frames.contains(_frame);

  Future<void> _changed() async {
    final f = widget.onChanged;
    if (f != null) await f();
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ja = L10n.lang.value == Lang.ja;
    try {
      final png = await capturePostcard(_boundary);
      await widget.sharer(png, postcardShareText(widget.g, _bird));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ja
                  ? '共有できませんでした。あとでまた試せます。'
                  : 'Could not share. You can try again later.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _frameNames = {
    kFramePaper: 'Paper border',
    kFrameLeaf: 'Leaf border',
    kFrameDots: 'Dot border',
  };

  /// 枠えらび。持っている枠と「枠なし」はいつでも無料で付け替えられる。
  /// 持っていない枠は、押すと**試し見**(値段つき)。「迎える」を押すまでたねは減らない。
  Widget _frameChips() {
    final p = widget.g.pocket;
    final preview = _frame != null && !p.frames.contains(_frame);
    return Column(
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          children: [
            ChoiceChip(
              key: const ValueKey('frame_none'),
              label: Text(t('No frame')),
              selected: _frame == null,
              onSelected: (_) async {
                p.selectFrame(null);
                setState(() => _frame = null);
                await _changed();
              },
            ),
            for (final id in kFrameCost.keys)
              ChoiceChip(
                key: ValueKey('frame_$id'),
                label: Text(
                  p.frames.contains(id)
                      ? t(_frameNames[id]!)
                      : '${t(_frameNames[id]!)} ${seedCostText(kFrameCost[id]!)}',
                ),
                selected: _frame == id,
                onSelected: (_) async {
                  setState(() => _frame = id);
                  if (p.selectFrame(id)) await _changed();
                },
              ),
          ],
        ),
        if (preview)
          TextButton(
            key: const ValueKey('frame_buy'),
            onPressed: () async {
              final id = _frame!;
              if (!p.buyFrame(id)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      t('Not enough seeds yet. One more arrives tomorrow.'),
                    ),
                  ),
                );
                return;
              }
              setState(() {});
              await _changed();
            },
            child: Text(
              L10n.lang.value == Lang.ja
                  ? '迎える ${seedCostText(kFrameCost[_frame]!)}'
                  : 'Get it ${seedCostText(kFrameCost[_frame]!)}',
            ),
          ),
        Text(
          t(
            'Frames are only for looks. Putting one on or taking it off is always free.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, height: 1.4, color: kSub),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ja = L10n.lang.value == Lang.ja;
    return AlertDialog(
      key: const ValueKey('postcard_dialog'),
      title: Text(ja ? '📮 今日の庭ポストカード' : "📮 Today's garden postcard"),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 280,
              child: RepaintBoundary(
                key: _boundary,
                child: PostcardCard(
                  g: widget.g,
                  birdId: _bird,
                  date: widget.date,
                  frame: _frame,
                  width: 280,
                ),
              ),
            ),
            const SizedBox(height: 10),
            _frameChips(),
            if (widget.birds.length > 1) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final b in widget.birds)
                    ChoiceChip(
                      label: Text(widget.g.labelFor(b)),
                      selected: b == _bird,
                      onSelected: (_) => setState(() => _bird = b),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Text(
              ja
                  ? '共有は、えらんだときだけ。しなくても、なにも変わりません。'
                  : 'Sharing is only if you choose. Nothing changes if you don\'t.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, height: 1.4, color: kSub),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(ja ? 'とじる' : 'Close'),
        ),
        FilledButton.icon(
          key: const ValueKey('postcard_share'),
          onPressed: _busy || !_owned ? null : _share,
          icon: const Icon(Icons.image_outlined, size: 18),
          label: Text(ja ? '画像を共有' : 'Share image'),
        ),
      ],
    );
  }
}
