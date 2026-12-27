/// つながりの庭(issue #99)。**読むだけ**。いま植わっている植物と、庭で会った記録のある鳥を、
/// 出典のある関係(`metBirdsForPlant`。#87 台帳と同じ食物網)の線で結ぶ。
///
/// 規律: 会っていない鳥は名前も数も出さない / 線は出典のある組だけ / 因果は言わない /
/// 完成率・「あと○」・赤い印・期限・通知なし / 確率・保存形式には触れない。
library;

import '../i18n.dart';
import 'garden_state.dart';
import 'plant_ledger.dart';
import 'why_came.dart' show partWord;

class ConnEdge {
  final String plantId;
  final String birdId;
  /// 出典のある部位(無ければ null=部位は言わない)。
  final String? part;
  const ConnEdge(this.plantId, this.birdId, this.part);
}

class ConnectionGarden {
  /// 線のある植物(植わっているもの)。植えた順ではなく ID 順(毎回同じ並び)。
  final List<String> plants;
  /// 線のある、庭で会った鳥(会えた日数の多い順)。
  final List<String> birds;
  final List<ConnEdge> edges;
  const ConnectionGarden(this.plants, this.birds, this.edges);
  bool get isEmpty => edges.isEmpty;
}

/// 開いたとき1回組む。植わっている植物だけ(過去に植えて今は無い植物は、庭にいま無いので出さない)。
ConnectionGarden connectionGarden(Garden g) {
  final edges = <ConnEdge>[];
  final plants = g.planted.toList()..sort();
  final usedPlants = <String>[];
  final days = <String, int>{};
  for (final p in plants) {
    final met = metBirdsForPlant(g, p);
    if (met.isEmpty) continue;
    usedPlants.add(p);
    for (final b in met) {
      edges.add(ConnEdge(p, b.birdId, b.part));
      days[b.birdId] = b.daysMet;
    }
  }
  final birds = days.keys.toList()
    ..sort((a, b) {
      final k = days[b]!.compareTo(days[a]!);
      return k != 0 ? k : a.compareTo(b);
    });
  return ConnectionGarden(usedPlants, birds, edges);
}

bool get _ja => L10n.lang.value == Lang.ja;

String connEntryTitle() => _ja ? '🕸️ つながりの庭' : '🕸️ Connected garden';
String connEntrySub() => _ja
    ? '植えた植物と、来てくれた鳥を、出典のある関係の線で。見たいときだけ。'
    : 'Your plants and the birds that visited, joined by sourced links. Only when you want to look.';
String connTitle() => _ja ? 'つながりの庭' : 'Connected garden';
String connNote() => _ja
    ? '線は「出典のある関係」です。実際に来てくれたことと、関係があることを並べているだけで、来た理由は言いません。'
    : 'Lines are sourced relations. This only sets what actually happened (a visit) beside what is linked — it never says what caused a visit.';
String connEmpty() => _ja
    ? 'まだ線はありません。植物と、会えた鳥のあいだに関係があると、自然に増えます。'
    : 'No lines yet. They appear by themselves when a visiting bird is linked to a plant you grow.';
String connHint() =>
    _ja ? '鳥か植物をタップすると、その線だけが濃くなります。' : 'Tap a bird or plant to highlight just its lines.';

/// 選んだ1つの説明。因果は言わず「つながりがあります」まで。
String connSelectedLine(Garden g, ConnectionGarden c, String id) {
  final isPlant = c.plants.contains(id);
  final me = nameOf((isPlant ? g.data.plants : g.data.birds)[id], id);
  final parts = <String>[];
  for (final e in c.edges) {
    if (isPlant ? e.plantId != id : e.birdId != id) continue;
    final other = isPlant ? e.birdId : e.plantId;
    final n = nameOf((isPlant ? g.data.birds : g.data.plants)[other], other);
    final w = partWord(e.part);
    parts.add(w == null ? n : '$n($w)');
  }
  final list = parts.join(_ja ? '・' : ', ');
  return _ja
      ? '$me は、$list と、出典のあるつながりがあります。'
      : '$me has sourced links with $list.';
}
