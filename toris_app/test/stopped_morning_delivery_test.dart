/// issue #209: アプリが閉じていて通知から止めた朝にも、朝露と3択を届ける。
///
/// 守ること: 止めた記録に今日がある朝だけ / 過去の日はさかのぼらない / 二重に渡さない・出さない /
/// 鳴いた鳥が無いので「今朝の1枚」は作らない / 失敗しても例外を出さない / 旧セーブは変えない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/alarm/morning_card.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/seeds.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

final _now = DateTime(2027, 1, 3, 9, 0);

Future<void> _open(WidgetTester tester, List<String> days, Garden? g,
    List<bool> out) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => ElevatedButton(
        onPressed: () async => out.add(await showMorningFromStopRecord(ctx,
            stoppedDays: days, now: _now, garden: g)),
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('stoppedTodayIn: 今日が入っているときだけ true', () {
    expect(stoppedTodayIn(['2027-01-03'], _now), isTrue);
    expect(stoppedTodayIn(['2027-01-02'], _now), isFalse);
    expect(stoppedTodayIn(const [], _now), isFalse);
  });

  testWidgets('今日止めた記録あり: 朝露1つ+3択が出る・鳥の1枚は出ない', (tester) async {
    final g = Garden(_real(), biomeId: 'kyoto')..settleFeeders();
    final before = g.pocket.balance;
    final out = <bool>[];
    await _open(tester, ['2027-01-03'], g, out);
    expect(out, [true]);
    expect(g.pocket.balance, before + kSeedMorning);
    expect(find.byKey(const ValueKey('morning_seed_line')), findsOneWidget);
    expect(find.text(t('Your morning callers')), findsNothing);
    expect(
        find.byWidgetPredicate((w) =>
            w.key is ValueKey &&
            '${(w.key as ValueKey).value}'.startsWith('morning_pick_')),
        findsWidgets);
  });

  testWidgets('同じ朝に2回呼んでも、二重に渡さず二重に出さない', (tester) async {
    final g = Garden(_real(), biomeId: 'kyoto')..settleFeeders();
    final out = <bool>[];
    await _open(tester, ['2027-01-03'], g, out);
    final after = g.pocket.balance;
    await tester.tap(find.text(t('Close')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(out, [true, false]);
    expect(g.pocket.balance, after);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('アプリ内で今朝の朝露を渡し済みなら、何も出さない', (tester) async {
    final g = Garden(_real(), biomeId: 'kyoto')..settleFeeders();
    g.pocket.grantMorning(_now);
    final b = g.pocket.balance;
    final out = <bool>[];
    await _open(tester, ['2027-01-03'], g, out);
    expect(out, [false]);
    expect(g.pocket.balance, b);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('過去の日だけ・記録なし・庭なしなら、渡さない(さかのぼらない)', (tester) async {
    final g = Garden(_real(), biomeId: 'kyoto')..settleFeeders();
    final b = g.pocket.balance;
    final out = <bool>[];
    await _open(tester, ['2027-01-01', '2027-01-02'], g, out);
    await _open(tester, const [], g, out);
    await _open(tester, ['2027-01-03'], null, out);
    expect(out, [false, false, false]);
    expect(g.pocket.balance, b);
    expect(g.pocket.morningDay, isNull);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('保存が失敗しても例外を出さない(fail-open)', (tester) async {
    final out = <bool>[];
    final g = Garden(_real(), biomeId: 'kyoto')..settleFeeders();
    await _open(tester, ['2027-01-03', 'broken'], g, out);
    expect(tester.takeException(), isNull);
    expect(out, [true]);
  });
}
