/// 目覚ましの画面。設計の根拠は
/// `toris_collection/docs/team/proposals/2026-08-11_目覚まし設計_研究に基づく仕様.md`。
///
/// 文言の鍵は i18n.py の出荷済みの英語。**日本語表示は `lib/i18n.dart` の辞書で出る**
/// (2026-10-19 に日本語切替が入った。以前この行は「英語のみ」だった)。
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../credits.dart';
import '../garden/garden_state.dart' show Garden;
import '../i18n.dart';
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import '../ui/lang_button.dart';
import '../radio/radio_engine.dart' show kAmbienceKeys, kAmbienceLabel;
import 'alarm.dart';
import 'morning_card.dart';
import 'reliability.dart';

class AlarmPage extends StatefulWidget {
  /// 近くで**出会った**鳥(儀式が成立した種)。
  /// 2羽目・3羽目はここから選ばれる。空でも構わない(既定の並びで埋まる)。
  final List<String> met;

  /// 同じタブのもう1画面との切り替え(`PairSwitch`)。見出しの下に出す。
  final PreferredSizeWidget? switcher;

  /// 庭の状態。あれば、止めた朝に「朝露のたね」と植栽3択が出る(issue #64)。無くても目覚ましはそのまま動く。
  final Garden? garden;

  /// 庭の状態が変わった(たね・植栽)。庭の表示を更新してもらう。
  final VoidCallback? onGardenChanged;
  const AlarmPage(
      {super.key,
      this.met = const [],
      this.switcher,
      this.garden,
      this.onGardenChanged});

  @override
  State<AlarmPage> createState() => _AlarmPageState();
}

/// 「鳥の声で止めた朝 ○回」の1行。0回以下は null(何も出さない)。
/// 「起きた朝」とは言わない。確かなのは止めるボタンを押したところまで。
String? stoppedMorningsLine(int n) =>
    n > 0 ? t('Mornings stopped with the birds: {n}').replaceAll('{n}', '$n') : null;

class _AlarmPageState extends State<AlarmPage> with WidgetsBindingObserver {
  TimeOfDay _time = const TimeOfDay(hour: 7, minute: 0);
  AlarmSetting? _current;
  bool _exactAllowed = true;
  bool _notifyAllowed = true;
  bool _batteryOk = true;

  /// 鳥の声で止めた朝の累計(issue #148)。0なら何も出さない。
  int _stoppedMornings = 0;

  /// 鳴っている最中かどうか。鳴っていれば画面のいちばん上に「止める」を出す。
  bool _ringing = false;
  Timer? _ringWatch;

  /// いま鳴いている鳥。ネイティブが実際に音を足したものだけが入る。
  List<String> _singing = const [];

  /// 今朝の1枚を、この鳴りで出したか。止めるボタンと見張りの両方が
  /// 止まったことに気づくので、二度出さないための印。鳴り始めで戻す。
  bool _morningShown = false;

  /// 選んでいる1羽目。
  late String _first = _choices.first.key;

  /// 鳥の前に流れる音。既定は lake(CEO 2026-09-22 に実機で選んだ音)。
  String _prelude = 'lake';

  /// 選べる鳥。**会えた鳥＋最初から居る3種**。
  List<({String key, String name})> get _choices {
    final list = selectableAlarmBirds(widget.met);
    return list.isEmpty ? [alarmBirds.first] : list;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    // 鳴り始めたら画面に「止める」を出す。通知を拒否していても止められるように。
    _ringWatch = Timer.periodic(const Duration(seconds: 2), (_) async {
      final r = await Alarm.isRinging();
      // 夜明けのコーラスは1羽から始まって増える。誰が鳴いたかを追う。
      final now = r ? await Alarm.ringingBirds() : const <String>[];
      if (!mounted) return;
      if (r != _ringing || !listEquals(now, _singing)) {
        // 鳴っていたのが止まった(通知から止めた等)。鳴いた鳥で今朝の1枚を出す。
        final stopped = _ringing && !r;
        final callers = _singing;
        if (r && !_ringing) _morningShown = false;
        setState(() {
          _ringing = r;
          _singing = now;
        });
        if (stopped) _showMorning(callers);
      }
    });
  }

  /// 今朝きてくれた鳥の1枚(CEO 2026-11-18)。実際に鳴いた鳥だけ。1回の鳴りで1回。
  void _showMorning(List<String> callers) {
    if (!mounted || _morningShown || callers.isEmpty) return;
    _morningShown = true;
    showMorningCard(context, callers,
        garden: widget.garden, onChanged: widget.onGardenChanged);
  }

  /// 前面に戻ったとき、閉じている間に通知から止めた朝があれば、朝露と3択を届ける(issue #209)。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _deliverStoppedMorning();
  }

  /// 止めた記録に今日があり、まだ今朝の報酬が出ていないときだけ。鳴っている間・カード表示済みは何もしない。
  Future<void> _deliverStoppedMorning() async {
    try {
      if (!mounted || _ringing || _morningShown) return;
      final stopped = await Alarm.stoppedMornings();
      if (!mounted || _ringing || _morningShown) return;
      final sb = await Alarm.stoppedBirds();
      if (!mounted || _ringing || _morningShown) return;
      final shown = await showMorningFromStopRecord(context,
          stoppedDays: stopped.days,
          birdsDay: sb.day,
          birds: sb.birds,
          garden: widget.garden,
          onChanged: widget.onGardenChanged);
      if (shown) _morningShown = true;
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ringWatch?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final s = await Alarm.get();
    final exact = await Alarm.canScheduleExact();
    final notify = await Alarm.hasNotificationPermission();
    final prelude = await Alarm.getPrelude();
    final battery = await Alarm.batteryUnrestricted();
    final stopped = await Alarm.stoppedMornings();
    if (!mounted) return;
    _deliverStoppedMorning();
    setState(() {
      _stoppedMornings = stopped.count;
      _batteryOk = battery;
      _prelude = prelude;
      _current = s;
      _exactAllowed = exact;
      _notifyAllowed = notify;
      if (s.enabled) {
        _time = TimeOfDay(hour: s.hour, minute: s.minute);
      }
    });
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t != null) setState(() => _time = t);
  }

  Future<void> _set() async {
    // 鳴っている最中に「止める」を出すには通知が要る。セットのタイミングで求める。
    if (!_notifyAllowed) {
      await Alarm.requestNotificationPermission();
    }
    final ok = await Alarm.set(_time.hour, _time.minute,
        first: _first, met: widget.met);
    if (!mounted) return;
    if (!ok) {
      // Android 12+ で「正確なアラーム」が未許可。設定画面へ案内する。
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(t('Permission needed for exact timing')),
          content: Text(
            t('Allow "Alarms & reminders" in Android settings. '
                'Without it, the time can drift while your phone sleeps.'),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('Not now'))),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(t('Open settings'))),
          ],
        ),
      );
      if (go == true) await Alarm.openExactAlarmSettings();
      await _refresh();
      return;
    }
    await _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('⏰ ${_time.format(context)}')),
    );
  }

  Future<void> _cancel() async {
    await Alarm.cancel();
    await _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t('Turned off'))));
  }

  @override
  Widget build(BuildContext context) {
    final s = _current;
    return Scaffold(
      appBar: AppBar(
          title: Text(t('Wake with the birds')),
          actions: const [LangButton()],
          bottom: widget.switcher),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // 鳴っている間だけ出る、大きくて迷いようのない停止ボタン。
          if (_ringing) ...[
            SizedBox(
              height: 64,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFB3261E)),
                onPressed: () async {
                  final callers = _singing;
                  await Alarm.stopRinging();
                  if (mounted) setState(() => _ringing = false);
                  _showMorning(callers);
                },
                icon: const Icon(Icons.stop_circle, size: 28),
                label: Text(t('Stop the birds'),
                    style: TextStyle(fontSize: 18)),
              ),
            ),
            const SizedBox(height: 20),
          ],

          // ── おはようコールの鳥たち ──
          // CEO 2026-08-19「アラーム中に、鳴いてる鳥は名前とアイコンが出る
          // (加わったタイミング以降で)とかにしてほしいな、おはようコールの
          // 鳥たちとして」。
          //
          // ⚠️ **出すのは、ネイティブが実際に音を足した鳥だけ**。
          // 予定を先に書くと、まだ鳴いていない鳥の名前が出る(原則4)。
          // 1羽目から始まって、5分かけて2羽目・3羽目が増えていく。
          if (_ringing && _singing.isNotEmpty) ...[
            Text(t('Your morning callers'),
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: kSub)),
            const SizedBox(height: 8),
            for (final k in _singing)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  _BirdIcon(k),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SingingName(name: alarmBirdName(k), singing: true),
                          if (creditLine(k) != null)
                            Text(creditLine(k)!,
                                style: const TextStyle(
                                    fontSize: 11, color: kSub)),
                        ]),
                  ),
                ]),
              ),
            const SizedBox(height: 20),
          ],
          PageTitle(t('Starts almost too quiet to hear, then grows.')),
          // 朝の儀式の一言(issue #55)。庭に来てくれた鳥の声で起きる。急かさない。
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
                t('Mornings: wake to the callers from your garden. '
                    'Set it once, or not at all.'),
                style: const TextStyle(fontSize: 13, height: 1.5, color: kSub)),
          ),

          // 鳥の声で止めた朝の累計(issue #148)。0回は出さない。累計だけ。
          if (stoppedMorningsLine(_stoppedMornings) != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(stoppedMorningsLine(_stoppedMornings)!,
                  style:
                      const TextStyle(fontSize: 13, height: 1.5, color: kSub)),
            ),

          // ── 時刻 ──
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18)),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: _pickTime,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 22),
                child: Center(
                  child: Text(_time.format(context),
                      style: const TextStyle(
                          fontSize: 46,
                          fontWeight: FontWeight.w600,
                          color: kInk)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // **設定は鳥の一覧より上に置く。** 選べる鳥が23種に増えたので、
          // 下に置くと23羽ぶんスクロールしないと押せなくなる(2026-08-19)。
          FilledButton.icon(
            onPressed: _set,
            icon: const Icon(Icons.alarm, size: 28),
            label: Text(t('Set')),
          ),
          const SizedBox(height: 10),
          if (s?.enabled == true)
            TextButton(onPressed: _cancel, child: Text(t('Turn off'))),
          const SizedBox(height: 12),

          // ── 1羽目を選ぶ ──
          // プルダウンにした(CEO 2026-08-19)。23行の一覧だと、下の設定まで
          // 遠く、選ぶだけで画面が埋まっていた。
          Text(t('First to sing'),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: kSub)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _first,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                items: [
                  for (final b in _choices)
                    DropdownMenuItem(
                      value: b.key,
                      child: Row(children: [
                        _BirdIcon(b.key),
                        const SizedBox(width: 12),
                        Flexible(
                            child: Text(speciesName(b.key, b.name),
                                overflow: TextOverflow.ellipsis)),
                      ]),
                    ),
                ],
                onChanged: (v) => setState(() => _first = v!),
              ),
            ),
          ),
          const SizedBox(height: 10),
          // 何が選べるのかを、事実として書く。
          Text(
            widget.met.isEmpty
                ? t('Meet birds up close in your garden, and they join this '
                    'list — and the chorus.')
                // 1羽のときに "the 1 birds" になっていた(2026-08-25 実機で発覚)。
                // 日本語は数え方が違うので、**文ごと差し替える**(英語の語順に
                // 寄せると不自然になる)。
                : (L10n.lang.value == Lang.ja
                    ? '庭で近くで出会った ${widget.met.length} 羽の中から、'
                        'もう2羽が加わります。'
                    : 'Two more join as it grows, drawn from the '
                        '${widget.met.length} '
                        '${widget.met.length == 1 ? "bird" : "birds"} '
                        'you have met up close.'),
            style: const TextStyle(fontSize: 13, height: 1.5, color: kSub),
          ),
          const SizedBox(height: 22),

          // ── 鳥の前に流れる音(2026-11-10。CEO「ラジオみたいに選べたら」)──
          Text(t('Before the birds'),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: kSub)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in [...kAmbienceKeys, 'none'])
              ChoiceChip(
                label: Text(k == 'none'
                    ? t('None')
                    : t(kAmbienceLabel[k] ?? k)),
                selected: _prelude == k,
                onSelected: (_) async {
                  setState(() => _prelude = k);
                  await Alarm.setPrelude(k);
                },
              ),
          ]),
          const SizedBox(height: 8),
          Text(
            _prelude == 'none'
                ? t('The birds start right at the set time.')
                : t('Plays softly for a minute before the birds join in.'),
            style: const TextStyle(fontSize: 13, height: 1.5, color: kSub),
          ),
          const SizedBox(height: 16),

          if (!_notifyAllowed)
            Card(
              color: const Color(0xFFFFF3E0),
              child: ListTile(
                leading: const Icon(Icons.notifications_off,
                    color: Colors.orange),
                title: Text(t('Notifications are off (optional)')),
                subtitle:
                    Text(t('Without them, stop the alarm from this screen')),
                trailing: TextButton(
                  onPressed: () async {
                    await Alarm.requestNotificationPermission();
                    await _refresh();
                  },
                  child: Text(t('Allow')),
                ),
              ),
            ),

          if (!_exactAllowed)
            Card(
              color: const Color(0xFFFFF3E0),
              child: ListTile(
                leading: const Icon(Icons.warning_amber, color: Colors.orange),
                title: Text(t('Exact timing is off (optional)')),
                subtitle: Text(t('It still rings, maybe a little off the set time')),
                trailing: TextButton(
                  onPressed: () async {
                    await Alarm.openExactAlarmSettings();
                    await _refresh();
                  },
                  child: Text(t('Settings')),
                ),
              ),
            ),


          // 鳴らない条件の点検(issue #73)。鳴らないかもしれない条件を、先に分かるように。採点はしない。
          _ReliabilityCard(
            issues: alarmIssues(
                exactAllowed: _exactAllowed,
                notifyAllowed: _notifyAllowed,
                batteryUnrestricted: _batteryOk),
            onBattery: () async {
              await Alarm.openBatterySettings();
              await _refresh();
            },
          ),


          // ── いまの設定(ネイティブが持っているものをそのまま出す)──
          Center(
            child: Text(
              s == null
                  ? '…'
                  : (s.enabled
                      ? '⏰ ${s.hhmm}${L10n.lang.value == Lang.ja ? " にセット" : ""}'
                      : t('Not set right now')),
              style: const TextStyle(color: Color(0xFF3F5C37)),
            ),
          ),
        ],
      ),
    );
  }
}

/// 鳥の姿。ドット絵があればそれ、無ければ `BirdMark`。
///
/// 目覚ましに選べる鳥(`alarmBirds` の23種)は、どれも絵がある。将来ここを増やしたときに、絵の無い種で
/// **Flutter のマスコットが出ないように**代役を通す(2026-08-15 の指摘)。
class _BirdIcon extends StatelessWidget {
  final String birdId;
  const _BirdIcon(this.birdId);

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 36,
        height: 36,
        child: Image.asset(
          'assets/sprites/$birdId.png',
          filterQuality: FilterQuality.none,
          errorBuilder: (_, _, _) =>
              const BirdMark(size: 30, color: Color(0xFF8A9A7B)),
        ),
      );
}

/// 鳴いている間だけ、名前が**ゆっくり息をする**。
///
/// CEO 2026-08-18「ラジオのような表現にしてほしい、鳴いてるトリの名前が
/// ピヨピヨする感じ」。ラジオの `_BirdRow` と同じ考えで、
/// **鳴っている鳥だけ**に色と動きを与える。
///
/// 動きはゆっくりにする(1.4秒で1往復)。速い点滅は急かす表示になり、
/// 交渉不能の原則1「受動的である」に反する。眠りから覚める画面でもある。
class _SingingName extends StatefulWidget {
  final String name;
  final bool singing;
  const _SingingName({required this.name, required this.singing});

  @override
  State<_SingingName> createState() => _SingingNameState();
}

class _SingingNameState extends State<_SingingName>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.singing) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_SingingName old) {
    super.didUpdateWidget(old);
    // 鳴き止んだら**必ず止める**。回りっぱなしにすると、鳴いていない鳥の
    // 名前が動き続けて表示が嘘になる。
    if (widget.singing && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.singing && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_c.value);
          return Row(children: [
            // ラジオと同じ点。鳴っている間だけ色がつく。
            AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              width: 9,
              height: 9,
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.singing
                    ? Color.lerp(const Color(0xFFBFD3B0), kGreen, t)
                    : const Color(0xFFDCE3D4),
              ),
            ),
            Flexible(
              child: Text(
                widget.name,
                style: TextStyle(
                  color: widget.singing
                      ? Color.lerp(kSub, kGreen, t)
                      : kInk,
                  fontWeight:
                      widget.singing ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
          ]);
        },
      );
}

/// 「鳴る準備はできているか」。問題が無ければ一行だけ、あれば条件ごとに。**叱らない**。
class _ReliabilityCard extends StatelessWidget {
  final List<AlarmIssue> issues;
  final VoidCallback onBattery;
  const _ReliabilityCard({required this.issues, required this.onBattery});

  @override
  Widget build(BuildContext context) {
    final ok = issues.isEmpty;
    return Card(
      key: const ValueKey('alarm_reliability'),
      elevation: 0,
      color: Colors.white,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: Icon(ok ? Icons.check_circle_outline : Icons.info_outline,
              color: ok ? const Color(0xFF3F5C37) : Colors.orange),
          title: Text(
              ok
                  ? (L10n.lang.value == Lang.ja ? '鳴る準備はできています' : 'Ready to ring')
                  : (L10n.lang.value == Lang.ja
                      ? '鳴らないかもしれない条件があります'
                      : 'Something may stop it ringing'),
              style: const TextStyle(fontWeight: FontWeight.w600, color: kInk)),
          children: [
            for (final i in issues)
              ListTile(
                key: ValueKey('alarm_issue_${i.name}'),
                dense: true,
                title: Text(issueTitle(i), style: const TextStyle(color: kInk)),
                subtitle: Text(issueBody(i), style: const TextStyle(color: kSub)),
                trailing: i == AlarmIssue.battery
                    ? TextButton(onPressed: onBattery, child: Text(t('Settings')))
                    : null,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(L10n.lang.value == Lang.ja ? '知っておくと安心' : 'Good to know',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600, color: kInk)),
                  const SizedBox(height: 4),
                  for (final n in reliabilityNotes())
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $n',
                          style: const TextStyle(fontSize: 12.5, height: 1.5, color: kSub)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
