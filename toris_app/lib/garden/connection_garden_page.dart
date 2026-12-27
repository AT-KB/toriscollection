/// つながりの庭(issue #99)の画面。庭のこよみから入る**見たい人だけの**ページ。読むだけ。
///
/// 左に植物(既存の簡易表現 `PlantDotPainter`)、右に会えた鳥(ちびドット。無い種は `BirdMark`)。
/// 線は開いたとき1回組む固定配置(測定なし・常時アニメーションなし)。
library;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../ui/bird_mark.dart';
import '../ui/theme.dart';
import 'chibi.dart';
import 'connection_garden.dart';
import 'garden_state.dart';
import 'plant_forms.dart';
import 'scene_layers.dart';

class ConnectionGardenDoor extends StatelessWidget {
  final Garden g;
  const ConnectionGardenDoor({super.key, required this.g});

  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    color: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    child: ListTile(
      key: const ValueKey('conn_door'),
      dense: true,
      title: Text(connEntryTitle(),
          style: const TextStyle(fontWeight: FontWeight.w700, color: kInk)),
      subtitle: Text(connEntrySub(),
          style: const TextStyle(color: kSub, fontSize: 12, height: 1.4)),
      onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => ConnectionGardenPage(g: g))),
    ),
  );
}

const double _rowH = 76;
const double _plantW = 56;
const double _gutter = 90;

class ConnectionGardenPage extends StatefulWidget {
  final Garden g;
  const ConnectionGardenPage({super.key, required this.g});
  @override
  State<ConnectionGardenPage> createState() => _ConnectionGardenPageState();
}

class _ConnectionGardenPageState extends State<ConnectionGardenPage> {
  late final ConnectionGarden c = connectionGarden(widget.g);
  String? sel;

  void _pick(String id) => setState(() => sel = sel == id ? null : id);

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final kids = <Widget>[
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(connNote(),
            style: const TextStyle(fontSize: 12, height: 1.5, color: kSub)),
      ),
    ];
    if (c.isEmpty) {
      kids.add(Text(connEmpty(),
          key: const ValueKey('conn_empty'),
          style: const TextStyle(fontSize: 13, height: 1.5, color: kSub)));
    } else {
      kids.add(Text(connHint(),
          style: const TextStyle(fontSize: 12, color: kSub)));
      if (sel != null) {
        kids.add(Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(connSelectedLine(g, c, sel!),
              key: const ValueKey('conn_selected'),
              style: const TextStyle(fontSize: 13, height: 1.5, color: kInk)),
        ));
      }
      final h = (c.birds.length > c.plants.length ? c.birds.length : c.plants.length) * _rowH;
      kids.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SizedBox(
          height: h,
          child: LayoutBuilder(builder: (ctx, box) {
            final w = box.maxWidth;
            double plantY(int i) => c.plants.length == 1
                ? h / 2
                : (i + 0.5) * h / c.plants.length;
            double birdY(int i) => (i + 0.5) * h / c.birds.length;
            final dpr = MediaQuery.devicePixelRatioOf(ctx);
            final dot = (gardenDotPhysical(dpr) / dpr);
            return Stack(children: [
              Positioned.fill(
                child: CustomPaint(
                  key: const ValueKey('conn_lines'),
                  painter: _LinePainter(
                    edges: c.edges,
                    plantY: {for (var i = 0; i < c.plants.length; i++) c.plants[i]: plantY(i)},
                    birdY: {for (var i = 0; i < c.birds.length; i++) c.birds[i]: birdY(i)},
                    x0: _plantW,
                    x1: w - _gutter,
                    sel: sel,
                  ),
                ),
              ),
              for (var i = 0; i < c.plants.length; i++)
                Positioned(
                  left: 0,
                  top: plantY(i) - 28,
                  child: _tap('conn_plant_${c.plants[i]}', c.plants[i], sel,
                      c.edges, true,
                      SizedBox(
                        width: _plantW,
                        height: 56,
                        child: CustomPaint(
                            painter: PlantDotPainter(c.plants[i], PlantStage.grown,
                                tiles: kPlantTiles && SceneLayerFlags.dev.windowGarden)), // 案Aの中だけ(#106)
                      )),
                ),
              for (var i = 0; i < c.birds.length; i++)
                Positioned(
                  right: 0,
                  top: birdY(i) - 30,
                  width: _gutter,
                  child: _tap('conn_bird_${c.birds[i]}', c.birds[i], sel,
                      c.edges, false, _bird(g, c.birds[i], dot)),
                ),
            ]);
          }),
        ),
      ));
    }
    return Scaffold(
      appBar: AppBar(title: Text(connTitle())),
      body: ListView(
        key: const ValueKey('conn_list'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: kids,
      ),
    );
  }

  Widget _tap(String key, String id, String? sel, List<ConnEdge> edges,
      bool plant, Widget child) {
    final dim = sel != null &&
        sel != id &&
        !edges.any((e) => plant
            ? (e.plantId == id && e.birdId == sel)
            : (e.birdId == id && e.plantId == sel));
    return GestureDetector(
      key: ValueKey(key),
      behavior: HitTestBehavior.opaque,
      onTap: () => _pick(id),
      child: Opacity(opacity: dim ? 0.35 : 1, child: child),
    );
  }

  Widget _bird(Garden g, String id, double dot) {
    final chibi = g.chibiFor(id);
    final size = g.chibiSizeOf(id);
    final art = (chibi == null || size == null)
        ? BirdMark.forBird(g.data.birds[id] as Map<String, dynamic>?, size: 48)
        : PixelSnap(child: ChibiImage(chibi, size: size, dot: dot));
    return Column(mainAxisSize: MainAxisSize.min, children: [
      art,
      Text(nameOf(g.data.birds[id], id),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10.5, color: kInk)),
    ]);
  }
}

class _LinePainter extends CustomPainter {
  final List<ConnEdge> edges;
  final Map<String, double> plantY, birdY;
  final double x0, x1;
  final String? sel;
  _LinePainter({required this.edges, required this.plantY, required this.birdY,
      required this.x0, required this.x1, required this.sel});

  @override
  void paint(Canvas canvas, Size size) {
    for (final e in edges) {
      final y0 = plantY[e.plantId], y1 = birdY[e.birdId];
      if (y0 == null || y1 == null) continue;
      final on = sel != null && (e.plantId == sel || e.birdId == sel);
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = on ? 2.2 : 1.1
        ..color = on
            ? const Color(0xFF6A9A5E)
            : const Color(0xFF6A9A5E).withValues(alpha: sel == null ? 0.35 : 0.1);
      final mid = (x0 + x1) / 2;
      canvas.drawPath(
          Path()
            ..moveTo(x0, y0)
            ..cubicTo(mid, y0, mid, y1, x1, y1),
          p);
    }
  }

  @override
  bool shouldRepaint(_LinePainter o) => o.sel != sel || o.edges != edges;
}
