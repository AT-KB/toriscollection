/// タブの中の、2つの画面の切り替え(2026-11-17 シンプル化)。
///
/// タブを5つ並べていたのを3つ(庭 / 図鑑 / 音)にまとめた。まとめた2画面は
/// それぞれの見出しの**すぐ下**にこの切り替えを出す。見出しを2段にしないため、
/// 画面側の `AppBar.bottom` に渡す形にしてある。
library;

import 'package:flutter/material.dart';

class PairSwitch extends StatelessWidget implements PreferredSizeWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  const PairSwitch(
      {super.key,
      required this.labels,
      required this.selected,
      required this.onChanged});

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [
              for (var i = 0; i < labels.length; i++)
                ButtonSegment(value: i, label: Text(labels[i])),
            ],
            selected: {selected},
            onSelectionChanged: (s) => onChanged(s.first),
          ),
        ),
      );
}
