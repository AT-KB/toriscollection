/// セーブコードの受け渡し。現行(Streamlit)の「セーブコード」欄に当たる。
///
/// **端末を替えたときに進行を失わせないための唯一の道。**
///
/// 現行は WebView の制約で手段が4つ並んでいた(コピー・書き出し・直接表示・共有)。
/// CEO から「コピーと書き込むの違いが分からない」と指摘があった箇所で、
/// ネイティブでは全部要らない。**コピーする / 貼り付ける の2つだけ**にする
/// (CEO 2026-08-15「スタイリッシュにして」)。
///
/// いつかアカウント登録に移すつもりの場所(CEO 談)。それまではこのコードが控え。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:toris_core/toris_core.dart' as core;

import '../i18n.dart';
import '../ui/theme.dart';
import 'garden_state.dart';

Future<void> showTransferSheet(BuildContext context, Garden g,
    {required Future<void> Function() onRestored}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _TransferSheet(garden: g, onRestored: onRestored),
  );
}

class _TransferSheet extends StatefulWidget {
  final Garden garden;
  final Future<void> Function() onRestored;
  const _TransferSheet({required this.garden, required this.onRestored});

  @override
  State<_TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends State<_TransferSheet> {
  final TextEditingController _input = TextEditingController();
  String? _error;
  bool _pasting = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final code = core.encodeCurrentState(widget.garden.toState());
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t('Code copied.'))),
    );
  }

  /// 貼り付けて戻す。**いまの庭は上書きされる**ので、必ず一度たずねる。
  Future<void> _restore() async {
    final code = _input.text.trim();
    final state = core.decodeSave(code);
    if (state == null) {
      setState(() => _error = t("That code doesn't look right."));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Replace this garden?')),
        content: Text(
            t('The garden on this phone will be replaced by the one in the code.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('Replace'))),
        ],
      ),
    );
    if (ok != true) return;

    widget.garden
      ..applyState(state)
      // 餌台を土地の決まりに(空なら開放型。京都も 2026-12-13 から同じ。`Garden.feedersForLand`)。
      ..settleFeeders();
    await widget.garden.save();
    await widget.onRestored();
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t('Garden restored.'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    // キーボードの高さ + 画面下のナビゲーションバー。後者が無いと、
    // 「前の端末のコードを持っている」がバーの下に隠れていた(2026-11-03 実機)。
    final mq = MediaQuery.of(context);
    final bottom = mq.viewInsets.bottom + mq.viewPadding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('Move your garden'),
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w600, color: kInk)),
          const SizedBox(height: 8),
          Text(
            t('Your garden is saved on this phone. '
            'You only need a code to move it to another one.'),
            style: TextStyle(fontSize: 14, color: kSub, height: 1.5),
          ),
          // ⚠️ 2026-11-03 Play の審査で、この画面が**ログイン画面**と判定されて
          // 却下された(LoginWall.png)。コードを貼る欄とボタンが、ID/パスワード欄に
          // 見えたため。アカウントが無いことをここで言い切る。
          const SizedBox(height: 6),
          Text(
            t('No account or sign-in. This is only for moving to a new phone.'),
            style: TextStyle(fontSize: 14, color: kSub, height: 1.5),
          ),
          const SizedBox(height: 24),

          // ── 出す ──
          FilledButton.icon(
            onPressed: _copy,
            icon: const Icon(Icons.copy_rounded, size: 24),
            label: Text(t('Copy my code')),
          ),
          const SizedBox(height: 28),

          // ── 入れる ──
          // ふだんは見せない。持ってきた人だけ開く。
          if (!_pasting)
            TextButton(
              onPressed: () => setState(() => _pasting = true),
              child: Text(t('I have a code from my old phone')),
            )
          else ...[
            TextField(
              controller: _input,
              maxLines: 3,
              minLines: 2,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: t("Paste your old phone's code here"),
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 14),
            FilledButton(
                onPressed: _restore, child: Text(t('Restore this garden'))),
          ],
        ],
      ),
    );
  }
}
