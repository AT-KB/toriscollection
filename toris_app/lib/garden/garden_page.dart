/// 庭の画面。現行(Streamlit)の「🏞️ 庭の様子」+「🌱 植える」に当たる。
///
/// 現行と同じ順序で出す:
///   ① 木の情景(鳥が枝に止まっている絵)
///   ② 留守のあいだの出来事(誰が来て、誰が去ったか)
///   ③ 土地
///   ④ 植える
///
/// **時間は勝手に進む**(交渉不能の原則1「受動的である」)。開くたびに、
/// 前回からの経過ぶんだけ庭が動いている。押して進める仕掛けは置かない。
library;

import '../i18n.dart';
import 'dart:math';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:toris_core/toris_core.dart' as core;

import '../ads/ads.dart' as ads;
import '../credits.dart';
import '../review.dart';
import '../radio/radio_engine.dart' show radioIsPlaying;
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import '../ui/lang_button.dart';
import 'arrival_beats.dart';
import 'attachment.dart';
import 'week_letter_door.dart';
import 'record_doors.dart';
import 'daily_bird_card.dart';
import 'first_bird.dart';
import 'silhouette.dart';
import 'garden_scene.dart';
import 'garden_state.dart';
import 'listening.dart';
import 'new_bird_notifier.dart';
import '../alarm/alarm.dart' show Alarm;
import 'plant_niche.dart';
import 'plant_ledger.dart';
import 'plant_season.dart';
import 'planted_first.dart';
import 'reunion.dart';
import 'planted_scene.dart';
import 'milestone_card.dart';
import 'popups.dart';
import 'postcard.dart';
import 'home_widget.dart';
import 'ritual.dart';
import 'regulars.dart';
import 'regulars_ui.dart';
import 'ritual_door.dart';
import 'seeds.dart' show kDecorBirdBath, kDecorCost, kDecorFence, kDecorPebbles, kDecorTuft;
import 'transfer_sheet.dart';
import 'tree_scene.dart';
import 'tutorial_overlay.dart';
import 'why_came.dart' show insectPlantsOf, whyLink;

class GardenPage extends StatefulWidget {
  final void Function(Garden garden)? onChanged;

  /// 目覚ましのタブへ移る(庭の「朝・夜の入口」から)。
  final VoidCallback? onOpenAlarm;

  /// 夜の一言から、ラジオへ(毎日続く仕組み D1)。
  final VoidCallback? onOpenRadio;

  /// 乱数(耳を澄ます・留守のぶん)。試験で同じ流れを2回たどるときだけ渡す。無ければ毎回ちがう。
  final Random? random;

  /// 会えた板を、鳥が絵の上で手前に着くまで待つ上限(製品は [kMetRevealMaxWait] = 6秒のまま)。
  /// 試験で「上限で出る」道を、庭の画面そのもので確かめるときだけ短くする(`met_reveal_test.dart` M4)。
  final Duration metRevealMaxWait;
  const GardenPage(
      {super.key,
      this.onChanged,
      this.onOpenAlarm,
      this.onOpenRadio,
      this.random,
      this.metRevealMaxWait = kMetRevealMaxWait});

  @override
  State<GardenPage> createState() => _GardenPageState();
}

class _GardenPageState extends State<GardenPage>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  Garden? _g;
  late final Random _rng = widget.random ?? Random();

  /// 広告を出している最中。二重に押させない。
  bool _busy = false;

  /// 出会いの儀式。耳を澄ますと、鳥が枝を移りながら近づいてくる。
  Ritual? _ritual;

  /// この儀式で出会えた鳥(終わったらポップアップで見せる)。
  final List<MetBird> _metThisRitual = [];

  /// 庭の絵の上で、鳥がいまどこにいるか(庭の情景 [TreeScene] が書く)。
  final SceneWatch _sceneWatch = SceneWatch();

  /// 会えた鳥を、**鳥が絵の上で手前の場所に着いてから**会えた板に渡す(最長 [kMetRevealMaxWait])。
  /// 記録は会えた瞬間に今どおり済ませる。見せる時だけを合わせる(設計 §4、2026-12-06)。
  late final MetRevealer _reveal;

  /// いま出会いの板を出しているか。**同時に2枚開かない。**
  ///
  /// CEO 2026-08-19「儀式で会えた時のポップが、あえた瞬間に出てほしい」。
  /// 以前は「Enough」を押すまで溜めていたので、手前の枝に来たいちばん
  /// いい瞬間と、知らせが出る瞬間がずれていた。
  bool _showingMet = false;

  /// この回の儀式が「出会い」として記録されるか。始めた時点で決める。
  bool _ritualCounts = true;

  /// 耳を澄ましている間(最長120秒)だけ、画面を点けたままにする口(2026-12-03)。
  /// 始まりで [ScreenAwake.hold]、**どの終わり方でも** [_stopListening] の先頭と
  /// [dispose] で [ScreenAwake.release]。
  final ScreenAwake _awake = ScreenAwake();

  // チュートリアルで**明るく残すもの**の目印。
  final GlobalKey _landKey = GlobalKey();
  final GlobalKey _plantKey = GlobalKey();
  final GlobalKey _watchKey = GlobalKey();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reveal = MetRevealer(_sceneWatch, _onMetReady, maxWait: widget.metRevealMaxWait);
    _boot();
  }

  /// 会えた鳥が、絵の上で手前に着いた(か、上限が来た・待たない場面)。会えた板に出す。
  void _onMetReady(List<MetBird> ready) {
    _metThisRitual.addAll(ready);
    final g = _g;
    if (g != null && mounted) _flushMet(g);
  }

  /// 前面に戻ってきたら、留守のぶんを進める。
  ///
  /// 儀式の最中は触らない(鳥が近づいている途中で庭を作り直さない)。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // ⚠️ **前面から外れたら、儀式を止める。**
    //
    // CEO 2026-08-28「アプリ切ってもずっと流れてる音が。それやめてほしい」。
    // 儀式は鳥の声を looping で鳴らしっぱなしにするが、止めていたのは
    // 「Enough」を押したときと `dispose` のときだけ。
    // `wantKeepAlive` があるのでタブを移っても `dispose` は来ないし、
    // ホームに戻しても来ない。**アプリを離れたあとも90秒鳴り続けていた。**
    //
    // 儀式は「見ている前で近づいてくる」ものなので、
    // 見ていないあいだに進む意味がない(原則1「受動的」— 裏で走らせない)。
    //
    // ⚠️ **ラジオはここで止めない。** 画面が暗くなっても鳴り続けるのが
    // 寝落ちの機能そのもの(`sleep_mode.dart`)。止めたら商品が壊れる。
    if (state != AppLifecycleState.resumed) {
      // 誰にも会えないままここで止まった回は、その顔ぶれを「もう耳を澄ませた」に
      // しない(戻ってやり直せば記録される。`marksRitualDone`、2026-12-03)。
      if (_ritual != null) _stopListening(RitualStop.leftApp);
      // 閉じたら、新しい鳥の知らせを予約する(機能の戦略 F4)。
      if (state == AppLifecycleState.paused) _planNotice();
      return;
    }

    final g = _g;
    if (g == null) return;
    if (_ritual != null) return;
    _advance(g);
  }

  /// 閉じるときに、この先「図鑑に新しく載る鳥」が来るかを本物の計算で先に引き、
  /// 来るならその時刻に知らせる。**「お知らせする」を選んだ人だけ**(原則1)。
  Future<void> _planNotice() async {
    final g = _g;
    if (g == null || g.noticeOptIn != true) return;
    final plan = g.planNewBirdNotice();
    g.notice = plan;
    await g.save();
    if (plan == null) {
      await NewBirdNotifier.cancel();
    } else {
      await NewBirdNotifier.schedule(g, plan);
    }
  }

  /// 新しい鳥が来ていたおかえりのあとに、**一度だけ**聞く。
  Future<void> _offerNotice(Garden g) async {
    if (!mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Want a note when a new bird comes?')),
        content: Text(t('Once a day at most, in the daytime. '
            'You can turn it off any time in your phone settings.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('No thanks'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('Let me know'))),
        ],
      ),
    );
    g.noticeOptIn = yes ?? false;
    await _save();
    if (g.noticeOptIn == true && !await Alarm.hasNotificationPermission()) {
      await Alarm.requestNotificationPermission();
    }
  }

  Future<void> _boot() async {
    await Garden.loadSpriteIds();
    // 庭の絵の場所の一覧(土地ごと)。読めない絵は null のまま(庭は平均色の箱。落ちない)。
    for (final name in kSceneOfBiome.values) {
      await GardenSceneData.load(name);
    }
    // 植えた物の切り抜きの目録(土地ごと)。読めなければ植えた物が絵に出ないだけ(落ちない)。
    // `restore` が植える場所を決めるので、その前に読む。
    for (final land in kSceneOfBiome.keys) {
      await PlantCatalog.load(land);
    }
    final d = await GardenData.load();
    final g = Garden(d);
    // 餌台は `restore` の中で土地の決まりに当てはめる(`Garden.settleFeeders`)。
    // どちらの土地にも最初から開放型の餌台がある(シャーロット CEO 2026-12-01、
    // 京都 CEO 2026-12-13)。リスとタカが来るのはシャーロットだけ(`core.kChainLands`)。
    // ⚠️ 2026-11-17〜12-01 はここで餌台を全部片づけていた(選ぶ画面を外したため)。
    await g.restore();
    await _advance(g);
  }

  /// 留守のあいだのぶんを進めて、「おかえり」を出す。
  ///
  /// ⚠️ **起動時だけでは足りない。**
  /// `initState` は画面を作り直したときしか通らない。ホームに戻して数時間後に
  /// 戻ってきても Flutter の処理は生きたままなので、ここを通らず庭が
  /// 止まっていた。**「なんで到来全然しないの」の正体**(2026-08-18)。
  /// OS がアプリを殺すまで、何時間放っておいても鳥は来なかった。
  /// 進めている最中か。**重ならないようにする。**
  /// 「おかえり」を待っているあいだに前面へ戻ると、もう一度ここへ来て
  /// 板が2枚開く。何も起きていなければ板は出ないので普段は起きないが、
  /// 出来事があった直後に切り替えると起きうる。
  bool _advancing = false;

  Future<void> _advance(Garden g) async {
    if (_advancing) return;
    _advancing = true;
    try {
      await _advanceInner(g);
    } finally {
      _advancing = false;
    }
  }

  Future<void> _advanceInner(Garden g) async {
    // 開いたら、予約していた知らせは取り消す(もう見ているので要らない)。
    await NewBirdNotifier.cancel();
    final before = g.lastSeenAt;
    final openDaysBefore = g.openDays;
    // 開いた時点で、留守のあいだのぶんを進める。押させない。
    g.catchUp(_rng);
    final hoursAway = before == null
        ? 0.0
        : DateTime.now().difference(before).inSeconds / 3600.0;
    await g.save();
    if (!mounted) return;
    widget.onChanged?.call(g);
    setState(() => _g = g);

    // **一度に開くのは1つだけ。** 起動時は「おかえり」だけ(出会いは儀式のあと)。
    final arrivals = [
      for (final b in g.lastArrivals) MetBird(b, g.lastFirstTimers.contains(b)),
    ];
    // 声→着地の2コマ(issue #51)。来訪はもう決まっている。見せ方だけを決める。
    final beat = planArrivalBeat(arrivals);
    // 新種も来訪も無い日の「知っている顔」の板: その日はじめて開き、6時間以上あいたときだけ(毎回は出さない)。
    final quiet = arrivals.isEmpty &&
        g.openDays > openDaysBefore &&
        hoursAway >= 6 &&
        g.visiting.isNotEmpty;
    // 植えてから初めて来てくれた日の一文(#132)。板に出る6羽の中から、条件を満たす1つだけ。
    final pf = plantedFirstVisit(
        g,
        g.lastArrivals.take(6).where(g.lastFirstTimers.contains),
        dayKeyOf(DateTime.now()));
    // 久しぶりに会えた常連さんの一文(#136)。#132 の一文がある日は出さない(1日に1文だけ)。
    final ru = reunionForBoard(g, g.lastArrivals.take(6), plantedFirstShown: pf != null);
    final report = AwayReport(
      reunionBird: ru?.birdId,
      reunionLine: ru == null ? null : reunionSentence(g, ru),
      plantedFirstBird: pf?.birdId,
      plantedFirstLine: pf == null ? null : plantedFirstSentence(g, pf),
      hoursAway: hoursAway,
      heard: g.lastHeard.length,
      arrivals: arrivals,
      beat: beat,
      familiar: familiarLine(g, arrivals),
      favorite: favoriteArrivalLine(g, g.lastArrivals),
      quietVisit: quiet,
      seedGain: g.lastSeedGain,
      milestones: g.lastMilestones,
      bondLines: [for (final e in g.lastBondEvents) bondEventText(g.labelFor(e.bird), e)],
      bondEvents: g.lastBondEvents,
      departures: <String>{
        for (final b in g.lastDepartures) g.labelFor(b),
      }.toList(),
      lostPlants: [for (final p in g.lastLostPlants) _name(g.data.plants, p)],
      // 撹乱は種類ごとに一文で語る。倒れた植物はその文の中に入る。
      disturbanceStories: [
        for (final d in g.lastDisturbances)
          // core は英語で組む可変文。日本語は同じ材料から i18n.dart で組み直す。
          (L10n.lang.value == Lang.ja ? disturbanceStoryJa : core.disturbanceStory)(
              d.type, d.icon, [
            for (final p in g.lastLostPlants) _name(g.data.plants, p),
          ]),
      ],
      // ⚠️ 要約は **core が英語で組み立てる可変文**(`summarizeEvents`)。
      // 辞書では引けないので、日本語のときだけ**同じ材料から**組み直す。
      // core は触らない(Python との突き合わせを壊さないため)。
      summary: L10n.lang.value == Lang.ja
          ? summaryJa(g.lastArrivals, (b) => g.labelFor(b))
          : core.summarizeEvents(
              g.lastArrivals,
              (b) => g.labelFor(b),
            ),
    );
    final hint = _welcomeHint(g, report);
    if (report.worthShowing && mounted) {
      // 新種の声は1コマ目といっしょに鳴らす(ラジオが鳴っているときは鳴らさない。録音が無くても板は出る)。
      final vb = report.beat.birdId;
      if (vb != null && report.beat.withVoice && !radioIsPlaying.value) {
        playPreview(vb, seconds: kBeatVoiceSeconds).ignore();
      }
      await showWelcomeBackPopup(context, g, report, hint: hint);
    } else if (hint != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(hint)));
    }
    // 新しい鳥が来ていた日に、知らせを受け取るか**一度だけ**聞く(F4)。
    // ほかの一言を出した日は聞かない(1回に1つ)。
    if (hint == null &&
        report.worthShowing &&
        g.noticeOptIn == null &&
        g.lastFirstTimers.isNotEmpty) {
      await _offerNotice(g);
      return;
    }
    // ── 夜の錨(毎日続く仕組み D1、CEO 2026-11-19)──
    // 夜に開いた人に、寝落ちラジオを**一度だけ**勧める。会えた鳥がいないと
    // ラジオは鳴らないので、会えた鳥がいる人だけ。ほかの一言を出した日は出さない。
    final hour = DateTime.now().hour;
    if (hint == null &&
        (hour >= 21 || hour < 3) &&
        g.observed.isNotEmpty &&
        !g.isFirstDay() &&
        widget.onOpenRadio != null &&
        g.takeHint('night_radio')) {
      await _save();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 10),
          content: Text(t('🌙 Before bed, you can play the birds you have met, '
              'with rain or a campfire. There is a sleep timer.')),
          action: SnackBarAction(
              label: t('Play the radio'), onPressed: widget.onOpenRadio!),
        ));
      }
      return;
    }
    if (hint == null && report.worthShowing) {
      // 一言を出した日はお願いしない(1回に1つ)。
      if (takeReviewChance(g, justNamed: false)) {
        await _save();
        await requestStoreReview();
      }
      return;
    }
    if (hint != null) await _save();
  }

  // ── 説明戦略(2026-11-08)──────────────────────────────────────────
  // 最初に全部は説明しない。**その機能が意味を持つ瞬間に、1つだけ、一度だけ**。
  // 文書: docs/team/proposals/2026-11-08_説明戦略_最初の4分と最初の30日.md

  /// おかえりのときの一言。優先順に1つだけ。
  String? _welcomeHint(Garden g, AwayReport r) => welcomeHintFor(g, r);

  /// 近くで会えたときの一言。優先順に1つだけ。
  String? _metHint(Garden g, List<MetBird> met) {
    // 初日は一言を足さない(会えた板だけ。2026-12-31 初日を絞る)。印は使わないので、2日目以降に出る。
    if (g.isFirstDay()) return null;
    if (g.takeHint('first_meet')) {
      // 最初の段で目覚ましを断った人にだけ、**もう1回だけ**添える。
      final nudge = g.shownHints.contains('alarm_declined') &&
          g.takeHint('alarm_nudge');
      return nudge
          ? t('🎙 Birds you meet up close sing on your radio. '
              'You can also wake up to them.')
          : t('🎙 Birds you meet up close sing on your radio.');
    }
    if (met.any((m) => (g.observed[m.id] ?? 0) >= 2) &&
        g.takeHint('second_meet')) {
      return t('🪶 The more you meet, the more they get used to you. '
          'Once they trust you, you can name them.');
    }
    return null;
  }

  /// 最初の3種には、常連さんの名前を**その場で**聞く(旧い「名前3つ」の問いは issue #110 で無くした)。
  ///
  /// 聞くのは**近くで3回会ってから**(`core.canNickname`。2.1.0「近くで3回会うと名前をつけられる」、
  /// 2回目の一言「なじんだら名前をつけられる」と同じ)。2026-12-31 まではその種に初めて会った回に
  /// 聞いていたので、初日の最初の出会いの直後に問いが重なっていた(CEO「メッセージとして機能多すぎる」)。
  Future<void> _offerNames(Garden g, List<MetBird> met) async {
    for (final m in met) {
      // 最初の3種だけ、常連さんの名前を候補1タップで聞く(断っても何も失わない)。
      if (core.canNickname(g.observed[m.id] ?? 0) &&
          g.book.shouldAskName(m.id) &&
          mounted) {
        if (await showRegularNameDialog(context, g, m.id, quick: true)) {
          await maybeAskReview(g, justNamed: true);
          await _save();
        }
        if (mounted) setState(() {});
      }
    }
    // 出会いで起きたなかよしの出来事(段が上がった・節目)。静かに一行だけ。
    final events = g.book.takeEvents();
    final lines = [for (final e in events) bondEventText(g.labelFor(e.bird), e)];
    if (lines.isNotEmpty && mounted) {
      final up = events.where((e) => e.mark == null).toList();
      final gg = g;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        key: const ValueKey('bond_snack'),
        content: Text(lines.join('\n')),
        // 羽根のカードは任意。押さなくても何も変わらない。
        action: up.isEmpty
            ? null
            : SnackBarAction(
                label: milestoneCardEntryLabel(),
                onPressed: () => showMilestoneCardSheet(context, gg, up.last.bird, tier: up.last.tier, live: true),
              ),
      ));
      await _save();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _awake.release();
    _ritual?.stop();
    _reveal.dispose();
    _sceneWatch.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final g = _g;
    if (g == null) return;
    await g.save();
    // ホームウィジェットは、内容が変わったときだけ渡る(`HomeWidget.sync`)。
    // 保存と画面の更新を待たせない(ネイティブの返事を待たない)。
    HomeWidget.sync(g).ignore();
    widget.onChanged?.call(g);
  }

  String _name(Map<String, dynamic> m, String id) => nameOf(m[id], id);

  /// 一声(2秒)+ 録音者を一言。ラジオが鳴っている間は邪魔しない。
  Future<void> _chirp(String birdId) async {
    if (radioIsPlaying.value) return;
    await playPreview(birdId, seconds: 2);
    final line = creditLine(birdId);
    if (line != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text(line), duration: const Duration(seconds: 2)));
    }
  }

  /// チップに載せる鳥の絵。ドット絵が無い種は、その鳥の色の小鳥で代える
  /// (虫の 🐛 と同じ役回り。ここでも枠組みの既定は使わない)。
  Widget _birdAvatar(Garden g, String birdId) {
    final sprite = g.spriteFor(birdId);
    if (sprite != null) {
      return Image.asset(sprite,
          fit: BoxFit.contain, filterQuality: FilterQuality.none);
    }
    return BirdMark.forBird(
      (g.data.birds[birdId] as Map?)?.cast<String, dynamic>(),
      size: 20,
    );
  }

  /// 植えるものを選ぶ。**開いたときだけ**一覧を見せる。
  Future<void> _openPlantPicker(Garden g) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (ctx, controller) => StatefulBuilder(
          builder: (ctx, setSheet) => ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Text(
                '${t('Planted')}  ${g.planted.length}/${g.maxPlants}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: kInk,
                ),
              ),
              const SizedBox(height: 6),
              const SizedBox(height: 8),
              for (final p in g.availablePlants)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Text(
                    (g.data.plants[p]?['icon'] as String?) ?? '🌱',
                    style: const TextStyle(fontSize: 24),
                  ),
                  title: Text(
                    _name(g.data.plants, p),
                    style: const TextStyle(fontSize: 16, color: kInk),
                  ),
                  // 植える前に、つながる鳥が分かる(見たことのある鳥はカラー、まだは影)。
                  subtitle: _plantSubtitle(g, p),
                  trailing: g.planted.contains(p)
                      ? const Icon(Icons.check_circle, color: kGreen)
                      : (g.planted.length >= g.maxPlants
                            ? null
                            : const Icon(Icons.add_circle_outline, color: kInk)),
                  onTap: () async {
                    setSheet(() {
                      g.planted.contains(p) ? g.remove(p) : g.plant(p);
                    });
                    setState(() {});
                    await _save();
                  },
                ),
            ],
          ),
        ),
      ),
    );
    // 植え終えた直後。初回だけ、つながる鳥を1羽その場で迎える。
    await _afterPlanting(g);
  }

  /// 庭のかざり(水場・置き石・草むら・柵)。買い切り・見た目だけ。足りなくても責めない。
  /// 持っているものは、**出す/しまう**が無料・何度でも(買ったものは減らない)。
  Widget _decorRow(Garden g) {
    const items = <(String, String, String)>[
      (kDecorBirdBath, '💧', 'Stone water basin'),
      (kDecorPebbles, '🪨', 'Garden pebbles'),
      (kDecorTuft, '🌿', 'Grass tuft'),
      (kDecorFence, '🪵', 'Low fence'),
    ];
    return Column(
      key: const ValueKey('decor_row'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // たねの残高は、かざり・枠の文脈(ここ)にだけ出す。植物を植えるのに、たねは要らない。
        Text(seedPocketText(g.pocket.balance),
            key: const ValueKey('seed_chip'),
            style: const TextStyle(fontSize: 14, color: kInk)),
        Text(
            t('One seed arrives every day, whether you open the garden or not. They never expire.'),
            style: const TextStyle(fontSize: 12, height: 1.4, color: kSub)),
        const SizedBox(height: 6),
        for (final (id, icon, name) in items) _decorItem(g, id, icon, name),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
              t('Garden decorations are only for looks. They do not change which birds come. You can put them out or put them away any time, for free.'),
              style: const TextStyle(fontSize: 12, height: 1.4, color: kSub)),
        ),
      ],
    );
  }

  Widget _decorItem(Garden g, String id, String icon, String name) {
    final have = g.pocket.decor.contains(id);
    final shown = g.pocket.decorShown.contains(id);
    final cost = kDecorCost[id]!;
    return Row(
      key: ValueKey('decor_item_$id'),
      children: [
        Text(icon, style: const TextStyle(fontSize: 22)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(t(name), style: const TextStyle(fontSize: 15, color: kInk)),
        ),
        if (have)
          Switch(
            key: ValueKey('decor_toggle_$id'),
            value: shown,
            onChanged: (v) async {
              g.pocket.setDecorShown(id, v);
              setState(() {});
              await _save();
            },
          )
        else
          TextButton(
            key: ValueKey('decor_buy_$id'),
            onPressed: () async {
              if (!g.pocket.buyDecor(id)) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(t('Not enough seeds yet. One more arrives tomorrow.'))));
                return;
              }
              setState(() {});
              await _save();
            },
            child: Text(seedCostText(cost),
                style: TextStyle(color: g.pocket.balance >= cost ? kInk : kSub)),
          ),
      ],
    );
  }

  bool _noteNoLinkShown = false;

  /// 植栽シートの2行目以降。既定は今までどおり(来るかもの鳥だけ)。
  /// 季節の試作(`PLANT_SEASONS`)のときだけ、ニッチ(層・資源)と季節の帯を足す(issue #71)。
  Widget? _plantSubtitle(Garden g, String p) {
    final birds = _birdPreview(g, p);
    final ledger = _ledger(g, p) ?? _record(g, p);
    if (!kPlantSeasons) {
      if (ledger == null) return birds;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [?birds, ledger],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?birds,
        _nicheLine(g, p),
        ?_seasonStrip(p),
        ?ledger,
      ],
    );
  }

  /// 植わっている植物の台帳(issue #87)。実際の記録だけ。庭の絵には何も足さない。
  Widget? _ledger(Garden g, String p) {
    final l = plantLedger(g, p);
    if (l == null) return null;
    final head = ledgerHeadline(l);
    const st = TextStyle(fontSize: 12, color: kSub);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        key: ValueKey('plant_ledger_$p'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(ledgerDateLine(l), style: st),
          if (head != null) Text(head, style: st),
          for (final b in l.birds) Text(ledgerBirdLine(b), style: st),
        ],
      ),
    );
  }

  /// まだ植えていない候補の「これまでの記録」(issue #91)。実際に会った鳥だけ。庭の絵には何も足さない。
  Widget? _record(Garden g, String p) {
    final r = plantRecord(g, p);
    if (r == null) return null;
    const st = TextStyle(fontSize: 12, color: kSub);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        key: ValueKey('plant_record_$p'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(recordHeadline(), style: st),
          for (final b in r) Text(ledgerBirdLine(b), style: st),
        ],
      ),
    );
  }

  /// 層 × 資源。**データがあるものだけ**(蜜・隠れ家・巣材・つるはデータが無いので出さない)。
  Widget _nicheLine(Garden g, String p) {
    final (layer, nb, ni) = nicheOfPlant(g, p);
    final parts = <String>[
      t(nicheLayerKey(layer)),
      if (nb > 0) '${t('Food for birds')} $nb',
      if (ni > 0) '${t('Host for insects')} $ni',
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(parts.join(' · '),
          key: ValueKey('plant_niche_$p'),
          style: const TextStyle(fontSize: 12, color: kSub)),
    );
  }

  /// 1年の姿の帯(1月〜12月)と、いまの姿。常緑で変わらない植物は「一年じゅう同じ姿」。根拠の無い植物は何も出さない。
  Widget? _seasonStrip(String p) {
    final year = seasonYearOf(p);
    if (year == null) {
      return kSeasonExcluded.containsKey(p)
          ? Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(t('Evergreen: looks the same all year'),
                  style: const TextStyle(fontSize: 12, color: kSub)))
          : null;
    }
    final now = seasonMonthNow();
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            key: ValueKey('plant_season_strip_$p'),
            children: [
              for (var m = 1; m <= 12; m++)
                Container(
                  width: 14,
                  height: m == now ? 12 : 8,
                  margin: const EdgeInsets.only(right: 2),
                  color: seasonSwatch(year[m - 1]),
                ),
            ],
          ),
          Text('${t('Now')}: ${t(seasonLabelKey(year[now - 1]))}',
              style: const TextStyle(fontSize: 12, color: kSub)),
        ],
      ),
    );
  }

  /// 植栽シートの1行: この植物を植えると来られる鳥(確率の高い順に最大5羽)。
  /// つながる鳥が居ない植物は何も出さない(でっち上げない)。
  Widget? _birdPreview(Garden g, String plantId) {
    final ids = birdsForPlant(g, plantId);
    if (ids.isEmpty) return null;
    final shown = ids.take(5).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        key: ValueKey('plant_preview_$plantId'),
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          Text(t('May bring'),
              style: const TextStyle(fontSize: 12, color: kSub)),
          for (final b in shown)
            BirdChip(g, b,
                seen: g.discovered.contains(b) || (g.observed[b] ?? 0) > 0,
                size: 26),
          if (ids.length > shown.length)
            Text('+${ids.length - shown.length}',
                style: const TextStyle(fontSize: 12, color: kSub)),
        ],
      ),
    );
  }

  /// 植え終えたあと。最初の1羽(初回だけ)を、声とともに迎える。
  /// つながる鳥が居ない植え方なら、来させずに一言だけ案内する(責めない)。
  Future<void> _afterPlanting(Garden g) async {
    if (!mounted || !g.firstBirdDue) return;
    final r = g.welcomeFirstBird(_rng);
    final b = r.birdId;
    if (b == null) {
      if (!_noteNoLinkShown) {
        _noteNoLinkShown = true;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(t('No birds in this garden come for these yet. '
                'Try planting something else too.'))));
      }
      return;
    }
    await _save();
    if (!mounted) return;
    widget.onChanged?.call(g);
    setState(() {});
    if (!radioIsPlaying.value) {
      // 声(4秒)。録音が無い・鳴らせない端末でも、板はそのまま出る。
      playPreview(b, seconds: 4).ignore();
    }
    await showFirstBirdPopup(context, g, b,
        plant: r.viaPlant == null ? null : _name(g.data.plants, r.viaPlant!),
        viaInsect: r.viaInsect);
  }


  Future<void> _listen() async {
    final g = _g;
    if (g == null || g.visiting.isEmpty) return;
    // チュートリアルの「そっと見守る」段は、押した時点で次へ(覆いは見守るあいだ消える)。
    if (g.tutorialRunning && g.tutorialStep == 2) {
      g.tutorialStep = core.advanceTutorialStep(2);
      _save().ignore();
    }
    // 餌台の連鎖(リス・鷹)を渡す。**開放型を選んでいる庭だけ**驚きが起きる。
    // かご型ならリスが来ないので、儀式も静かなまま(選択がそのまま効く)。
    final r = Ritual(List<String>.from(g.visiting), _rng, chain: g.chain);
    // この回が記録される儀式かどうかを、始めた時点で決める。
    _ritualCounts = g.ritualCounts;
    setState(() => _ritual = r);
    // 耳を澄ましている間は画面を消さない(最長120秒。終わりで必ず外す)。
    _awake.hold();
    await r.start(() {
      if (!mounted) return;
      setState(() {});

      // ⚠️ **終わりの判定は、いちばん先に。**
      // ここは以前 `if (!_ritualCounts) return;` の**下**にあったので、
      // 記録されない回(同じ顔ぶれに二度目)では 90秒たっても畳まれず、
      // 終わりが無いままだった(2026-08-20 実機で発覚)。
      // 数えるかどうかと、終わるかどうかは別の話。
      if (r.timedOut && _ritual != null) {
        _stopListening(RitualStop.timedOut);
        return;
      }

      // 手前まで来た鳥とは「出会えた」。会うほど馴染む。
      // **記録するのは、数える儀式のときだけ。** 眺めるだけの回は何も増えない。
      if (!_ritualCounts) return;

      for (final b in r.met) {
        if (!g.metThisRitual.contains(b)) {
          // 「はじめまして」= **図鑑への新規登録かどうか**。観察回数では見ない
          // (回数で見ると、既に図鑑に載っている鳥にも「はじめて」が出る)。
          final isFirst = !g.discovered.contains(b);
          g.metThisRitual.add(b);
          g.observed[b] = (g.observed[b] ?? 0) + 1;
          g.noteClose(b); // 週の手紙の元(あった日だけ書く)
          // 近くで観察できた鳥は、当然「来た鳥」でもある。
          g.discovered.add(b);
          // 記録はここまで(会えた瞬間)。会えた板は、鳥が絵の上で手前の場所に
          // 着いてから出す(跳んでいる途中・まだ奥にいる間は待つ。最長6秒)。
          _reveal.add(MetBird(b, isFirst));
        }
      }
      // **着いた瞬間に出す。** 儀式は止めない(他の鳥はまだ近づいてくる)。
      _flushMet(g);
    }, assetOf: (b) => 'assets/birds/$b.mp3');
  }

  /// 溜まっている出会いを、順に見せる。
  ///
  /// 儀式は裏で続いているので、見せている間に次の出会いが増えうる。
  /// 1枚ずつ出し切る。
  Future<void> _flushMet(Garden g) async {
    if (_showingMet || _metThisRitual.isEmpty || !mounted) return;
    _showingMet = true;
    try {
      while (_metThisRitual.isNotEmpty && mounted) {
        final batch = List<MetBird>.from(_metThisRitual);
        _metThisRitual.clear();
        if (!mounted) break;
        await showMetBirdPopup(context, g, batch, hint: _metHint(g, batch));
        await _offerNames(g, batch);
      }
    } finally {
      _showingMet = false;
    }
  }

  /// 耳を澄ますのを止める。**止まり方は [how] で受け取る**(2026-12-03)。
  ///
  /// 呼ぶのは3か所だけ: 120秒(`timedOut`)・「もういい」(`userStopped`)・
  /// アプリが前面から外れた(`leftApp`)。会えても儀式は止まらない(ほかの鳥が来る)。
  Future<void> _stopListening([RitualStop how = RitualStop.userStopped]) async {
    // ⚠️ **画面を点けたままにする口は、どの終わり方でも最初に外す。**
    // 下で板(出会いのポップアップ)を待つことがあるので、待つ前に外す。
    _awake.release();
    // 会えた鳥がいたか(ritualDoneFor を置くかの判断に使う。下で消す前に見る)。
    final metAny = _ritual?.met.isNotEmpty ?? false;
    // 絵の上でまだ手前に着いていなかった鳥も、終わるときは待たずに見せる(今どおり)。
    _metThisRitual.addAll(_reveal.takeAll());
    final flewOff = _ritual?.flewOff ?? const <String>{};
    // ⚠️ **板が出ている最中は、ここで新しく開かない。**
    // 90秒で畳むときに、まだ閉じられていない板の上へもう1枚重ねてしまい、
    // 実機で2枚重なっているのを見た(2026-08-20)。残っているぶんは
    // `_flushMet` の繰り返しが拾うので、そちらに任せる。
    final met = _showingMet ? <MetBird>[] : List<MetBird>.from(_metThisRitual);
    if (!_showingMet) _metThisRitual.clear();
    _ritual?.stop();
    final g = _g;
    if (g != null) {
      g.metThisRitual.clear();
      if (marksRitualDone(counts: _ritualCounts, how: how, metAny: metAny)) {
        // **この顔ぶれには、もう耳を澄ませた。** 同じ相手に繰り返して
        // 観察回数を水増しできないようにする(現行 ritual_done_for_residents)。
        // ⚠️ 誰にも会えないままアプリが前面から外れた回は置かない(やり直せば記録される)。
        g.ritualDoneFor = g.visiting.toSet();
      }
      await _save();
    }
    if (mounted) setState(() => _ritual = null);
    if (g != null && met.isNotEmpty && mounted) {
      // 会えた瞬間に出し切れなかったぶん(板を出している最中に終わった等)。
      await showMetBirdPopup(context, g, met, hint: _metHint(g, met));
      await _offerNames(g, met);
      await _save();
    } else if (flewOff.isNotEmpty && mounted) {
      // 会えないまま終わった回。**責めない言い方にする**(原則2)。
      // 失ったものは無く、もう一度押せばやり直せる。
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(flewOff.length == 1
            ? t('It kept its distance today.')
            : t('They kept their distance today.')),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final g = _g;
    if (g == null) {
      return Scaffold(
        appBar: AppBar(title: Text(t('Garden'))),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final web = g.web;

    // ── チュートリアルの覆い ──
    // 進み具合を見て段を繰り上げる(「次へ」では進めない段がある)。
    if (g.tutorialRunning) {
      final resolved = core.resolveTutorialStep(
        g.tutorialStep,
        // 2つ植えたら進む(機能の戦略 F1)。
        hasPlanted: g.planted.length >= core.kTutorialPlants,
      );
      if (resolved != g.tutorialStep) {
        g.tutorialStep = resolved;
        WidgetsBinding.instance.addPostFrameCallback((_) => _save());
      }
    }

    return Scaffold(
      appBar: AppBar(
        // **開発版だけ**:見出しを長押しすると、留守を18時間ぶん進める。
        // 宣伝素材を撮るとき、鳥が来るのを実時間で待たずに済ませるため
        // (2026-11-17)。進め方そのものは本物の `catchUp` で、結果は作らない。
        title: GestureDetector(
          onLongPress: kDebugMode
              ? () {
                  g.lastSeenAt = (g.lastSeenAt ?? DateTime.now())
                      .subtract(const Duration(hours: 18));
                  _advance(g);
                }
              : null,
          child: Text(t('Garden')),
        ),
        actions: [
          const LangButton(),
          // 端末を替えるときの控え。ふだんは押さないので、隅に小さく。
          // **チュートリアル中は出さない**(2026-11-03)。Play の審査担当者が
          // 案内の途中でここを開き、コード欄をログイン画面と判定して却下した。
          // チュートリアルは「やることを1つに保つ」ので、ここも隠すのが筋。
          if (!g.tutorialRunning)
          IconButton(
            tooltip: t('Move your garden'),
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => showTransferSheet(
              context,
              g,
              onRestored: () async {
                widget.onChanged?.call(g);
                setState(() {});
              },
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          ListView(
            // 情景は画面の幅いっぱい(左右の余白なし。設計 2026-12-02 §3)。
            // 下の一覧は今までどおり左右 20px の余白(下の `_pad`)。
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 32),
            children: [
              // ── ① 庭の情景。ここが庭の顔。 ──
              // 先に描いた1枚の絵(土地ごと)と、その上のちびドットの鳥。
              // 植えたものは、絵の植える場所①〜④に同じ描き方の切り抜きで出す(CEO 2026-12-13)。
              // 下の「植えたもの」の一覧も今までどおり。
              TreeScene(
                scene: gardenSceneFor(g),
                // 鳥がいまどこにいるか(会えた板を、手前に着いてから出すため)。
                watch: _sceneWatch,
                scare: _ritual?.scare,
                // 「そっと見守る」あいだ、声が聞こえるほど近い鳥(中の枝・手前の枝)は、声に合わせて
                // 体をはずませる。声は儀式が鳴らしているものだけ(鳴っていない鳥は歌うふりをしない)。
                singing: {
                  if (_ritual != null && _ritual!.running)
                    for (final b in g.visiting)
                      if ((_ritual!.branch[b] ?? 0) >= 1) b
                },
                // 寄り添い(issue #101): 実際に起きたときだけ、日付と2種を台帳に書く(1日1組1件)。
                onCompanion: (a, b) {
                  if (g.book.noteScene(a, b, dayKeyOf(DateTime.now()))) _save().ignore();
                },
                // 相方(issue #122): 並んで休んだことが実際に起きたときだけ、日付と常連さんの種を書く(1日1種1件)。
                // 相方そのものは何も書かない(名前・個体・数)。
                onTwin: (id) {
                  if (g.book.noteTwin(id, dayKeyOf(DateTime.now()))) {
                    _save().ignore();
                  }
                },
                // リスとタカは `feeder_chain` が「いる」と言うときだけ(`Garden.sceneAnimals`)。
                hasSquirrel: g.sceneAnimals.squirrel,
                hasRaptor: g.sceneAnimals.hawk,
                // 土地のいちばん大きい鳥の枠(4羽まで重ならずに置ける場所を残すため)。
                bound: g.landBirdBound,
                plantStages: g.plantStages(),
                // 季節の姿(issue #71。既定オフ。見た目だけ)。
                plantSeasons: kPlantSeasons ? g.plantSeasons(seasonMonthNow()) : const {},
                decor: g.pocket.decorShown,
                // 用のある植えた物へ寄せる(CEO 2026-12-30)。「そっと見守る」のあいだは近さどおり。
                gather: _ritual == null,
                entrances: true,
                birds: [
                  for (final b in g.visiting)
                    PerchedBird(
                      id: b,
                      english: g.labelFor(b),
                      // 儀式のあいだは、いま止まっている枝をそのまま出す
                      depth: _ritual != null
                          ? Ritual.depthName(_ritual!.branch[b] ?? 0)
                          : g.depthOf(b),
                      // 庭の鳥はちびドット(2026-11-29 ドット絵の戦略 C)。
                      // 下のチップは今までどおり64pxの絵。
                      chibi: g.chibiFor(b),
                      dots: g.chibiSizeOf(b),
                      data: g.data.birds[b] as Map<String, dynamic>?,
                      // 「なぜ来たか」の一文と同じ食物網(絵と文をそろえる)。
                      visits: insectPlantsOf(g, b),
                      why: whyLink(g, b)?.plantId,
                      // 長くいる常連さんの落ち着き(見た目のそぶりだけ。確率には触れない)。
                      bondTier: g.book.tierOf(b),
                    ),
                ],
              ),
              ...<Widget>[
              const SizedBox(height: 12),
              // いま来ている鳥。**虫と同じ形**(絵 + 名前のチップ)で下に出す
              // (CEO 2026-08-16「land の鳥も insects みたいに名前とアイコンを
              // 下に出して」)。木の上の鳥は小さいので、ここで誰か分かる。
              if (g.visiting.isEmpty)
                Text(
                  t('No one yet.'),
                  style: TextStyle(color: kSub, fontSize: 15),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final b in g.visiting)
                      // 押すと一声鳴く(軸 2026-11-13)。庭にいる鳥の声が庭から
                      // 聞こえるのは自然。図鑑にも慣れにも**数えない**。
                      ActionChip(
                        avatar: _birdAvatar(g, b),
                        label: Text(g.favorite == b
                            ? '♥ ${g.labelFor(b)}'
                            : g.labelFor(b)),
                        onPressed: () => _chirp(b),
                      ),
                  ],
                ),
              const SizedBox(height: 8),
              Text(
                '${web.temperature.round()}°C',
                style: const TextStyle(color: kSub, fontSize: 13),
              ),
              const SizedBox(height: 14),

              // ── 出会いの儀式 ──
              // 押し続けさせない。待っていれば、鳥のほうから近づいてくる。
              if (g.visiting.isNotEmpty) ...[
                FilledButton.icon(
                  // チュートリアルの「そっと見守る」段で、ここだけ明るく残す。
                  key: _watchKey,
                  onPressed: _ritual == null
                      ? _listen
                      : () => _stopListening(RitualStop.userStopped),
                  icon: Icon(
                    _ritual == null ? Icons.hearing : Icons.stop_rounded,
                    size: 26,
                  ),
                  label: Text(_ritual == null ? t('Watch quietly') : t('Enough')),
                ),
                // 眺めるのはいつでもできる。**記録にならない**時だけ、静かに断る。
                if (!g.ritualCounts)
                  Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      t("🌙 You've listened closely enough for today. "
                      'When a new bird comes, you can go and meet it again.'),
                      style: TextStyle(fontSize: 12, height: 1.4, color: kSub),
                    ),
                  ),
                // 今日の庭ポストカード(issue #53)。共有は任意。静かな文字ボタン1つだけ。
                // 引っ越しコードの共有アイコン(右上)とは別の絵・別の名前・別の場所。
                // 図鑑に何種か載ってから(初日は出さない。2026-12-31)。
                if (showsLaterExtras(g) && postcardBirds(g).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: TextButton.icon(
                      key: const ValueKey('postcard_entry'),
                      onPressed: () => showPostcardSheet(context, g, onChanged: _save),
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: Text(L10n.lang.value == Lang.ja
                          ? '今日の庭をポストカードに'
                          : "Make today's garden a postcard"),
                    ),
                  ),
              ],
              const SizedBox(height: 20),

              // ── きょうの一羽(戦略 統合版 P1)──
              // 1日1問の鳴き声の当てっこ。案内の途中は出さない。
              if (!g.tutorialRunning) ...[
                // きょうの一羽は2日目から(初日は、まだ来ていない鳥の声が先に出てしまう。2026-12-31)。
                if (!g.isFirstDay()) ...[
                  DailyBirdCard(g, onChanged: () async {
                    await _save();
                    if (mounted) setState(() {});
                  }),
                  const SizedBox(height: 12),
                ],
                // 朝の目覚まし・夜の寝落ちへの、いつもそこにある入口(issue #55)。
                RitualDoor(
                    g: g,
                    onOpenAlarm: widget.onOpenAlarm,
                    onOpenRadio: widget.onOpenRadio),
                // 先週の庭のお手紙(issue #61)。記録がある週だけ。赤い印・未読は無い。
                WeekLetterDoor(g: g, onChanged: () => setState(() {})),
                // 庭の歩み・つながりの庭へ1タップ(#126)。記録があるときだけ。
                GardenRecordLinks(g: g),
                const SizedBox(height: 20),
              ],

              // ── ② 留守のあいだの出来事 ──
              // **ここには出さない。ポップアップにだけ出す**(CEO 2026-08-16
              // 「ガーデンの lost left とかはポップにだけあればいい」)。
              // 庭に常設すると、痩せたことをずっと突きつけることになる。

              // ── ③ 土地 ──
              _Label(t('Your land')),
              Wrap(
                key: _landKey,
                spacing: 10,
                children: [
                  for (final id in g.data.biomes.keys)
                    ChoiceChip(
                      label: Text(
                        nameOf(g.data.biomes[id], id, enKey: 'name_en'),
                      ),
                      selected: g.biomeId == id,
                      onSelected: (_) async {
                        final firstPick = g.tutorialStep == 0;
                        setState(() {
                          g.setBiome(id);
                          // 案内中は、土地を選んだ時点で次へ(「次へ」は出さない)。
                          if (g.tutorialStep == 0) {
                            g.tutorialStep = core.advanceTutorialStep(0);
                            // 案内から始めた日(初日に出すものを絞るため)。
                            g.startedDay ??= dayKeyOf(DateTime.now());
                          }
                        });
                        await _save();
                        // **最初の60秒で軸を聴かせる**(2026-11-13)。土地を選んだ
                        // 直後に、その土地の代表の鳥が3秒鳴く。試聴なので
                        // 図鑑にも慣れにも数えない。
                        if (firstPick) {
                          final sig = kSignatureBird[id];
                          if (sig != null) playPreview(sig, seconds: 3);
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 20),

              // ── ④ 植える ──
              // 一覧を出しっぱなしにしない。**植えたものだけ**を見せ、
              // 足すときにだけ選ぶ画面を開く(CEO 2026-08-15「ダラダラしている」)。
              Row(
                children: [
                  Expanded(
                    child: _Label('${t('Planted')}  ${g.planted.length}/${g.maxPlants}'),
                  ),
                  if (g.planted.length < g.maxPlants)
                    TextButton.icon(
                      key: _plantKey,
                      onPressed: () => _openPlantPicker(g),
                      icon: const Icon(Icons.add, size: 20),
                      label: Text(t('Add')),
                    ),
                ],
              ),
              if (g.planted.isEmpty)
                Text(
                  t('Nothing planted yet.'),
                  style: TextStyle(color: kSub, fontSize: 14),
                )
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final p in g.planted)
                      InputChip(
                        avatar: Text(
                          (g.data.plants[p]?['icon'] as String?) ?? '🌱',
                        ),
                        label: Text(_name(g.data.plants, p)),
                        onDeleted: () async {
                          setState(() => g.remove(p));
                          await _save();
                        },
                      ),
                  ],
                ),

              // ── 庭のかざり(issue #67)。たねで迎える**見た目だけ**のもの。鳥の来かたは変えない ──
              // 図鑑に何種か載ってから(初日は出さない。2026-12-31)。
              if (showsLaterExtras(g)) ...[
                const SizedBox(height: 14),
                _decorRow(g),
              ],

              // ── 餌台は画面から外した(2026-11-17 シンプル化)──
              // 開放型/かご型の駆け引き(リス → タカ → 臆病な鳥が来にくい)は
              // 正しく作られているが、「植える → 鳥が来る → 本物の声」の一本を
              // 見えにくくしていた。仕組み(`feeder_chain`)は core に残してある。
              // 湧いている虫。鳥が来る理由そのものなので、庭にも出す。
              // **種名は出さず、アイコン数個で「虫がいる」だけ**(CEO 2026-11-29
              // 「虫は区別いらない、出すとしても数種類のアイコン程度」)。
              // 食物網の計算(`engine.dart`)と食物網の画面はそのまま。
              if (web.insects.isNotEmpty) ...[
                const SizedBox(height: 20),
                _Label(t('Insects')),
                GardenInsects(web.insects.length),
              ],

              // ── 今日の道具(広告リワード)も、いまは出さない(2026-11-17)──
              // 選択肢を減らして軸を見せるため。`_todayTool` は残してあり、
              // 戻すときはここで呼べばよい。
              // ホーム下部の静かなバナー1枚。ラジオが鳴っている間は出ない(原則3)。
              const SizedBox(height: 16),
              Center(
                child: ValueListenableBuilder<bool>(
                  valueListenable: radioIsPlaying,
                  builder: (_, playing, _) =>
                      ads.QuietBanner(radioPlaying: playing),
                ),
              ),
              ].map(_pad),
            ],
          ),

          // ── チュートリアルの覆い。次に触るものだけ明るい ──
          // **見守っているあいだは出さない**(鳥が近づくのを、暗い幕ごしでなく見てもらう)。
          // 終われば最後の段が出る。会えた板・名前の問いは、その上に重なる。
          if (g.tutorialRunning && _ritual == null) _tutorial(g, web),
        ],
      ),
    );
  }

  /// 情景の下の一覧は、今までどおり左右 20px の余白(情景だけ幅いっぱい)。
  static Widget _pad(Widget w) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: w);

  /// 今日の道具。**押さなくても何も損しない**ことが見て分かる置き方にする。
  ///
  ///  - 効いている間 → 何が効いていて、あと何時間かだけ出す(ボタンは出さない)
  ///  - 今日もう受け取った → 静かに「また明日」
  ///  - 候補が無い(餌台が無い等) → `itemUnavailableReason` の事実だけ出す
  // ignore: unused_element
  Widget _todayTool(Garden g) {
    final ja = L10n.lang.value == Lang.ja;
    const sub = TextStyle(fontSize: 13, height: 1.4, color: kSub);
    final active = core.itemIsActive(g.itemPlacement);
    if (active) {
      final id = g.itemPlacement!.itemId;
      final hours = core.itemHoursRemaining(g.itemPlacement).ceil();
      final name = t(core.kItemNames[id]!);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(core.kGardenItems[id]!.emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ja ? itemLeftJa(name, hours) : '$name — ${hours}h left',
                    style: sub),
                // 何が効いているのかを、効いているあいだ見えるようにする。
                if (ads.kItemEffects[id] != null)
                  Text(t(ads.kItemEffects[id]!),
                      style: sub.copyWith(fontSize: 12)),
              ],
            ),
          ),
        ],
      );
    }

    if (ads.hasClaimedToday(g.lastItemClaimDay)) {
      return Text(t("Today's tool is used up. Another one tomorrow."),
          style: sub);
    }

    final pool = ads.offeredItems(g.biomeId, g.data.birds, g.feeders);
    if (pool.isEmpty) {
      // 何が足りないかを事実として言う。責める言い方にしない(原則2)。
      final it = core.kGardenItems['feeder']!;
      return Text(
        ja
            ? itemUnavailableJa('feeder', it.emoji, t(core.kItemNames['feeder']!))
            : core.itemUnavailableReason('feeder', g.biomeId, g.data.birds),
        style: sub,
      );
    }

    // 押す前に「何が起きるか」と「押さなくても損しない」を言っておく(原則1)。
    // 候補は**いまこの庭で選べるものだけ**見せる — 届かないものを並べない。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          icon: const Text('🎁'),
          label: Text(t('A tool for today')),
          onPressed: _busy ? null : () => _claimTool(g),
        ),
        const SizedBox(height: 8),
        Text(
          t('Watch a short ad and one tool is set out in your garden for 6 hours. '
              'Once a day. Skipping it changes nothing — '
              'the voices, the radio and your guide stay just the same.'),
          style: sub.copyWith(fontSize: 12),
        ),
        if (pool.length > 1) ...[
          const SizedBox(height: 6),
          Text(t('One of these, picked at random:'),
              style: sub.copyWith(fontSize: 12)),
        ],
        for (final id in pool)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${core.kGardenItems[id]!.emoji} ${t(core.kItemNames[id]!)} — '
              '${t(ads.kItemEffects[id] ?? '')}',
              style: sub.copyWith(fontSize: 12),
            ),
          ),
      ],
    );
  }

  /// リワード動画を見せ、**報酬が確定したときだけ**1つ置く。
  ///
  /// 失敗しても何も奪わない。押した回数も数えない(原則2)。
  Future<void> _claimTool(Garden g) async {
    setState(() => _busy = true);
    final r = await ads.showRewardedAd();
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != ads.AdResult.success) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(t('No tool this time. It will be here tomorrow too.')),
      ));
      return;
    }
    // 選ばせない = 候補からランダムに1つ(CEO確定仕様 2026-07-09)。
    final id = ads.pickItem(g.biomeId, g.data.birds, g.feeders, rng: _rng);
    if (id == null) return;
    setState(() {
      g.itemPlacement = core.placeItem(id);
      g.lastItemClaimDay = ads.todayKey();
    });
    await _save();
    if (!mounted) return;
    final emoji = core.kGardenItems[id]!.emoji;
    final name = t(core.kItemNames[id]!);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(L10n.lang.value == Lang.ja
          ? itemPlacedJa(emoji, name)
          : '$emoji $name — for the next 6 hours.'),
    ));
  }

  /// いまの段の覆い。段によって、明るく残すものが変わる。
  ///
  /// 2026-12-31 作り直し(CEO「チュートリアルの充実とシンプル化」)。
  /// 土地 → 2つ植える(最初の1羽がその場で来る、#49)→ **その鳥にそっと会う** → あとは待つだけ。
  /// 1段=1つのこと。読むだけの段(前の「虫が来ました」)は外した。
  Widget _tutorial(Garden g, core.FoodWeb web) {
    final step = g.tutorialStep;
    final hasVisitor = g.visiting.isNotEmpty;
    final content = core.tutorialStepContent(
      step,
      planted: g.planted.length,
      hasVisitor: hasVisitor,
    );

    // 明るく残すもの。**土地・植える・見守るは、実際に触るまで進めない**ので、
    // そこだけ穴を開けて指を通す。
    final target = switch (step) {
      0 => _landKey,
      1 => _plantKey,
      2 => hasVisitor ? _watchKey : null,
      _ => null,
    };

    Future<void> finish() async {
      setState(() => g.tutorialStep = core.kTutorialSteps);
      await _save();
    }

    // ── 最後の段(庭に鳥がいない段2も、ここに来る。行き止まりにしない)──
    // ボタンは「はじめる」1つだけ。目覚ましは、庭の「朝・夜の入口」(#55)からいつでも行ける
    // (2026-12-31 初日を絞る。前は最後の段で目覚ましを勧めていた)。
    if (content.nextLabel != null) {
      return TutorialOverlay(
        title: content.title,
        body: content.body,
        nextLabel: content.nextLabel,
        onNext: finish,
      );
    }

    // 「植える」の段だけ、いま鳴っている試聴が誰の録音かを添える。
    // ⚠️ **先に訳してから**つなげる。つないだ文は辞書に無いので、後で訳すと
    // 英語のまま出ていた(2.0.8〜2.0.9 で、日本語の人に植える段の本文が英語だった。
    // 2026-11-19 実機で発覚)。
    var body = t(content.body);
    if (step == 1 && g.planted.isEmpty) {
      final sig = kSignatureBird[g.biomeId];
      final line = sig == null ? null : creditLine(sig);
      if (line != null) {
        body = '$body\n\n${t("A bird of this land, singing.")} $line';
      }
    }
    return TutorialOverlay(
      targetKey: target,
      title: content.title,
      body: body,
    );
  }
}

/// 庭の虫のアイコン。**種を表さない**「虫」の印(チョウ・ハチ・甲虫)。
const List<String> kInsectIcons = ['🦋', '🐝', '🐞'];

/// 食物網の虫の数 → 庭に出すアイコン(最大3つ)。0匹なら空(何も出さない)。
/// 画面の外に出してあるのは、試験(ゼロ状態)から呼ぶため。
List<String> insectIconsFor(int insectCount) =>
    kInsectIcons.take(insectCount.clamp(0, kInsectIcons.length)).toList();

/// 庭の「虫がいる」。種名は出さない(押しても何も起きない。数えない)。
class GardenInsects extends StatelessWidget {
  /// 食物網にいる虫の数(`FoodWeb.insects.length`)。
  final int count;
  const GardenInsects(this.count, {super.key});

  @override
  Widget build(BuildContext context) {
    final icons = insectIconsFor(count);
    if (icons.isEmpty) return const SizedBox.shrink();
    return Semantics(
      label: t('Insects have come to your garden.'),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final i in icons)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(i, style: const TextStyle(fontSize: 22)),
            ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        color: kSub,
      ),
    ),
  );
}

/// 庭の情景に出す絵: この土地の絵に、植えた物を植える場所どおりに重ねたもの(CEO 2026-12-13
/// 「植える植物わどこだ」。`planted_scene.dart`)。土地の絵がまだ無ければ null(絵の無い箱)。
/// 目録が無い・何も植えていなければ、土地の絵そのもの。
/// 植える場所はここで植えたものに合わせる([Garden.syncPlantSpots]。覚えている場所は動かさない)。
/// 画面の外に出してあるのは、試験から呼ぶため。
GardenSceneData? gardenSceneFor(Garden g) {
  final base = GardenSceneData.cached(g.sceneName ?? '');
  if (base == null) return null;
  return plantedScene(base, PlantCatalog.cached(g.biomeId), g.syncPlantSpots());
}

/// 初日のあとに出すもの(ポストカード・かざりとたね)を、もう出してよいか。
/// **図鑑に [kLaterExtrasSpecies] 種載ってから**。案内の途中・初日は出さない(2026-12-31 初日を絞る)。
/// 案内から始めていない人(前の版から使っている人・引っ越してきた人。[Garden.startedDay] が null)は、
/// 今までどおり出る(買ったかざりの出し入れが見えなくならないように)。
bool showsLaterExtras(Garden g) =>
    !g.tutorialRunning &&
    !g.isFirstDay() &&
    (g.startedDay == null || g.discovered.length >= kLaterExtrasSpecies);

/// [showsLaterExtras] の種数。
const int kLaterExtrasSpecies = 3;

/// おかえりのときの一言。優先順に1つだけ(説明戦略 2026-11-08 / 毎日続く仕組み D4)。
/// 画面の外に出してあるのは、試験から呼ぶため。
String? welcomeHintFor(Garden g, AwayReport r) {
  if (r.arrivals.isNotEmpty && g.takeHint('first_arrival')) {
    return t('👂 Watch quietly, and they may come right up to you.');
  }
  if (core.gardenFamiliarityLevel(g.openDays) >= 1 &&
      g.takeHint('familiar_lv1')) {
    return t('🌿 Your garden is settling in. Rare birds come a little more often now.');
  }
  // ── 積み上がりを見せる(毎日続く仕組み D4、CEO 2026-11-19)──
  // 段が上がった瞬間・節目に届いた瞬間に、一度だけ。**合計なので休んでも減らない。**
  final lv = core.gardenFamiliarityLevel(g.openDays);
  if (lv >= 2 && g.takeHint('familiar_lv$lv')) {
    return familiarLevelLine(lv);
  }
  for (final b in g.visiting) {
    final tier = core.badgeForDays(g.birdDays[b]);
    if (tier != null && g.takeHint('badge_${b}_${tier.threshold}')) {
      return badgeMomentLine(g.labelFor(b), tier.threshold, tier.icon);
    }
  }
  if (g.staleVisits >= 5 && g.takeHint('plant_variety')) {
    return t('🌱 Plant something different, and different birds will come. '
        'See "Who eats what" in the Guide.');
  }
  return null;
}
