/// 庭のラジオの画面。現行版(Streamlit)の `radio.py` が描いているものに当たる。
///
/// 日本語・英語の切替は `lib/i18n.dart`(2026-10-19〜)。文字は少なく、押すものは大きく(`ui/theme.dart`)。
/// 説明を足したくなったら、まず作りを疑う。
library;

import '../credits.dart';
import '../i18n.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../ui/theme.dart';
import '../ui/lang_button.dart';
import 'chorus.dart';
import 'radio_engine.dart';
import 'sleep_mode.dart';

class RadioPage extends StatefulWidget {
  /// 会った回数。よく会った鳥ほど主役に出やすく、近くで、厚く鳴く。
  final Map<String, int> observed;

  /// 庭の土地。ラジオの既定の土地になる(現行と同じ)。
  final String biomeId;

  /// 同じタブのもう1画面との切り替え(`PairSwitch`)。見出しの下に出す。
  final PreferredSizeWidget? switcher;

  /// 試験から、音を鳴らさない偽のエンジンに差し替える口。**本番は渡さない**(null なら本物)。
  @visibleForTesting
  final RadioEngine Function()? engineFactory;

  const RadioPage(
      {super.key,
      this.observed = const {},
      this.biomeId = 'charlotte',
      this.switcher,
      this.engineFactory});

  @override
  State<RadioPage> createState() => _RadioPageState();
}

class _RadioPageState extends State<RadioPage>
    with AutomaticKeepAliveClientMixin {
  late final RadioEngine _engine = widget.engineFactory?.call() ?? RadioEngine();
  Timer? _watch;

  @override
  bool get wantKeepAlive => true; // タブを移っても鳴らし続ける

  @override
  void initState() {
    super.initState();
    // 覚えていた環境音の設定を戻してから読み込む(順番を逆にすると、
    // 既定の「Wind だけ」で鳴り始めてから切り替わる)。
    _engine.restorePrefs().then((_) => _engine
            .load(observed: widget.observed, biomeId: widget.biomeId))
        .then((_) {
      if (mounted) setState(() {});
    });
    _watch = Timer.periodic(const Duration(seconds: 2), (_) {
      // 通知の「Stop」でも止められるように見張る(画面を見ていなくても止まる)
      _engine.pollStopRequest(() {
        if (mounted) setState(() {});
      });
      if (mounted) setState(() {});
    });
  }

  /// ⚠️ **庭は非同期に読み込まれる。** 最初の build では `observed` が空で、
  /// `initState` の `load` はその空を掴んだまま二度と読み直さなかった
  /// (2026-08-25 実機で発覚。Listen が一度も出ない)。
  /// 入ってきたら組み直す。
  @override
  void didUpdateWidget(RadioPage old) {
    super.didUpdateWidget(old);
    void done(void _) {
      if (mounted) setState(() {});
    }

    if (widget.biomeId != old.biomeId) {
      _engine.reload(widget.biomeId).then(done);
    } else {
      _engine.refreshObserved(widget.observed).then(done);
    }
  }

  @override
  void dispose() {
    _watch?.cancel();
    _engine.dispose();
    super.dispose();
  }

  /// 「この土地で会った鳥 n 種」と「いま k 種・j 羽で鳴いている」。会った鳥が居るときだけ。
  List<Widget> _chorus(RadioEngine e) {
    final c = chorusInfo(
        met: e.metInLand,
        total: e.birdsInLand,
        flocks: [for (final v in e.birds) v.flock]);
    if (!e.ready || !c.show) return const [];
    return [
      const SizedBox(height: 10),
      Text(chorusText(c.met, c.species, c.voices),
          key: const ValueKey('radio_chorus'),
          style: const TextStyle(fontSize: 14, height: 1.4, color: kInk)),
      Text(t('Meet the same bird again and again, and more voices join it.'),
          style: const TextStyle(fontSize: 12, height: 1.4, color: kSub)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final e = _engine;
    return Scaffold(
      appBar: AppBar(
          title: Text(t('Garden radio')),
          actions: const [LangButton()],
          bottom: widget.switcher),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          // ── どの土地のラジオを聴くか ──
          // 現行にもある(`radio.py` は選んだ土地の鳥だけを鳴らす)。
          // 既定は自分の庭の土地。別の土地の声も聴ける。
          SegmentedButton<String>(
            // ⚠️ const を外してある — 土地名が言語で変わるため。
            segments: [
              ButtonSegment(value: 'charlotte', label: Text(t('Charlotte'))),
              ButtonSegment(value: 'kyoto', label: Text(t('Kyoto'))),
            ],
            selected: {e.biomeId},
            onSelectionChanged: (v) async {
              await _engine.reload(v.first);
              if (mounted) setState(() {});
            },
          ),
          const SizedBox(height: 18),

          // ⚠️ ここに「今の庭(いま庭に居る鳥)」を置いてはいけない。
          // ラジオの顔ぶれは共起ネットワークからの抽選で、**庭に居る鳥とは無関係**。
          // 並べると「これから鳴く鳥」に読めてしまい、嘘になる
          // (CEO 2026-08-15「そこの Jay いたけど、ラジオにはいない」)。
          // 今の庭は庭のタブにある。

          // ── 主役: 鳴らす/止める ──
          //
          // **まだ誰にも会っていないうちは、鳥は鳴らない。** ラジオは会った鳥で
          // できている(`radio.py`「観察した鳥だけが鳴く」)。ただし
          // **環境音は鳥の声ではないので流せる**(CEO 2026-08-21「からの時は
          // 環境音だけ流すでいいよ、案内建てといて」)。原則3「癒しは無料」。
          if (e.ready && e.birds.isEmpty) ...[
            Text(
              L10n.lang.value == Lang.ja
                  // 庭の土地ではなく、いまラジオで選んでいる土地を言う(上の切り替えと同じ e.biomeId)。
                  ? radioEmptyJa(e.biomeId)
                  : 'Once you meet birds in '
                      '${e.biomeId == 'kyoto' ? 'Kyoto' : 'Charlotte'}, '
                      "you can hear their voices here.",
              style: const TextStyle(fontSize: 15, height: 1.4, color: kSub),
            ),
            const SizedBox(height: 14),
          ],
          FilledButton.icon(
            // 読み込みに失敗していたら、押すと**読み直す**(固まったままにしない)。
            onPressed: e.ready
                ? () => _engine.toggle(() => setState(() {}))
                : (e.error != null
                    ? () async {
                        await _engine.retry();
                        if (mounted) setState(() {});
                      }
                    : null),
            icon: Icon(
                e.running
                    ? Icons.stop_rounded
                    : (e.error != null && !e.ready
                        ? Icons.refresh_rounded
                        : Icons.play_arrow_rounded),
                size: 30),
            label: Text(e.running
                ? t('Stop')
                : (e.error != null && !e.ready ? t('Try again') : t('Listen'))),
          ),
          if (e.error != null) ...[
            const SizedBox(height: 8),
            // 例外の文字は出さない(デバッグ版だけ下に添える)。
            Text(
                t("The sound couldn't start. If the alarm is ringing, "
                    'stop it and try again.'),
                style: const TextStyle(fontSize: 13, height: 1.4, color: kSub)),
            if (kDebugMode)
              Text(e.error!,
                  style: const TextStyle(fontSize: 11, color: Colors.red)),
          ],
          // ── 音声の本数(デバッグ版だけ)──
          // **鳥3 + 環境音7 = 10 で張り付くのが正しい**(`radio_engine.dart`)。
          // 増え続けていたら、読み込みが二重に走って解放し損ねている。
          // 2026-09-22 の直しが効いているかを実機で目で見るための窓。
          if (kDebugMode && e.ready) ...[
            const SizedBox(height: 4),
            Text('voices ${e.voiceCount}',
                style: const TextStyle(fontSize: 11, color: kSub)),
          ],
          const SizedBox(height: 22),

          // ── いま鳴いている鳥 ──
          // 近さ(b1/b2/b3)と群れの数は、よく会うほど育つ。
          ...e.birds.map((v) => _BirdRow(v)),
          // 合唱の見せ方(issue #67)。音は変えない。会った鳥の数と、いま重なっている声の数。
          ..._chorus(e),

          // ── なぜこの顔ぶれか ──
          // **一行だけ。** ギルドごとの内訳は出さない — 鳥の名前は上に
          // 並んでいるので、繰り返すと文字が増えるだけだった
          // (CEO 2026-08-16「文字多くて読みにくい。もっと少なく、大きく」)。
          if (e.birds.isNotEmpty && e.lineupStory.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(t(e.lineupStory),
                style: const TextStyle(
                    fontSize: 16, height: 1.3, color: kInk)),
          ],
          const SizedBox(height: 26),

          // ── 鳥の音量 ──
          //
          // ## なぜ足したか(CEO 実機 2026-09-22)
          // 「鳥の声が全然聞こえない。音量メーターは BGM だけにかかってるよね?」
          // → **その通りだった。** 下の Slider は `ambVol` だけを動かしていて、
          // 鳥の音量は `kDepthGain` 固定で触る手段が無かった。
          //
          // **鳴っているものから並べる。** つまみは触らなくても成立する
          // (既定 0.80 × kBirdGainMax 1.6 = 現行比 +2.1dB。原則1「受動的」)。
          //
          // ⚠️ 会った鳥が0なら**セクションごと出さない**。鳴りようのない
          // ものの音量つまみを出すことになる(`showBirdVolume`)。
          if (showBirdVolume(e.birds)) ...[
            _SectionLabel(t('Birds')),
            Row(children: [
              const Icon(Icons.music_note_rounded, color: kSub),
              const SizedBox(width: 8),
              Text(t('Birds'), style: const TextStyle(fontSize: 14, color: kSub)),
              Expanded(
                child: Slider(
                  value: e.birdVol,
                  onChanged: (v) {
                    setState(() => e.birdVol = v);
                    e.applyBirdVolume();
                  },
                  // つまみは動かしている間ずっと呼ばれる。**離した時だけ**書く。
                  onChangeEnd: (_) => e.savePrefs(),
                ),
              ),
            ]),
            const SizedBox(height: 18),
          ],

          _SectionLabel(t('Ambience')),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final k in kAmbienceKeys)
                FilterChip(
                  label: Text(t(kAmbienceLabel[k] ?? k)),
                  selected: e.ambOn[k] == true,
                  onSelected: (on) {
                    setState(() => e.ambOn[k] = on);
                    e.applyAmbience();
                    e.savePrefs();  // 触ったら覚える
                  },
                ),
            ],
          ),
          // ⚠️ 行にはスピーカーのアイコンしか無く、**何にかかっている
          // メーターか画面から読めなかった**(CEO の疑問がそのまま画面の欠陥)。
          Row(children: [
            const Icon(Icons.volume_up_rounded, color: kSub),
            const SizedBox(width: 8),
            Text(t('Ambience'), style: const TextStyle(fontSize: 14, color: kSub)),
            Expanded(
              child: Slider(
                value: e.ambVol,
                onChanged: (v) {
                  setState(() => e.ambVol = v);
                  e.applyAmbience();
                },
                // つまみは動かしている間ずっと呼ばれる。**離した時だけ**書く。
                onChangeEnd: (_) => e.savePrefs(),
              ),
            ),
          ]),
          const SizedBox(height: 18),

          // ── 睡眠モード ──
          _SectionLabel(t('Sleep')),
          // 夜の儀式の一言(issue #55)。庭の声で眠り、時間が来たら静かに沈む。
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
                t('Nights: fall asleep to your garden. It fades out softly '
                    'when the time is up.'),
                style: const TextStyle(fontSize: 13, height: 1.5, color: kSub)),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final m in kSleepMinutes)
                ChoiceChip(
                  label: Text(L10n.lang.value == Lang.ja ? '$m 分' : '$m min'),
                  selected: false,
                  onSelected: e.ready
                      ? (_) => e.startSleep(m, () => setState(() {}))
                      : null,
                ),
              if (e.sleepEndsAt != null)
                ActionChip(
                  avatar: const Icon(Icons.close_rounded, size: 18),
                  label: Text(() {
                    final time =
                        TimeOfDay.fromDateTime(e.sleepEndsAt!).format(context);
                    return L10n.lang.value == Lang.ja
                        ? untilJa(time)
                        : 'Until $time';
                  }()),
                  onPressed: () => setState(() => e.cancelSleep()),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: kSub)),
      );
}

/// 1羽ぶんの行。鳴いている間だけ色がつく。
class _BirdRow extends StatelessWidget {
  final BirdVoice v;
  const _BirdRow(this.v);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: v.singing ? kGreen : const Color(0xFFDCE3D4),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(speciesName(v.bird.id, v.bird.english),
                style: const TextStyle(fontSize: 17, color: kInk)),
            // 誰の録音か。「本物」の証拠を、鳴っている行に(軸 2026-11-13)。
            if (creditLine(v.bird.id) != null)
              Text(creditLine(v.bird.id)!,
                  style: const TextStyle(fontSize: 11, color: kSub)),
          ]),
        ),
        // 群れが育っている鳥だけ羽数を出す(1羽のときは何も出さない)
        if (v.flock > 1)
          Text('×${v.flock}',
              style: const TextStyle(fontSize: 14, color: kSub)),
      ]),
    );
  }
}
