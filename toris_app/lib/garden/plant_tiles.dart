/// 植物の「金銀風タイル」試作(issue #88。**issue #106 で案Aの中だけ既定オン**。戻す: `--dart-define=PLANT_TILES=false`。案A `SCENE_WINDOW=true` のときだけ効く)。
///
/// CEO 12/27「鳥はルビー・サファイア級(主役)。植物は金銀級(背景・類型化して簡易に)」。
/// 解像度の差は意図的で、鳥が主役に見えるための差。既存の4類型(広葉の高木・針葉・低木・草と穂)を土台に、
/// **12×14 の粗い格子・太い輪郭・4色(暗・中・明+幹)**で描く。今の 20×24 より半分ほど粗い。
///
/// - 絵は**この文書の中の文字の表**(オリジナル。既存ゲームの絵の模写はしない。金銀は粗さと簡略さの目安だけ)。
/// - 出す点は [DotCell] なので、季節(蕾・花・実・紅葉・冬。issue #71)はそのまま重なる。新しい絵素材は無い。
/// - 生態データ・来訪・止まり場所・影・大きさの枠は変えない(描く枠の中で、同じ高さに収まる)。
library;

import 'dart:ui' show Color;

import 'plant_forms.dart';

/// 開発用フラグ(案Aの中で既定オン)。案A(`SCENE_WINDOW=true`)のときだけ効く。案Bの庭の絵は1枚絵なので変わらない。
const bool kPlantTiles = bool.fromEnvironment('PLANT_TILES', defaultValue: true);

/// タイルの格子(列×行)。
const int kTileCols = 12;
const int kTileRows = 14;

/// 太い輪郭の色(葉の暗い緑より一段暗い。真っ黒にはしない=背景の水彩に馴染む)。
const Color kTileOutline = Color(0xFF2E4A38);

// 凡例: . 空 / O 輪郭 / d 暗 / m 中 / l 明 / t 幹 / h 穂・花の頭(差し色があればその色)。
// どの行も12文字・14行(試験が数える)。下の行が地面。
const Map<(PlantArchetype, PlantStage), List<String>> _kTiles = {
  // ---- 広葉の高木 ----
  (PlantArchetype.broadleaf, PlantStage.grown): [
    '...OOOOOO...',
    '..OllllmmO..',
    '.OllllmmmmO.',
    'OlllmmmmmmdO',
    'OllmmmmmmddO',
    'OlmmmmmmmddO',
    'OmmmmmmmdddO',
    '.OmmmmmdddO.',
    '..OdddddOO..',
    '...OOtOOO...',
    '.....tt.....',
    '.....tt.....',
    '.....tt.....',
    '....dttd....',
  ],
  (PlantArchetype.broadleaf, PlantStage.young): [
    '............',
    '............',
    '............',
    '............',
    '............',
    '....OOOO....',
    '...OllmmO...',
    '..OllmmmdO..',
    '..OmmmmddO..',
    '...OdddOO...',
    '....OtO.....',
    '.....tt.....',
    '.....tt.....',
    '....dttd....',
  ],
  // ---- 針葉の高木 ----
  (PlantArchetype.conifer, PlantStage.grown): [
    '.....OO.....',
    '....OllO....',
    '...OllmmO...',
    '....OllmO...',
    '...OllmmdO..',
    '..OllmmmddO.',
    '...OllmmdO..',
    '..OllmmmddO.',
    '.OllmmmmmddO',
    '.OOOOOttOOO.',
    '.....tt.....',
    '.....tt.....',
    '.....tt.....',
    '....dttd....',
  ],
  (PlantArchetype.conifer, PlantStage.young): [
    '............',
    '............',
    '............',
    '............',
    '............',
    '.....OO.....',
    '....OllO....',
    '...OllmdO...',
    '..OllmmddO..',
    '..OOOOtOOO..',
    '.....tt.....',
    '.....tt.....',
    '.....tt.....',
    '....dttd....',
  ],
  // ---- 低木 ----
  (PlantArchetype.shrub, PlantStage.grown): [
    '............',
    '............',
    '............',
    '............',
    '............',
    '............',
    '............',
    '...OOOOOO...',
    '..OllmmmmO..',
    '.OlllmmmmmdO',
    'OllmmmmmmddO',
    'OmmmmmmmdddO',
    'OOddddddddOO',
    '.OOOOOOOOOO.',
  ],
  (PlantArchetype.shrub, PlantStage.young): [
    '............',
    '............',
    '............',
    '............',
    '............',
    '............',
    '............',
    '............',
    '............',
    '....OOOO....',
    '...OllmmO...',
    '..OmmmmddO..',
    '..OOddddOO..',
    '...OOOOOO...',
  ],
  // ---- 草と穂(細いので輪郭は付けない) ----
  (PlantArchetype.herb, PlantStage.grown): [
    '......h.....',
    '.....hhh....',
    '......m...h.',
    '.h....m..hhh',
    'hhh...m...m.',
    '.m...lm...m.',
    '.m...mm.l.m.',
    '.m...mm.m.m.',
    '.ml..mm.m.m.',
    '.m...mm.m.ml',
    '.m...mm.m.m.',
    '.m...mm.m.m.',
    '.m..lmm.m.m.',
    '.dmddmmddmd.',
  ],
  (PlantArchetype.herb, PlantStage.young): [
    '............',
    '............',
    '............',
    '............',
    '............',
    '............',
    '......h.....',
    '.....hhh....',
    '......m..h..',
    '.h....m.hhh.',
    'hhh...m..m..',
    '.m...lm..m..',
    '.m..lmm.lm..',
    '.dmddmmddm..',
  ],
};

// 芽: どの形も同じ双葉(まだ種類は分からない。実物でも芽は似ている)。
const List<String> _kSprout = [
  '............',
  '............',
  '............',
  '............',
  '............',
  '............',
  '............',
  '............',
  '............',
  '............',
  '..ll....ll..',
  '...lm..ml...',
  '.....mm.....',
  '.....mm.....',
];

/// 形 [a]・段階 [s] のタイルの点の一覧(**純粋**。同じ入力なら同じ内容。行・列の順)。
/// [accent] が true で育ったときだけ、差し色の点(高木・低木は決まった位置の明るい点。草は穂)。
List<DotCell> plantTileCells(PlantArchetype a, PlantStage s, {bool accent = false}) {
  final rows = s == PlantStage.sprout ? _kSprout : _kTiles[(a, s)]!;
  final out = <DotCell>[];
  for (var r = 0; r < rows.length; r++) {
    for (var c = 0; c < rows[r].length; c++) {
      final ch = rows[r][c];
      final tone = switch (ch) {
        'O' => PlantTone.outline,
        'd' => PlantTone.dark,
        'm' => PlantTone.mid,
        'l' => PlantTone.light,
        't' => PlantTone.trunk,
        'h' => (s == PlantStage.grown && accent) ? PlantTone.accent : PlantTone.light,
        _ => null,
      };
      if (tone == null) continue;
      var t = tone;
      // 高木・低木の差し色: 育ったとき、明るい点のうち決まった位置の約 1/4(同じ植物はいつも同じ場所。ちらつかない)。
      if (accent && s == PlantStage.grown && a != PlantArchetype.herb && tone == PlantTone.light) {
        if (((c * 7 + r * 13) % 4) == 0) t = PlantTone.accent;
      }
      out.add((c: c, r: r, tone: t));
    }
  }
  return out;
}
