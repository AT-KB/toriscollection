/// 図鑑。現行(Streamlit)の「📖 図鑑」に当たる。
///
/// **全43種(`assets/data/birds.json`)が折りたたみ(プルダウン)で並ぶ。** 開くと図鑑の1ページが出る。
/// 見出しの印は3段階で、儀式を経て近くで会うまで正体は分からない:
///   ❓ まだ来ていない  → 名前も「???」、中身も明かさない
///   🐦 来訪済み        → 名前と中身が出る。図版は**小さなアイコン**
///   🪶 近くで出会った  → 図版が**詳細画に入れ替わる**
///
/// 会う前を白紙にはしない(CEO 2026-08-16「近くで会っていない鳥はアイコンを
/// 表示、それを近くで会ったらディテールに入れ替えるイメージ」)。
/// **会うと絵が育つ**、が伝わればよい。
///
/// 並びは「地域別 / レア度順」の2通り(現行の segmented_control と同じ)。
/// 庭が痩せても、ここの記録は減らない(交渉不能の原則2「罰しない」)。
library;

import 'package:flutter/material.dart';
import 'package:toris_core/toris_core.dart' as core;

import '../alarm/alarm.dart' show alarmBirds;
import '../credits.dart';
import '../i18n.dart';
import '../ui/bird_mark.dart';
import '../ui/open_link.dart';
import '../ui/theme.dart';
import '../ui/lang_button.dart';
import 'silhouette.dart';
import 'attachment.dart';
import 'garden_state.dart';
import 'long_record_page.dart';
import 'regulars_ui.dart';
import 'popups.dart';
import 'season_sets_card.dart';
import 'postcard.dart';
import 'why_came.dart';

/// 図鑑の版面の色。紙・図版の枠・罫線。
const Color kPage = Color(0xFFFBFAF3);
const Color kPlate = Color(0xFFF1F4E8);
const Color kRule = Color(0xFFE1E6D4);

class GuidePage extends StatefulWidget {
  final Garden? garden;
  /// 同じタブのもう1画面との切り替え(`PairSwitch`)。見出しの下に出す。
  final PreferredSizeWidget? switcher;

  /// 「この子の声で起きる」から目覚ましの画面へ(issue #55)。無ければリンクは出ない。
  final VoidCallback? onOpenAlarm;
  const GuidePage({super.key, this.garden, this.switcher, this.onOpenAlarm});

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  /// 並び。現行と同じ2通り。
  String _sort = 'region';

  @override
  Widget build(BuildContext context) {
    final g = widget.garden;
    if (g == null) {
      return Scaffold(
        appBar: AppBar(title: Text(t('Guide')), bottom: widget.switcher),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final ids = g.data.birds.keys.toList();
    if (_sort == 'rarity') {
      ids.sort((a, b) => ((g.data.birds[a]?['rarity'] as num?) ?? 0)
          .compareTo((g.data.birds[b]?['rarity'] as num?) ?? 0));
    } else {
      // 地域別: 好む土地でまとめ、そのなかは名前順
      ids.sort((a, b) {
        final ba =
            ((g.data.birds[a]?['biome_pref'] as List?) ?? const []).join(',');
        final bb =
            ((g.data.birds[b]?['biome_pref'] as List?) ?? const []).join(',');
        final c = ba.compareTo(bb);
        if (c != 0) return c;
        final na = nameOf(g.data.birds[a], a);
        final nb = nameOf(g.data.birds[b], b);
        return na.compareTo(nb);
      });
    }

    bool met(String b) => g.discovered.contains(b) || (g.observed[b] ?? 0) > 0;
    final found = ids.where(met).length;
    // **来た鳥を上に**(2026-11-17)。地域順のままだと、京都の庭でも
    // シャーロットの「???」が一面に並び、12羽に会っていても見えなかった。
    // 図鑑の顔は「来た鳥」。並び順(地域・レア度)は、その中と、まだの中で効く。
    final order = {for (var i = 0; i < ids.length; i++) ids[i]: i};
    ids.sort((a, b) {
      final ma = met(a), mb = met(b);
      if (ma != mb) return ma ? -1 : 1;
      return order[a]!.compareTo(order[b]!);
    });

    return Scaffold(
      appBar: AppBar(
          title: Text('${t('Birds that came')}  $found/${ids.length}'),
          actions: const [LangButton()],
          bottom: widget.switcher),
      body: Column(children: [
        // 言語の切り替えは見出しの右(`LangButton`)だけにした(2026-11-17
        // シンプル化)。ここにも同じものがあり、操作子が二重だった。
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'region', label: Text(t('By region'))),
              ButtonSegment(value: 'rarity', label: Text(t('By rarity'))),
            ],
            selected: {_sort},
            onSelectionChanged: (s) => setState(() => _sort = s.first),
          ),
        ),
        // 見つけたつながり(issue #61)。**数だけ**。全体の何%かは言わない・未達の表示は無い。
        if (linkCount(g) > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(linkTotalLine(linkCount(g)),
                  key: const ValueKey('dex_link_total'),
                  style: const TextStyle(fontSize: 12, color: kSub)),
            ),
          ),
        // 庭のこよみ(issue #75)。見たい人だけが入る。庭には出さない。
        CalendarDoor(g: g, onBack: () => setState(() {})),
        // 庭守り(issue #74)。減らない合計と称号。次までの残りは言わない。
        KeeperLine(g),
        // 庭のなじみ(Lv と日数)は表に出さない(2026-11-17 シンプル化)。
        // 仕組みは `core.pacing` で効き続け、上がったときに庭で一言だけ伝える。
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
            // 最後の1行は写真のクレジットへの入口(副次的な操作は下に小さく)。
            itemCount: 1 + ids.length + (hasPhotoCredits ? 1 : 0),
            itemBuilder: (_, k) {
              // 先頭は季節のセット(issue #73)。集め切れる小さな組。空欄と開始済みが見える。罰なし。
              // 一覧の中に置く(開いても画面からはみ出さない)。
              if (k == 0) return SeasonSetsCard(g: g);
              final i = k - 1;
              return i == ids.length
                  ? _PhotoCreditsLink(g)
                  : _Entry(g, ids[i], () async {
                      setState(() {});
                      await g.save();
                    }, onOpenAlarm: widget.onOpenAlarm);
            },
          ),
        ),
      ]),
    );
  }
}

/// 1種ぶんの折りたたみ。
class _Entry extends StatelessWidget {
  final Garden g;
  final String id;

  /// 名前をつけたあと、図鑑を建て直して保存する。
  final Future<void> Function() onChanged;

  /// 目覚ましの画面へ(issue #55)。
  final VoidCallback? onOpenAlarm;
  const _Entry(this.g, this.id, this.onChanged, {this.onOpenAlarm});

  String _name(Map<String, dynamic> m, String key) => nameOf(m[key], key);

  /// まだ来ていない鳥を呼ぶヒント(機能の戦略 F2、CEO 2026-11-18 承認)。
  ///
  /// 計算は `core.suggestForBird`(Python の `suggest_for_bird` と突き合わせ済み)を
  /// そのまま使う。**新しい判定は作らない**(原則4: 食物網どおりのことしか言わない)。
  /// 今の土地に来ない鳥・今は来られない鳥には何も言わない。
  /// 計算は `Garden.plantHintFor`(きょうの一羽と共通)。
  ({String line, String? plantShort})? _hint() => g.plantHintFor(id);

  @override
  Widget build(BuildContext context) {
    final b = (g.data.birds[id] as Map?) ?? const {};
    final observed = (g.observed[id] ?? 0) > 0; // 近くで出会った
    // 近くで会えた鳥は、当然「来た鳥」でもある(app.py 図鑑タブと同じ判定)。
    final discovered = g.discovered.contains(id) || observed;
    final rarity = ((b['rarity'] as num?) ?? 0.5).toDouble();
    final stars = '★' * (1 + (rarity * 5).toInt());
    final days = g.birdDays[id] ?? 0;

    // 声だけ聞こえた鳥(姿はまだ): ♪ と影。名前は明かさない。
    final heardOnly = !discovered && g.heard.contains(id);
    final icon = observed ? '🪶' : (discovered ? '🐦' : (heardOnly ? '♪' : '❓'));
    final title = discovered ? nameOf(b, id) : '???';
    final hint = discovered ? null : _hint();
    final why = discovered ? whyDexLine(g, id) : null;
    // 本物の写真は、**近くで会った鳥だけ**(大きいドット絵が出るのと同じ時)。
    final photo = showGuidePhoto(id, observed: observed);

    // **表を自分で書かない。** `toris_core` の移植をそのまま使う。
    // 以前は Dart 側に7分類を手で書いていて、実データが使う
    // crow/falcon/fox/rodent/weasel が抜け、図鑑に生のキーが出ていた。
    final prof = core.buildBirdProfile(
      birdId: id,
      bird: b.cast<String, dynamic>(),
      plants: g.data.plants,
      insects: g.data.insects,
      biomes: g.data.biomes,
      predatorsData: g.data.predators,
    );
    final likes = <String>[
      for (final l in prof.likes)
        if (l.kind == 'plant')
          '${g.data.plants[l.id]?['icon'] ?? '🌱'} ${_name(g.data.plants, l.id)}'
        else
          '🐛 ${_name(g.data.insects, l.id)}',
    ];
    final home = <String>[
      for (final x in prof.home) nameOf(g.data.biomes[x], x, enKey: 'name_en'),
    ];
    final foundLinks = discovered ? foundLinkNames(g, id) : const <String>[];
    final fears = [for (final f in core.predatorLabels(id, g.data.predators)) t(f)];
    // 属レベル(同属の近縁種の記録から採ったもの)は、**黙って種の事実にしない**。
    // Python 側は同じ場所で「(from records of close relatives)」と断っていたのに、
    // 移植で落ちていた(2026-08-18 の監査で発覚)。原則4「生態に誠実」。
    // 文言は i18n.py の出荷済みの英語をそのまま使う。
    final fearsNote = core.predatorIsGenusLevel(id, g.data.predators)
        ? t('(from records of close relatives)')
        : null;

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        leading: Text(icon, style: const TextStyle(fontSize: 22)),
        title: Text(g.favorite == id && discovered ? '♥ $title' : title,
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: discovered ? kInk : kSub)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              discovered && days > 0
                  ? '$stars  ·  ${_badge(days)}'
                  // たたんだままでも、次に何を植えればいいかが見える(F2)。
                  : (hint?.plantShort != null
                      ? '$stars  ·  ${hint!.plantShort}'
                      : stars),
              style: const TextStyle(fontSize: 12, color: kSub),
            ),
            // 「なぜ来たか」を1行で(issue #53)。**来た鳥だけ**。まだの鳥は何も明かさない。
            // 食物網でつながるときだけ言い、つながりが無ければ種の好みを「好きなもの」として言う。
            if (discovered && why != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(why,
                    key: ValueKey('dex_why_$id'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: kInk)),
              ),
          ],
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: !discovered
                // まだ来ていない鳥は、何も明かさない。
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (heardOnly)
                            Row(children: [
                              BirdChip(g, id, seen: false, size: 40),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Text(
                                      t('♪ Heard its voice. Not seen yet.'),
                                      style: const TextStyle(color: kInk))),
                            ])
                          else
                            Text(t('Not yet in your garden.'),
                                style: const TextStyle(color: kSub)),
                          if (hint != null) ...[
                            const SizedBox(height: 6),
                            Text(hint.line,
                                style: const TextStyle(
                                    fontSize: 13, height: 1.45, color: kInk)),
                          ],
                        ],
                      ),
                    ),
                  )
                // ── 図鑑の1ページ ──
                : Container(
                    decoration: BoxDecoration(
                      color: kPage,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: kRule),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 見出し: 図版 + 英名 + 学名。図鑑の版面らしく左に絵。
                        // 近くで会った鳥は、ドット絵の下に**本物の写真**を小さく
                        // (「この子は、本物はこう」。主役はドット絵のまま)。
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Column(mainAxisSize: MainAxisSize.min, children: [
                              _plate(observed),
                              if (photo) ...[
                                const SizedBox(height: 8),
                                BirdPhoto(id, width: 112, maxHeight: 112),
                              ],
                            ]),
                            const SizedBox(width: 14),
                            Expanded(
                                child: _heading(
                                    context, b, stars, days, observed)),
                          ],
                        ),
                        // 写真の撮影者・ライセンス・出典を1行で(押すと出典を開く)。
                        if (photo)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: PhotoCreditLine(id, size: 10.5),
                          ),
                        const _Rule(),
                        // 来訪レシートの因果(植えたもの → 食べたもの → 来た鳥)。つながりがあるときだけ。
                        if (receiptChain(g, id) != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(receiptChain(g, id)!,
                                key: ValueKey('dex_chain_$id'),
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    height: 1.45,
                                    fontWeight: FontWeight.w600,
                                    color: kInk)),
                          ),
                        _Row(t('Likes'), likes),
                        _Row(t('Home'), home),
                        _Row(t('Fears'), fears, note: fearsNote),
                        // あなたの庭で実際に見つかったつながり(あれば)。無ければ何も出さない。
                        if (foundLinks.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(linkBirdLine(foundLinks),
                                key: ValueKey('dex_links_$id'),
                                style: const TextStyle(
                                    fontSize: 13, height: 1.45, color: kInk)),
                          ),
                        // 回数クラブ(issue #75)。届いた節目だけ。「あと何回」は言わない。
                        if (g.longRec.topClub(id) != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(clubOne(g.longRec.topClub(id)!),
                                key: ValueKey('dex_club_$id'),
                                style: const TextStyle(
                                    fontSize: 13, height: 1.45, color: kInk)),
                          ),
                        _OutLinks(b),
                        // 推し(issue #61)。いつでも変えられる。選ばなくても何も変わらない。
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            key: ValueKey('dex_favorite_$id'),
                            onPressed: () async {
                              g.setFavorite(g.favorite == id ? null : id);
                              await onChanged();
                            },
                            child: Text(g.favorite == id
                                ? t('♥ Your favorite · tap to unset')
                                : t('♡ Make it my favorite')),
                          ),
                        ),
                        // 近くで会えた鳥で、目覚ましに鳴らせる種なら、そっと入口を(押さなくてよい)。
                        if (observed &&
                            onOpenAlarm != null &&
                            alarmBirds.any((a) => a.key == id))
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              key: const ValueKey('dex_wake_link'),
                              onPressed: onOpenAlarm,
                              child: Text(t('🌅 Wake to this bird')),
                            ),
                          ),
                        // 説明文は**種データに両方入っている**(`export_data.py` の
                        // FIELDS)。和文が欠けている種は英文に落とす。
                        if (b['description_en'] != null) ...[
                          const _Rule(),
                          Text(
                              (L10n.lang.value == Lang.ja
                                      ? (b['description'] ?? b['description_en'])
                                      : b['description_en'])
                                  as String,
                              style: const TextStyle(
                                  fontSize: 14, color: kInk, height: 1.7)),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// 見出し。英名 → 学名(斜体)→ レア度と会った日数。
  Widget _heading(BuildContext context, Map b, String stars, int days,
          bool observed) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(nameOf(b, id),
              style: const TextStyle(
                  fontSize: 19,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: kInk)),
          if (b['scientific'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(b['scientific'] as String,
                  style: const TextStyle(
                      fontSize: 13,
                      fontStyle: FontStyle.italic,
                      color: kSub)),
            ),
          // 誰の録音か(軸 2026-11-13。xeno-canto の表記義務でもある)。
          if (creditLine(id) != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(creditLine(id)!,
                  style: const TextStyle(fontSize: 11, color: kSub)),
            ),
          const SizedBox(height: 8),
          Text(days > 0 ? '$stars   ${_badge(days)}' : stars,
              style: const TextStyle(fontSize: 12, color: kSub)),
          // 段階(出会いの再設計 2026-12-27): 姿を見た(来て、図鑑に載った)→ そばに来てくれた(特別な記録)。
          // 「声が聞こえた(シルエット)」の段は、来る前の記録が無いので持たない(設計文書 §4)。
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                observed
                    ? t('🪶 Came close to you')
                    : t('🐦 Seen in your garden'),
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600, color: kInk)),
          ),
          _guestBook(),
          if (!observed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  t('Watch quietly in the garden, and it may come close.'),
                  style: const TextStyle(
                      fontSize: 12, height: 1.45, color: kSub)),
            )
          else
            _tame(context),
          // 庭の常連さん(issue #74)。来客簿・慣れのあとに置く(上の入口の位置は動かさない)。
          RegularCard(g, id, onChanged),
        ],
      );

  /// 来客簿(issue #53): 初めて会った日・会った日数・そばに来てくれた回数。
  /// **あった記録だけ**。日付を持たない古い記録は、日付の行を出さない(でっち上げない)。
  /// 増える一方の記録で、休んでも減らない。
  Widget _guestBook() {
    final ja = L10n.lang.value == Lang.ja;
    final first = g.firstMetDay[id];
    final days = g.birdDays[id] ?? 0;
    final near = g.observed[id] ?? 0;
    final rows = <String>[
      if (first != null) ja ? '初めて会った日: ${_dayLabel(first, ja)}' : 'First met: ${_dayLabel(first, ja)}',
      if (days > 0) ja ? '会った日数: $days日' : 'Days met: $days',
      if (near > 0) ja ? 'そばに来てくれた: $near回' : 'Came close: $near ${near == 1 ? 'time' : 'times'}',
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      key: ValueKey('guest_book_$id'),
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in rows)
            Text(r, style: const TextStyle(fontSize: 12, height: 1.5, color: kSub)),
        ],
      ),
    );
  }

  /// `YYYY-MM-DD` → 「2026年12月25日」/「Dec 25, 2026」。読めなければそのまま。
  String _dayLabel(String ymd, bool ja) {
    final p = ymd.split('-');
    if (p.length != 3) return ymd;
    final y = int.tryParse(p[0]), m = int.tryParse(p[1]), d = int.tryParse(p[2]);
    if (y == null || m == null || d == null || m < 1 || m > 12) return ymd;
    return postcardDate(DateTime(y, m, d));
  }

  /// 慣れ(`core.pacing`)。近くで会うほど警戒心が下がり、慣れきると名前をつけられる。
  Widget _tame(BuildContext context) {
    final meets = g.observed[id] ?? 0;
    final names = g.nicknames[id] ?? const <String>[];
    final next = core.meetsToNextSlot(meets);
    const sub = TextStyle(fontSize: 12, height: 1.45, color: kSub);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // まだ1つも枠が無いあいだは、慣れのメーターを出す。
        if (core.nicknameSlots(meets) == 0)
          Text(
              tameLine(
                  '●' * meets.clamp(0, core.kNicknameMeets) +
                      '○' * (core.kNicknameMeets - meets)
                          .clamp(0, core.kNicknameMeets),
                  core.kNicknameMeets - meets),
              style: sub),
        // 名前のある子たち。押すと名前を変えられる(空にすると外れる)。
        if (names.isNotEmpty)
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final n in names)
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.favorite_rounded, size: 14),
                label: Text(n),
                onPressed: () => _askName(context, rename: n),
              ),
          ]),
        if (g.canNickname(id))
          TextButton.icon(
            style: TextButton.styleFrom(
                padding: EdgeInsets.zero, foregroundColor: kInk),
            icon: const Icon(Icons.edit_rounded, size: 16),
            label: Text(nameSlotLabel(names.length + 1)),
            onPressed: () => _askName(context),
          )
        else if (names.isNotEmpty && next != null)
          Text(nextNameLine(next), style: sub),
      ]),
    );
  }

  Future<void> _askName(BuildContext context, {String? rename}) async {
    if (await showNameDialog(context, g, id, rename: rename)) await onChanged();
  }

  /// 図版。**近くで会う前はアイコン、会ったら詳細画に入れ替わる。**
  ///
  /// 会う前を白紙にする必要はない(CEO 2026-08-16)。会うと絵が育つ、が
  /// 伝わればよい。詳細画が無い種は、会ってもアイコンが少し大きくなるだけ。
  Widget _plate(bool observed) {
    const box = 112.0;
    final detail = g.detailSpriteFor(id);
    final small = g.spriteFor(id);

    Widget art;
    if (observed && detail != null) {
      art = Image.asset(detail,
          height: box - 14, filterQuality: FilterQuality.none);
    } else if (small != null) {
      art = Image.asset(small,
          height: observed ? box - 30 : 54, filterQuality: FilterQuality.none);
    } else {
      art = BirdMark.forBird((g.data.birds[id] as Map?)?.cast<String, dynamic>(),
          size: observed ? 74 : 50);
    }

    return Container(
      width: box,
      height: box,
      decoration: BoxDecoration(
        color: kPlate,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: kRule),
      ),
      alignment: Alignment.center,
      // 会った瞬間に、静かに入れ替わる。
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: SizedBox(key: ValueKey(observed), child: art),
      ),
    );
  }

  /// 会った日数の節目。`badges.py` と同じ区切り。
  ///
  /// ⚠️ **「1 days」と出ていた**(2026-10-20、ストア用スクショを撮って発覚)。
  /// 英語は1日だけ単数。日本語は助数詞なので単複の区別が無い。
  String _badge(int days) {
    final ja = L10n.lang.value == Lang.ja;
    final unit = ja ? '日' : (days == 1 ? 'day' : 'days');
    final together = ja ? 'いっしょに$days$unit' : '$days $unit together';
    if (days >= 100) return '🏅 $together';
    if (days >= 30) return '🌿 $together';
    if (days >= 10) return '🌱 $together';
    return ja ? '$days$unit' : '$days $unit';
  }
}

/// 図鑑に本物の写真を出すか。**近くで会った鳥で、写真がある**ときだけ。
///
/// 来ただけの鳥・まだ来ていない鳥には出さない(会う前は「何も明かさない」/
/// 会うと絵が育つ、と同じ扱い)。写真が無い種は今までどおりの表示。
bool showGuidePhoto(String birdId, {required bool observed}) =>
    observed && photoPathFor(birdId) != null;

/// 図鑑の一番下の、写真のクレジットへの入口。
class _PhotoCreditsLink extends StatelessWidget {
  final Garden g;
  const _PhotoCreditsLink(this.g);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Center(
          child: TextButton.icon(
            key: const ValueKey('open_photo_credits'),
            style: TextButton.styleFrom(foregroundColor: kSub),
            icon: const Icon(Icons.photo_library_outlined, size: 16),
            label: Text(t('Photo credits'), style: const TextStyle(fontSize: 13)),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => PhotoCreditsPage(
                birds: g.data.birds,
                // まだ来ていない鳥は、ここでも名前と写真を伏せる。
                known: {
                  ...g.discovered,
                  for (final e in g.observed.entries)
                    if (e.value > 0) e.key,
                },
              ),
            )),
          ),
        ),
      );
}

/// 項目のあいだの罫線。図鑑らしい区切り。
class _Rule extends StatelessWidget {
  const _Rule();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 11),
        child: Divider(height: 1, thickness: 1, color: kRule),
      );
}

class _Row extends StatelessWidget {
  final String label;
  final List<String> items;

  /// 値のあとに小さく添える但し書き。無ければ null。
  final String? note;
  const _Row(this.label, this.items, {this.note});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          // ⚠️ 幅は**言語で変える**。62 は英語の LIKES / HOME / FEARS に
          // 合わせた値で、日本語の「好きな場所」「苦手なもの」は入らず
          // 値とくっついて出る(2026-10-20 に実機で発覚)。
          // 日本語は字間を詰めず、大文字化もしない(漢字かなには効かない)。
          width: L10n.lang.value == Lang.ja ? 84 : 62,
          child: Text(
              L10n.lang.value == Lang.ja ? label : label.toUpperCase(),
              style: TextStyle(
                  fontSize: L10n.lang.value == Lang.ja ? 11 : 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: L10n.lang.value == Lang.ja ? 0 : 1.0,
                  height: 2.1,
                  color: kSub)),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: items.join('   ·   ')),
              if (note != null)
                TextSpan(
                  text: '  $note',
                  style: const TextStyle(fontSize: 11, color: kSub),
                ),
            ]),
            style: const TextStyle(fontSize: 14, color: kInk, height: 1.6),
          ),
        ),
      ]),
    );
  }
}

/// 実物を見に行くための2つの入口。
///
/// ## なぜ足したか(2026-08-19 CEO)
/// 「画像やウィキに飛ぶ奴、移行漏れてるよね図鑑の」。そのとおりで、
/// `app.py` の図鑑には最初からこの2つが並んでいたのに、Flutter に来ていなかった。
///
/// **なぜ監査で気づけなかったか。** 台帳が数えているのは *公開関数* で、
/// この2つは `app.py` の関数の**中に直接書かれた HTML**だった。関数ではないので
/// 台帳に載りようがない。同じ穴を塞ぐ規則を `migration_audit.py` に足した
/// (app.py の URL が、アプリ側かドロップ一覧のどちらかに必ずあること)。
///
/// 文言は `i18n.py` の出荷済みの英語をそのまま使う。
///
/// ⚠️ 画像検索の語だけは Python と変えてある。Python は **和名**＋学名で
/// 引いていたが、アプリの表示は全部英語なので、英名＋学名で引く。
/// 和名のまま引くと、英語で使っている人に日本語の検索結果が出る。
class _OutLinks extends StatelessWidget {
  final Map bird;
  const _OutLinks(this.bird);

  /// 外のブラウザで開く。開き方の注意は `ui/open_link.dart`
  /// (写真の出典を開くところと共通にした)。
  Future<void> _open(String url) => openOutside(url);

  @override
  Widget build(BuildContext context) {
    final en = '${bird['english'] ?? ''}'.trim();
    final sci = '${bird['scientific'] ?? ''}'.trim();
    if (en.isEmpty && sci.isEmpty) return const SizedBox.shrink();
    final photoQ = Uri.encodeComponent('$en $sci'.trim());
    final wikiQ = Uri.encodeComponent(sci.isNotEmpty ? sci : en);
    // 日本語の人には日本語版を和名で開く。和名が無ければ英語版のまま。
    final jaName = '${bird['name'] ?? ''}'.trim();
    final jaWiki = L10n.lang.value == Lang.ja && jaName.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        _Chip(t('🖼️ See a real photo'),
            () => _open('https://www.google.com/search?tbm=isch&q=$photoQ')),
        jaWiki
            ? _Chip(
                t('📖 Wikipedia (JA)'),
                () => _open('https://ja.wikipedia.org/wiki/Special:Search'
                    '?search=${Uri.encodeComponent(jaName)}'))
            : _Chip(
                t('📖 Wikipedia (EN)'),
                () => _open('https://en.wikipedia.org/wiki/Special:Search'
                    '?search=$wikiQ')),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _Chip(this.label, this.onTap);

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F4EC),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(label,
              style: const TextStyle(fontSize: 13, color: Color(0xFF3A5A3A))),
        ),
      );
}
