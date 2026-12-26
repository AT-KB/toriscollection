/// 見本の絵(開発用。`flutter test tool/season_sheet_test.dart`)。植物 × 12か月を1枚に並べて
/// `/tmp/plant_season_sheet.png` に書く。目で見て「壊れていないか・見分けられるか」を確かめるため。試験ではない。
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/plant_forms.dart';
import 'package:toris_app/garden/plant_season.dart';

void main() {
  test('見本の絵を書く', () async {
    const ids = ['sakura', 'kaki', 'momiji', 'nanten', 'susuki', 'dogwood', 'red_cedar', 'sunflower'];
    const cw = 60.0, ch = 72.0;
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    c.drawRect(ui.Rect.fromLTWH(0, 0, cw * 12, ch * ids.length), ui.Paint()..color = const ui.Color(0xFFEFEBDD));
    for (var r = 0; r < ids.length; r++) {
      for (var m = 1; m <= 12; m++) {
        c.save();
        c.translate((m - 1) * cw, r * ch);
        PlantDotPainter(ids[r], PlantStage.grown, season: seasonStateOf(ids[r], m))
            .paint(c, const ui.Size(cw, ch));
        c.restore();
      }
    }
    final img = await rec.endRecording().toImage((cw * 12).toInt(), (ch * ids.length).toInt());
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    File('/tmp/plant_season_sheet.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
