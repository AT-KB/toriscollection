/// 庭のこよみ(issue #75)。図鑑から入る**見たい人だけの**ページ。
///
/// 庭の画面には出さない・通知しない・赤い印を付けない。記録は実際にあったことだけで、減らない。
/// 回数クラブは「届いた節目」だけを見せる(あと何回、は言わない)。多様性は満開で数字をやめる。
library;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../ui/theme.dart';
import 'attachment.dart' show dayKeyOf;
import 'garden_state.dart';
import 'connection_garden_page.dart';
import 'garden_walk_page.dart';
import 'record_doors.dart' show hasWalkRecord, hasConnectionRecord;
import 'letter_shelf.dart' show hasPastLetters;
import 'letter_shelf_page.dart' show LetterShelfDoor;
import 'long_record.dart';

/// 図鑑に置く入口(1行)。
class CalendarDoor extends StatelessWidget {
  final Garden g;
  final VoidCallback? onBack;
  const CalendarDoor({super.key, required this.g, this.onBack});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
    child: Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        key: const ValueKey('calendar_door'),
        dense: true,
        title: Text(
          calEntryTitle(),
          style: const TextStyle(fontWeight: FontWeight.w700, color: kInk),
        ),
        subtitle: Text(
          calEntrySub(),
          style: const TextStyle(color: kSub, fontSize: 12, height: 1.4),
        ),
        onTap: () async {
          await Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => LongRecordPage(g: g)));
          onBack?.call();
        },
      ),
    ),
  );
}

class LongRecordPage extends StatefulWidget {
  final Garden g;

  /// 試験で「今日」を差し替える窓。
  final DateTime? now;

  /// 止めた朝の日付を読む窓(試験で差し替える)。
  final StoppedDaysLoader? loadStoppedDays;
  const LongRecordPage(
      {super.key, required this.g, this.now, this.loadStoppedDays});

  @override
  State<LongRecordPage> createState() => _LongRecordPageState();
}

class _LongRecordPageState extends State<LongRecordPage> {
  Garden get g => widget.g;
  DateTime get _now => widget.now ?? DateTime.now();
  List<String> _stopped = const [];

  @override
  void initState() {
    super.initState();
    _loadStopped();
  }

  Future<void> _loadStopped() async {
    try {
      final d = await (widget.loadStoppedDays ?? loadStoppedDaysDefault)();
      if (mounted && d.isNotEmpty) setState(() => _stopped = d);
    } catch (_) {
      // 読めなければ節目の行も入口も出ないだけ。
    }
  }

  String _bird(String id) => nameOf(g.data.birds[id], id);
  String _plant(String id) =>
      '${g.data.plants[id]?['icon'] ?? '🌱'} ${nameOf(g.data.plants[id], id)}';

  Future<void> _save() async {
    setState(() {});
    await g.save();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(calTitle())),
    body: ListView(
      key: const ValueKey('long_record_list'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        // 入口は、中身があるときだけ(#124)。記録の無い庭に、空の画面へ着く入口を並べない。
        if (hasPastLetters(g, _now)) LetterShelfDoor(g: g, now: widget.now),
        if (hasWalkRecord(g, stoppedDays: _stopped))
          GardenWalkDoor(g: g, loadStoppedDays: widget.loadStoppedDays),
        if (hasConnectionRecord(g)) ConnectionGardenDoor(g: g),
        _note(calNote()),
        _head(calSongHead()),
        ..._calendar(),
        _head(divHead()),
        ..._diversity(),
        _head(clubHead()),
        _note(clubNote()),
        ..._clubs(),
        _head(capHead()),
        _note(capNote()),
        ..._capsules(),
      ],
    ),
  );

  Widget _head(String s) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Text(
      s,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w800,
        color: kInk,
      ),
    ),
  );

  Widget _note(String s) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      s,
      style: const TextStyle(fontSize: 12, height: 1.5, color: kSub),
    ),
  );

  Widget _line(String s, {Key? key}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Text(
      s,
      key: key,
      style: const TextStyle(fontSize: 13.5, height: 1.45, color: kInk),
    ),
  );

  // ── 初鳴き・初花 ──

  List<Widget> _calendar() {
    final r = g.longRec;
    final ys = r.years;
    if (ys.isEmpty) return [_note(calNothing())];
    final out = <Widget>[_note(calSongNote())];
    var bloomNoteShown = false;
    for (final y in ys) {
      out.add(
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 2),
          child: Text(
            calYear(y),
            key: ValueKey('cal_year_$y'),
            style: const TextStyle(fontWeight: FontWeight.w700, color: kInk),
          ),
        ),
      );
      final songs =
          (r.songFirst[y] ?? const <String, String>{}).entries.toList()
            ..sort((a, b) {
              final c = a.value.compareTo(b.value);
              return c != 0 ? c : a.key.compareTo(b.key);
            });
      for (final e in songs) {
        out.add(
          _line(
            '${calDay(e.value)}  ${_bird(e.key)}',
            key: ValueKey('cal_song_${y}_${e.key}'),
          ),
        );
      }
      final flowers = <(String, String)>[
        for (final e in (r.bloomFirst[y] ?? const <String, String>{}).entries)
          (e.value, calBloomLabel(_plant(e.key))),
        for (final e in (r.fruitFirst[y] ?? const <String, String>{}).entries)
          (e.value, calFruitLabel(_plant(e.key))),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      if (flowers.isNotEmpty && !bloomNoteShown) {
        bloomNoteShown = true;
        out.add(
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              calBloomHead(),
              style: const TextStyle(fontWeight: FontWeight.w700, color: kInk),
            ),
          ),
        );
        out.add(_note(calBloomNote()));
      }
      for (final f in flowers) {
        out.add(_line('${calDay(f.$1)}  ${f.$2}'));
      }
    }
    return out;
  }

  // ── 多様性 ──

  List<Widget> _diversity() {
    final d = diversityOf(g);
    final land = nameOf(g.data.biomes[g.biomeId], g.biomeId, enKey: 'name_en');
    final out = <Widget>[];
    if (d.fullBloom) {
      // 満開のあとは数字を見せない。
      out.add(_line(divFull(land), key: const ValueKey('div_full')));
      final day = g.longRec.fullBloom[g.biomeId];
      if (day != null) out.add(_note(divFullOn(day)));
    } else {
      out.add(
        _line(divBuilding(d.met), key: const ValueKey('div_line')),
      );
    }
    out.add(_note(divWhy()));
    return out;
  }

  // ── 回数クラブ ──

  List<Widget> _clubs() {
    final r = g.longRec;
    final out = <Widget>[];
    for (final n in r.gardenClubs) {
      out.add(
        _line(
          '🎟 ${clubGarden(n)}  ·  ${calDay(r.clubs[clubKey('*', n)]!)}',
          key: ValueKey('club_garden_$n'),
        ),
      );
    }
    final birds =
        [
          for (final b in r.visits.keys)
            if (r.topClub(b) != null) b,
        ]..sort((a, b) {
          final c = r.topClub(b)!.compareTo(r.topClub(a)!);
          return c != 0 ? c : a.compareTo(b);
        });
    for (final b in birds) {
      final n = r.topClub(b)!;
      out.add(
        _line(
          '🎟 ${clubSpecies(_bird(b), n)}  ·  ${calDay(r.clubs[clubKey(b, n)]!)}',
          key: ValueKey('club_bird_$b'),
        ),
      );
    }
    if (out.isEmpty) out.add(_note(calNothing()));
    return out;
  }

  // ── カプセル ──

  List<Widget> _capsules() {
    final today = dayKeyOf(_now);
    final out = <Widget>[];
    for (final c in g.longRec.capsules) {
      final ready = c.canOpen(today);
      out.add(
        Card(
          elevation: 0,
          color: Colors.white,
          child: ListTile(
            key: ValueKey('capsule_${c.id}'),
            leading: Text(
              c.openedDay != null ? '💌' : (ready ? '✉️' : '🔒'),
              style: const TextStyle(fontSize: 22),
            ),
            title: Text(
              c.openedDay != null
                  ? capOpenedOn(c.openedDay!)
                  : (ready ? capReady(c.openDay) : capSealed(c.openDay)),
              style: const TextStyle(fontWeight: FontWeight.w700, color: kInk),
            ),
            subtitle: Text(
              capSealedOn(c.sealedDay),
              style: const TextStyle(color: kSub, fontSize: 12),
            ),
            trailing: TextButton(
              key: ValueKey('capsule_discard_${c.id}'),
              onPressed: () => _discard(c),
              child: Text(capDiscard()),
            ),
            onTap: ready ? () => _openCapsule(c) : null,
          ),
        ),
      );
    }
    out.add(
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: const ValueKey('capsule_seal'),
          onPressed: _sealDialog,
          child: Text(capSealButton()),
        ),
      ),
    );
    return out;
  }

  Future<void> _openCapsule(Capsule c) async {
    final opened = g.longRec.open(c.id, dayKeyOf(_now));
    if (opened == null) return;
    await _save();
    if (!mounted) return;
    final now = g.capsuleSnapNow();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('capsule_opened'),
        title: Text(capSealedOn(opened.sealedDay)),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                opened.text,
                style: const TextStyle(height: 1.6, fontSize: 15),
              ),
              const SizedBox(height: 14),
              Text(
                capThen(
                  opened.snap.met,
                  opened.snap.visits,
                ),
                style: const TextStyle(fontSize: 12, color: kSub, height: 1.5),
              ),
              Text(
                capNow(now.met, now.visits),
                style: const TextStyle(fontSize: 12, color: kSub, height: 1.5),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(capClose()),
          ),
        ],
      ),
    );
  }

  Future<void> _discard(Capsule c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(capDiscardAsk()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(capCancel()),
          ),
          TextButton(
            key: const ValueKey('capsule_discard_yes'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(capDiscard()),
          ),
        ],
      ),
    );
    if (ok != true) return;
    g.longRec.discard(c.id);
    await _save();
  }

  Future<void> _sealDialog() async {
    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => _SealDialog(g: g, now: _now),
    );
    if (done == true) await _save();
  }
}

/// 封をする小窓。入力の部品は、この窓が持ち、窓が消えるときに片づける
/// (閉じる動きの途中で捨てると落ちる)。
class _SealDialog extends StatefulWidget {
  final Garden g;
  final DateTime now;
  const _SealDialog({required this.g, required this.now});

  @override
  State<_SealDialog> createState() => _SealDialogState();
}

class _SealDialogState extends State<_SealDialog> {
  final _ctl = TextEditingController();
  late DateTime _open;
  late final DateTime _today;
  String? _err;

  @override
  void initState() {
    super.initState();
    _today = DateTime(widget.now.year, widget.now.month, widget.now.day);
    _open = _today.add(const Duration(days: 30));
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(capSealButton()),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('capsule_text'),
          controller: _ctl,
          maxLines: 4,
          maxLength: kCapsuleTextMax,
          decoration: InputDecoration(hintText: capHint()),
        ),
        TextButton(
          key: const ValueKey('capsule_date'),
          onPressed: () async {
            final p = await showDatePicker(
              context: context,
              initialDate: _open,
              firstDate: _today.add(const Duration(days: 1)),
              lastDate: _today.add(const Duration(days: kCapsuleMaxDays)),
              helpText: capPickDate(),
            );
            if (p != null) setState(() => _open = p);
          },
          child: Text('${capPickDate()}: ${calDayFull(dayKeyOf(_open))}'),
        ),
        if (_err != null)
          Text(_err!, style: const TextStyle(color: kSub, fontSize: 12)),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: Text(capCancel()),
      ),
      TextButton(
        key: const ValueKey('capsule_seal_ok'),
        onPressed: () {
          final why = widget.g.longRec.seal(
            _ctl.text,
            widget.now,
            _open,
            widget.g.capsuleSnapNow(),
          );
          if (why == null) {
            Navigator.pop(context, true);
          } else {
            setState(() => _err = capErr(why));
          }
        },
        child: Text(capSealButton()),
      ),
    ],
  );
}
