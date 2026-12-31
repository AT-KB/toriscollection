/// はじめての案内。`tutorial.py` の仕組みを引き継ぎ、**中身は作り直した**。
///
/// ## 現行との違い(意図して変えた)
/// 現行は「ポップアップでプレイをブロックしない・いつでもスキップできる」作りで、
/// その根拠として原則1(受動的である)がコードに書いてある。
/// **今回はそこを変える** — CEO 2026-08-16「ポップアップの通り踏まないと
/// ほか押せない、次進めないみたいな。チュートリアルモードが必要」。
///
/// 原則1との折り合い:
///  - **急かさない**は守る。タイマーも催促も無く、各段は1操作。
///    最後の段は「鳥はひとりでに来る。好きなときに戻ってきて」なので、
///    向きは原則1と同じ。
///  - **罰しない**も守る。途中でやめても失うものは無い。
///
/// 引き継いだ仕組み:
///  - `resolve_step` — **実際にやったら繰り上がる**(「次へ」で進めない)
///  - `advance_step` / `is_done`
///
/// 作り直したもの: 段の数(3 → 4)と文言。2026-11 に「虫が湧いた」を足したが、
/// 2026-12-31 に「そっと見守る」へ差し替えた(下の [kTutorialSteps])。
library;

/// 段の数。0=土地 / 1=植える / 2=そっと見守る / 3=あとは待つだけ。
///
/// 2026-12-31 作り直し(CEO「チュートリアルの充実とシンプル化…今の機能に合わせて」)。
/// 前の段2「虫が湧いた」(読むだけ)は外し、**来た鳥に会いに行く**「そっと見守る」にした。
/// 植えた直後に最初の1羽が来る(#49)ようになったのに、案内は会い方を教えず
/// 「鳥はゆっくり来ます」で終わっていた。虫→鳥の話は、植える段と最初の1羽の板が言う。
/// 段の数は 4 のまま(途中で止めた人の保存値 0〜3 がそのまま読める)。
const int kTutorialSteps = 4;

/// 「植える」段で植えてもらう数(CEO 2026-11-18 承認、機能の戦略 F1)。
///
/// 1本だけだと来られる鳥が少なく、初日に開いた人の約6割が空の庭を見て、
/// 2週間で4〜5種で頭打ちになる。2本なら初日の空の庭は約4割、7日目の図鑑は
/// 3.7種 → 6.0種(`toris_app/tool/sim_first_two_weeks_test.dart`)。
const int kTutorialPlants = 2;

/// 実際の進み具合を見て、必要なら段を繰り上げる。
///
/// **「次へ」ボタンでは進まない段がある** — 植える段は、実際に植えた
/// 時点で自動的に次へ行く(`tutorial.resolve_step` と同じ考え方)。
/// 「そっと見守る」の段は、画面が押された時点で [advanceTutorialStep] を呼ぶ。
int resolveTutorialStep(int step, {required bool hasPlanted}) {
  if (step == 1 && hasPlanted) return 2;
  return step;
}

/// 1つ進める。`kTutorialSteps` を超えたら丸める(= 終わり)。
int advanceTutorialStep(int step) =>
    step + 1 > kTutorialSteps ? kTutorialSteps : step + 1;

/// もう案内を終えたか。
bool tutorialIsDone(int step) => step >= kTutorialSteps;

/// 1段ぶんの案内。
class TutorialStep {
  final String title;
  final String body;

  /// ボタンの文字。**null なら、実際に操作するまで進めない**
  /// (土地を選ぶ / 植える / そっと見守る)。
  final String? nextLabel;
  const TutorialStep(this.title, this.body, {this.nextLabel});
}

/// 最後の段。**来た鳥がいない庭**の段2でも、これを出す(行き止まりにしない)。
const TutorialStep kTutorialLastStep = TutorialStep(
  'Birds come on their own',
  'Every few hours, someone may stop by. Come back any time.',
  nextLabel: 'Start',
);

/// その段の案内文。**短く。** 画面が狭いので、1段=2行までに収める。1段=1つのこと。
///
/// [planted] は植える段で「あと1つ」と言うのに使う(段の番号や進捗は出さない。原則1)。
/// [hasVisitor] は「そっと見守る」段で使う。庭に鳥がいないとき(植えたものと
/// つながる鳥がいない)は、会いに行けとは言わない — **嘘をつかない**(原則4)。
TutorialStep tutorialStepContent(int step,
    {int planted = 0, bool hasVisitor = true}) {
  switch (step.clamp(0, kTutorialSteps - 1)) {
    case 0:
      return const TutorialStep(
        'Choose your land',
        'Charlotte or Kyoto. You can change it any time.',
      );
    case 1:
      return planted >= 1
          ? const TutorialStep(
              'Plant one more',
              'Two plants bring more birds.',
            )
          : const TutorialStep(
              'Plant two things',
              'Plants bring insects. Insects bring birds.',
            );
    case 2:
      return hasVisitor
          ? const TutorialStep(
              'A bird came. Go and meet it',
              'Tap Watch quietly and wait. '
                  'If it feels safe, it comes close and sings.',
            )
          : kTutorialLastStep;
    default:
      return kTutorialLastStep;
  }
}
