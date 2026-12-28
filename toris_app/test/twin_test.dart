/// 寄り添いの相方(issue #122。同じ種の「常連さん+名前のない相方」)。
///
///  T1 出られるのは、段3以上・休む/羽づくろいの姿勢・横に並べる鳥(地面/枝)だけ。段2以下・幹/空中/水辺は出ない
///  T2 頻度: 1枠(1200秒)に最大1回・確率25%・開いている間は2回まで。枠をまたがない
///  T3 動き: 約40秒・各段に静止の間・近づく順(3→0ドット)・離れる順・常時跳ねない・最初と最後は見えない
///  T4 記録: 段3以上・日付が正しいときだけ・同じ種は1日1件・往復・古い台帳を壊さない・相方は何も書かない
///  T5 庭の歩み: 起きたことだけ。関係の断定・鳴いたという言葉・名前の付与が無い(日本語・英語)
///  T6 台帳に入らない: 相方は来訪者・常連さん・図鑑に数えられない(庭の見える鳥の数と台帳が変わらない)
///  T7 画面の上: 段3以上は起き、段2以下・動きを減らすでは起きない。起きても鳥の数(perch_*)は増えない
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/regulars.dart';
import 'package:toris_app/garden/scene_life.dart';
import 'package:toris_app/garden/tree_scene.dart';
import 'package:toris_app/i18n.dart';

import 'garden_scene_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('T1 出られるのは、休む/羽づくろいの姿勢で、枝・地面の鳥だけ', () {
    final perch = lifeParamsFor('x_perch', const {'wariness': 0.2}, bondTier: 5);
    var calm = 0, busy = 0;
    for (var t = 0.0; t < 2000; t += 0.5) {
      final c = twinCalmNow('x_perch', perch, t);
      c ? calm++ : busy++;
      if (c) {
        // 休む・羽づくろいの枠でだけ true(つつく・ホップ・歌う・見まわすの枠では false)
        expect(lifePose('x_perch', perch, t).dx.abs() <= 1, isTrue);
      }
    }
    expect(calm, greaterThan(0));
    expect(busy, greaterThan(0)); // いつでも出られるわけではない
    // 幹・空中・水辺は横に並べない
    for (final id in ['kogera', 'ruby_throated_hummingbird', 'aosagi']) {
      final p = lifeParamsFor(id, const {'wariness': 0.2}, bondTier: 5);
      for (var t = 0.0; t < 200; t += 0.5) {
        expect(twinCalmNow(id, p, t), isFalse, reason: id);
      }
    }
    expect(kTwinMinTier, 3);
    // 段2以下は台帳でも書けない(T4)。ここでは下限が寄り添いC と同じ3であることを固定する。
    expect(kTwinMinTier, kCompanionMinTier);
  });

  test('T2 頻度: 1枠に最大1回・約25%・枠をまたがない', () {
    var fired = 0;
    const n = 20000;
    for (var s = 0; s < n; s++) {
      if (twinSlotFires(s)) fired++;
      final st = twinStartIn(s);
      expect(st, greaterThanOrEqualTo(20));
      expect(st + kTwinLength, lessThan(kTwinSlot));
    }
    expect(fired / n, closeTo(kTwinChance, 0.02));
    expect(kTwinSlot, 1200.0); // 1時間に最大3回の枠。開いている間は kTwinMaxPerView まで
    expect(kTwinMaxPerView, 2);
    expect(kTwinSlot * 1 / kTwinChance, 4800); // 期待は約80分に1回
    // 寄り添いC(120秒枠・30%)よりずっと少ない
    expect(kTwinChance / kTwinSlot, lessThan(kCompanionChance / kCompanionSlot / 10));
  });

  test('T3 動き: 近づく→傾ける→往復→預ける→離れる。各段に静止。常時跳ねない', () {
    final frames = [for (var u = 0.0; u < kTwinLength; u += 0.125) twinPose(u)];
    expect(kTwinLength, inInclusiveRange(30, 60)); // 数十秒
    expect(twinPose(-0.1).visible, isFalse);
    expect(twinPose(kTwinLength).visible, isFalse);
    expect(twinPose(kTwinLength - 0.1).visible, isFalse); // 飛び立って見えなくなってから終わる
    // 近づく: 間隔が 3 → 2 → 1 → 0 の順(戻らない)で、0になったあとに頭を寄せる
    var last = kTwinGapDots;
    var reached = false;
    for (final f in frames.where((f) => f.visible).takeWhile((f) => f.mine.dx == 0)) {
      if (reached) break;
      expect(f.gap, lessThanOrEqualTo(last));
      last = f.gap;
      if (f.gap == 0) reached = true;
    }
    expect(reached, isTrue);
    expect(twinPose(kTwinNoteAt).gap, 0); // 記録は触れる距離になってから
    expect(twinPose(kTwinNoteAt).mine.dx, 1); // 頭を相手側へ寄せている
    // 往復: 相方と常連さんが交互に、1ドットだけ下げる(同時に下げない)
    for (var u = 19.0; u < 27; u += 0.125) {
      final f = twinPose(u);
      expect(f.mine.dy == 1 && f.twin.dy == 1, isFalse);
    }
    // 預ける: 常連さんだけが少し沈む
    expect(twinPose(31).mine.dy, 1);
    expect(twinPose(31).twin.dy, 0);
    // 離れる: 間隔が 0 → 3 の順
    expect(twinPose(34.5).gap, 0);
    expect(twinPose(37.5).gap, 3);
    // どの姿勢も1〜2ドット(跳ねる幅ではない)。着地・飛び立ちを除く
    for (final f in frames.where((f) => f.visible)) {
      expect(f.mine.dx.abs(), lessThanOrEqualTo(1));
      expect(f.mine.dy.abs(), lessThanOrEqualTo(1));
    }
    // 静止の間: 姿勢が同じ時間が長い(変化する刻みは全体の1割に満たない)
    var changes = 0;
    for (var i = 1; i < frames.length; i++) {
      final a = frames[i - 1], b = frames[i];
      if (a.mine != b.mine || a.twin != b.twin || a.gap != b.gap) changes++;
    }
    expect(changes / frames.length, lessThan(0.2));
    // 声は足さない: 姿勢の型に「鳴く」は無い(寄り添いC のようなくちばし上げの dy -1 を使わない)
    for (final f in frames.where((f) => f.visible)) {
      expect(f.mine.dy, isNot(-1));
    }
  });

  test('T4 記録: 段3以上・1日1件・往復・古い台帳を壊さない', () {
    final b = RegularBook();
    b.regs['a'] = Regular()..points = 25; // 段3以上
    b.regs['low'] = Regular()..points = 3;
    expect(b.tierOf('a'), greaterThanOrEqualTo(3));
    expect(b.noteTwin('a', '2026-12-28'), isTrue);
    expect(b.noteTwin('a', '2026-12-28'), isFalse); // 1日1件
    expect(b.noteTwin('a', '2026-12-29'), isTrue);
    expect(b.noteTwin('low', '2026-12-28'), isFalse); // 段が足りない
    expect(b.noteTwin('nobody', '2026-12-28'), isFalse); // 常連さんでない
    expect(b.noteTwin('a', 'bad'), isFalse); // 日付が壊れている
    expect(b.twins.length, 2);
    // 相方は何も書かれない: 台帳の常連さんの数・なかよし・羽根・節目は変わらない
    expect(b.regs.keys.toSet(), {'a', 'low'});
    final back = RegularBook.fromJsonString(b.toJsonString())!;
    expect(back.twins.map((t) => (t.day, t.id)).toList(), [('2026-12-28', 'a'), ('2026-12-29', 'a')]);
    expect(back.regs.keys.toSet(), {'a', 'low'});
    // 古い台帳(tw 無し)・壊れた行
    final old = RegularBook.fromJsonString(jsonEncode({'asked': [], 'regs': {}}))!;
    expect(old.twins, isEmpty);
    final bad = RegularBook.fromJsonString(jsonEncode({
      'asked': [],
      'regs': {},
      'tw': [
        ['2026-12-28', 'a'],
        ['x', 'a'],
        ['2026-12-28'],
        'oops',
        [1, 2],
      ],
    }))!;
    expect(bad.twins.length, 1);
  });

  test('T5 庭の歩み: 起きたことだけ。関係を断定せず、鳴いたとも書かず、名前も付けない', () {
    final src = File('lib/garden/garden_walk.dart').readAsStringSync();
    final i = src.indexOf('case WalkKind.twin:');
    final line = src
        .substring(i, src.indexOf('case WalkKind.bloom:'))
        .split('\n')
        .where((l) => !l.trim().startsWith('//')) // コメントではなく、出る文言だけ見る
        .join('\n');
    for (final w in ['夫婦', 'つがい', 'ペア', '恋人', 'パートナー', 'カップル', '鳴き', '歌', 'さえず']) {
      expect(line, isNot(contains(w)), reason: w);
    }
    for (final w in ['mate', 'couple', 'pair', 'partner', 'lover', 'sang', 'sing', 'call', 'chirp']) {
      expect(line.toLowerCase(), isNot(contains(w)), reason: w);
    }
    expect(line, contains('同じ種の鳥がもう1羽来て、並んで休んでいました'));
    expect(line, contains('rested side by side'));
    // 件数・連続日数・赤い印・期限は言わない
    for (final w in ['連続', '回目', '件', 'streak', 'times', 'badge']) {
      expect(line, isNot(contains(w)), reason: w);
    }
    expect(WalkKind.values.contains(WalkKind.twin), isTrue);
  });

  test('T6 台帳に入らない: 相方は来訪・登録・なかよし・節目・たねのコードから読まれない', () {
    // 相方の名前(twin / TwinRecord)を参照してよいのは、場面(tree_scene)・記録(regulars)・
    // 庭の歩み・庭ページの受け口・このコードだけ。来訪・図鑑・たね・称号の層は読まない。
    final allowed = {
      'tree_scene.dart',
      'scene_life.dart',
      'regulars.dart',
      'garden_walk.dart',
      'garden_page.dart',
    };
    final hit = <String>{};
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final s = f.readAsStringSync();
      if (RegExp(r'TwinRecord|noteTwin|\.twins\b|kTwin|twinPose|onTwin').hasMatch(s)) {
        hit.add(f.uri.pathSegments.last);
      }
    }
    expect(hit.difference(allowed), isEmpty, reason: '相方が許可外の層に出ている: $hit');
    // なかよし・節目・庭守り・たねの計算(regulars.dart の中)も、twins を読まない
    final reg = File('lib/garden/regulars.dart').readAsStringSync();
    final uses = RegExp(r'\btwins\b').allMatches(reg).length;
    // 宣言・isEmpty・noteTwin(2)・保存(3)・読み込み(1) だけ
    expect(uses, lessThanOrEqualTo(9));
    for (final fn in ['int tierOf', 'keeperPoints', 'addPoint', 'checkKeeper']) {
      final k = reg.indexOf(fn);
      if (k < 0) continue;
      final end = reg.indexOf('\n  }', k);
      expect(reg.substring(k, end < 0 ? reg.length : end), isNot(contains('twins')), reason: fn);
    }
    // toris_core(来訪・滞在・退去・登録の確率)は読まない
    for (final f in Directory('../toris_core').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      expect(f.readAsStringSync(), isNot(contains('Twin')), reason: f.path);
    }
  });

  Future<(List<String>, int, int)> run(WidgetTester tester,
      {required bool reduce, required Map<String, int> tiers, int seconds = 2300}) async {
    final s = sceneOf('kyoto');
    final got = <String>[];
    var maxTwin = 0, maxPerch = 0;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: Scaffold(
            body: SizedBox(
              width: 400,
              child: TreeScene(
                scene: s,
                birds: [
                  for (final id in tiers.keys)
                    PerchedBird(
                        id: id,
                        english: id,
                        depth: 'b1',
                        chibi: 'assets/sprites/chibi/$id.png',
                        dots: chibiSizes()[id],
                        data: const {'wariness': 0.2},
                        bondTier: tiers[id]!),
                ],
                onTwin: got.add,
              ),
            ),
          ),
        ),
      ),
    ));
    for (var i = 0; i < seconds * 8; i++) {
      await tester.pump(const Duration(milliseconds: 125));
      if (i % 8 == 0 || got.isNotEmpty) {
        final tw = find.byKey(const ValueKey('twin_bird')).evaluate().length;
        if (tw > maxTwin) maxTwin = tw;
        final pr = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('perch_') && !'${(w.key as ValueKey).value}'.startsWith('perch_img_') && !'${(w.key as ValueKey).value}'.startsWith('perch_flip_')).evaluate().length;
        if (pr > maxPerch) maxPerch = pr;
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    return (got, maxTwin, maxPerch);
  }

  testWidgets('T7 画面の上: 段3以上は起き、段2以下・動きを減らすでは起きない。鳥の数は増えない', (tester) async {
    final ids = landIds('kyoto').take(3).toList();
    final hi = await run(tester, reduce: false, tiers: {for (final id in ids) id: 5});
    expect(hi.$1, isNotEmpty); // 枠1(2215秒)で、並べる常連さんのそばに起きる
    expect(hi.$1.length, lessThanOrEqualTo(kTwinMaxPerView));
    expect(hi.$2, 1); // 相方は同時に1羽だけ
    expect(hi.$3, ids.length); // 来訪している鳥(perch_*)の数は相方で増えない
    final low = await run(tester, reduce: false, tiers: {for (final id in ids) id: 2});
    expect(low.$1, isEmpty); // 段2以下では出ない(相方も描かれない)
    expect(low.$2, 0);
    final still = await run(tester, reduce: true, tiers: {for (final id in ids) id: 5});
    expect(still.$1, isEmpty); // 動きを減らすでは起きない
    expect(still.$2, 0);
    L10n.lang.value = Lang.ja;
  }, timeout: const Timeout(Duration(minutes: 8)));
}
