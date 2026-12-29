// 分母(○/○)と達成率(%)を出さない(issue #142)。会った種数だけを台帳として見せる。
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/long_record.dart';
import 'package:toris_app/garden/season_sets.dart';
import 'package:toris_app/i18n.dart';

void main() {
  for (final lang in [Lang.ja, Lang.en]) {
    test('是正した文言に分母・%・残り数が無く、種数は出る ($lang)', () {
      L10n.lang.value = lang;
      final lines = [
        chorusText(7, 3, 5),
        guideCountText(7),
        divBuilding(7),
        capThen(7, 40),
        capNow(7, 40),
        setCount(7),
      ];
      for (final l in lines) {
        expect(l, isNot(contains('%')), reason: l);
        expect(l, isNot(contains('/')), reason: l);
        expect(l, isNot(contains(' of ')), reason: l);
        expect(l, isNot(contains('あと')), reason: l);
        expect(l, contains('7'), reason: '会った種数は出る: $l');
      }
      L10n.lang.value = Lang.ja;
    });
  }

  test('保存形式は変えない: 封をした庭の記録は m/v/d のまま(旧セーブと同じ)', () {
    expect(const CapsuleSnap(7, 40, 33).toJson(), {'m': 7, 'v': 40, 'd': 33});
  });
}
