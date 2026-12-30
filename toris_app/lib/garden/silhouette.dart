/// 鳥の小さな絵(カラー / シルエット)。植栽画面のプレビューと図鑑の「声が聞こえた」で使う。
///
/// **見たことのある鳥はカラー、まだの鳥は影**。影は同じドット絵を1色に塗りつぶしたもの
/// (新しい絵は作らない。名前も出さない)。
library;

import 'package:flutter/material.dart';

import '../ui/bird_mark.dart';
import 'garden_state.dart';

/// シルエットの色。
const Color kSilhouette = Color(0xFF55606B);

class BirdChip extends StatelessWidget {
  final Garden g;
  final String id;

  /// 姿を見たことがあるか(カラーで出す)。false なら影。
  final bool seen;
  final double size;
  const BirdChip(this.g, this.id, {required this.seen, this.size = 28, super.key});

  @override
  Widget build(BuildContext context) {
    final sprite = g.spriteFor(id);
    Widget art = sprite != null
        ? Image.asset(sprite,
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none)
        : BirdMark.forBird((g.data.birds[id] as Map?)?.cast<String, dynamic>(),
            size: size);
    if (!seen) {
      art = ColorFiltered(
        colorFilter: const ColorFilter.mode(kSilhouette, BlendMode.srcIn),
        child: art,
      );
    }
    return SizedBox(
        key: ValueKey('${seen ? 'chip' : 'shadow'}_$id'),
        width: size,
        height: size,
        child: art);
  }
}
