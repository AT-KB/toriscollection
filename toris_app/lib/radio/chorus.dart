/// ラジオの「合唱の見せ方」(issue #67)。**音は変えない**(鳥3種・環境音7の本数は背骨。`radio_engine.dart` の `kMaxBirds`)。
/// 画面に、いま鳴っている声の重なりと、この土地で会った鳥の数(=聴ける声がどれだけ育ったか)を出すだけ。
///
/// 数字は全部**もとからある事実**: 会った数は `observedInBiome`、羽数は `flockSize`(同じ鳥に会うほど育つ・種ごとの上限あり)。
/// 新しい解放条件や、足していない声を言わない(原則4)。
library;

class ChorusInfo {
  /// この土地で会った鳥の種数 / この土地にいる鳥の種数。
  final int met, total;

  /// いま鳴いている種数と、重なっている声の羽数の合計(群れ込み)。
  final int species, voices;
  const ChorusInfo(this.met, this.total, this.species, this.voices);

  /// 会った鳥がいて、鳴いている声があるときだけ出す(空のときは既存の案内のまま)。
  bool get show => met > 0 && species > 0;

  /// 声が重なっているか(どれかの鳥が2羽以上で鳴いている)。
  bool get layered => voices > species;
}

/// [flocks] は、いま鳴いている鳥ごとの羽数(`BirdVoice.flock`)。
ChorusInfo chorusInfo({required int met, required int total, required List<int> flocks}) {
  final f = [for (final n in flocks) n < 1 ? 1 : n];
  return ChorusInfo(met < 0 ? 0 : met, total < met ? met : total, f.length,
      f.fold<int>(0, (a, b) => a + b));
}
