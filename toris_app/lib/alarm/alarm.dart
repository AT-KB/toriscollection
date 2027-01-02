/// 目覚ましの設定をネイティブに渡す窓口。
///
/// 実際に鳴らすのは Android 側(`BirdAlarmService`)で、ここは時刻と鳥を渡すだけ。
/// **アプリを閉じていても、通信ができなくても鳴る必要がある**ため、音は APK に
/// 同梱したものだけを使い、サーバーには一切依存しない
/// (現行版は Render のコールドスタートが実測22.7秒。朝いちばんを預けられない)。
library;

import 'package:flutter/services.dart';

import '../i18n.dart';

/// 目覚ましに鳴らせる鳥。**アルファベット順**(CEO 2026-08-19)。
///
/// ⚠️ これは「鳴らせる全部」であって、**選べるものではない**。
/// 選べるのは [selectableAlarmBirds] — 会えた鳥＋最初から居る3種だけ。
///
/// ## ここに入る条件
/// (1) **さえずり(song)であること。** 地鳴き・警戒声(call)は入れない。
///     McFarlane ら(2020)— 耳障りな音で起きると睡眠慣性が強まり、
///     メロディのある音だけが注意の脱落を有意に減らした。
/// (2) **ドット絵があること。** 顔が並ばないと選べない。
///     Song Sparrow は絵が無いので入っていない。
///
/// ⚠️ 土地では絞らない(CEO 2026-08-19「目覚ましは土地で絞らなくていい」)。
/// 加わる2羽は会えた鳥＝その土地の鳥なので、1羽目を自由に選んでも
/// 生態の嘘にはならない。
///
/// ⚠️ 並びは**表示のため**のもの。ネイティブ側 `BirdAlarmSounds.KEYS` は
/// **足りないときの埋め順**なので、順序は別。中身が同じことは試験で見ている。
const List<({String key, String name})> alarmBirds = [
  (key: 'american_goldfinch', name: 'American Goldfinch'),
  (key: 'american_robin', name: 'American Robin'),
  (key: 'tsubame', name: 'Barn Swallow'),
  (key: 'blue_jay', name: 'Blue Jay'),
  (key: 'hiyodori', name: 'Brown-eared Bulbul'),
  (key: 'carolina_wren', name: 'Carolina Wren'),
  (key: 'kawasemi', name: 'Common Kingfisher'),
  (key: 'downy_woodpecker', name: 'Downy Woodpecker'),
  (key: 'eastern_bluebird', name: 'Eastern Bluebird'),
  (key: 'kakesu', name: 'Eurasian Jay'),
  (key: 'suzume', name: 'Eurasian Tree Sparrow'),
  (key: 'uguisu', name: 'Japanese Bush Warbler'),
  (key: 'kogera', name: 'Japanese Pygmy Woodpecker'),
  (key: 'shijukara', name: 'Japanese Tit'),
  (key: 'mejiro', name: 'Japanese White-eye'),
  (key: 'enaga', name: 'Long-tailed Tit'),
  (key: 'mourning_dove', name: 'Mourning Dove'),
  (key: 'kibitaki', name: 'Narcissus Flycatcher'),
  (key: 'northern_cardinal', name: 'Northern Cardinal'),
  (key: 'kawarahiwa', name: 'Oriental Greenfinch'),
  (key: 'pileated_woodpecker', name: 'Pileated Woodpecker'),
  (key: 'tufted_titmouse', name: 'Tufted Titmouse'),
  (key: 'yamagara', name: 'Varied Tit'),
];

/// 何も会っていなくても最初から選べる3種。
///
/// CEO 2026-08-19「Bluejay、Northern Cardinal, Goldfinch だけ初期設定でいる感じ」。
/// 目覚ましは**起きるための道具**なので、始めた初日から使えないと困る。
const Set<String> kStarterAlarmBirds = {
  'blue_jay',
  'northern_cardinal',
  'american_goldfinch',
};

/// いま選べる鳥。**会えた鳥＋最初から居る3種**(CEO 2026-08-19)。
///
/// [met] は近くで出会った鳥(儀式が成立した種)。順はアルファベットのまま。
List<({String key, String name})> selectableAlarmBirds(Iterable<String> met) {
  final allow = {...kStarterAlarmBirds, ...met};
  return [for (final b in alarmBirds) if (allow.contains(b.key)) b];
}

/// 画面の名前は `alarmBirds` を使う。並びの一致は試験で見ている。
const List<({String key, String name})> dawnChorus = alarmBirds;

/// 鍵から表示名を引く(日本語なら和名)。知らない鍵はそのまま返す。
String alarmBirdName(String key) {
  for (final b in alarmBirds) {
    if (b.key == key) return speciesName(b.key, b.name);
  }
  return key;
}


class AlarmSetting {
  final bool enabled;
  final int hour;
  final int minute;

  /// 選ばれている1羽目。未設定なら null。
  final String? first;

  const AlarmSetting({
    required this.enabled,
    required this.hour,
    required this.minute,
    this.first,
  });

  String get hhmm =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

class Alarm {
  static const _ch = MethodChannel('toris/alarm');

  /// 設定する。**false が返ったら**「正確なアラーム」が未許可なので、
  /// [openExactAlarmSettings] で設定画面へ案内する。
  /// その場合も時刻は保存され、**近似の予約が入る**(少しずれて鳴ることがある。issue #95)。
  /// [first] は1羽目。[met] は**近くで出会った鳥**の並び(2羽目・3羽目の元)。
  static Future<bool> set(int hour, int minute,
      {required String first, required List<String> met}) async {
    final ok = await _ch.invokeMethod<bool>('set', {
      'hour': hour,
      'minute': minute,
      'first': first,
      'met': met.join(','),
    });
    return ok ?? false;
  }

  /// 保存済みの設定で登録し直す(冪等。アプリを開いたときに呼ぶ)。
  /// 読めない環境(試験・古い版)では何もしない。落とさない。
  static Future<void> resync() async {
    try {
      await _ch.invokeMethod<bool>('resync');
    } catch (_) {}
  }

  static Future<void> cancel() => _ch.invokeMethod<void>('cancel');

  /// 鳥の前に流れる音(ラジオの環境音のキー、または 'none')。既定は 'lake'。
  static Future<String> getPrelude() async =>
      await _ch.invokeMethod<String>('getPrelude') ?? 'lake';

  /// 変えると次の朝から効く(セットし直さなくてよい)。
  static Future<void> setPrelude(String key) =>
      _ch.invokeMethod<void>('setPrelude', {'key': key});

  static Future<AlarmSetting> get() async {
    final m = await _ch.invokeMapMethod<String, dynamic>('get');
    return AlarmSetting(
      enabled: (m?['enabled'] as bool?) ?? false,
      hour: (m?['hour'] as int?) ?? 7,
      minute: (m?['minute'] as int?) ?? 0,
      first: m?['first'] as String?,
    );
  }

  /// Android 12+ の「正確なアラーム」が許可されているか。
  static Future<bool> canScheduleExact() async =>
      await _ch.invokeMethod<bool>('canScheduleExact') ?? true;

  static Future<void> openExactAlarmSettings() =>
      _ch.invokeMethod<void>('openExactAlarmSettings');

  /// 通知の許可があるか(Android 13+)。
  ///
  /// 無いと、鳴っている最中の通知が出ず、**止める手立てが画面に出ない**。
  /// 音は鳴るので、ユーザーから見れば「止められない目覚まし」になる。
  static Future<bool> hasNotificationPermission() async =>
      await _ch.invokeMethod<bool>('hasNotificationPermission') ?? true;

  static Future<void> requestNotificationPermission() =>
      _ch.invokeMethod<void>('requestNotificationPermission');

  /// 電池の最適化の対象から外れているか(issue #73。鳴らない条件の点検)。
  /// 読めない端末(古い版・チャンネルなし)は true = 「問題を言わない」側に倒す。
  static Future<bool> batteryUnrestricted() async {
    try {
      return await _ch.invokeMethod<bool>('batteryUnrestricted') ?? true;
    } on MissingPluginException {
      return true;
    }
  }

  /// 電池の最適化の一覧を開く(本人に選んでもらう)。
  static Future<void> openBatterySettings() async {
    try {
      await _ch.invokeMethod<void>('openBatterySettings');
    } on MissingPluginException {
      // 開けない端末では何もしない。
    }
  }

  /// いま鳴っているか。鳴っていれば画面に「止める」を出す。
  static Future<bool> isRinging() async =>
      await _ch.invokeMethod<bool>('isRinging') ?? false;

  static Future<void> stopRinging() => _ch.invokeMethod<void>('stopRinging');

  /// 「鳥の声で止めた朝」の件数・最初に記録できた日(yyyy-MM-dd)・昇順の日付一覧。issue #148 / #154。
  ///
  /// 数えるのはネイティブが**止めるボタンを押された日**だけ(自動停止は数えない)。
  /// 読むだけで、Dart 側に保存キーは作らない。旧ネイティブ(`days` が無い)・読み取り失敗・
  /// 形が違う値は、件数 0 / 空の一覧として返し、画面を壊さない。
  /// `days` は日付の形(yyyy-MM-dd)のものだけを、重複なしの昇順にして返す。
  static Future<({int count, String? first, List<String> days})>
      stoppedMornings() async {
    try {
      final m = await _ch.invokeMapMethod<String, dynamic>('stoppedMornings');
      final c = m?['count'];
      final f = m?['first'];
      final d = m?['days'];
      final n = c is int && c > 0 ? c : 0;
      final days = n > 0 && d is List ? cleanStoppedDays(d) : <String>[];
      return (count: n, first: n > 0 && f is String ? f : null, days: days);
    } catch (_) {
      return (count: 0, first: null, days: <String>[]);
    }
  }

  /// 最後に止めた朝に、実際に鳴っていた鳥(issue #211)。記録なし・壊れた値は day=null・birds=空。
  static Future<({String? day, List<String> birds})> stoppedBirds() async {
    try {
      final m = await _ch.invokeMapMethod<String, dynamic>('stoppedBirds');
      return cleanStoppedBirds(m?['day'], m?['birds']);
    } catch (_) {
      return (day: null, birds: <String>[]);
    }
  }

  /// **いま鳴いている鳥**(鳴き始めた順)。鳴っていなければ空。
  ///
  /// 順番も時刻も Dart 側では組み立てない。ネイティブが実際に音を足した
  /// ところだけを返すので、画面に出る名前は必ず鳴っている鳥になる。
  static Future<List<String>> ringingBirds() async {
    final v = await _ch.invokeMethod<List<Object?>>('ringingBirds');
    return [for (final e in v ?? const []) '$e'];
  }
}

final RegExp _birdKey = RegExp(r'^[a-z0-9_]+$');

/// ネイティブから来た「止めた朝の鳥」を、日付の形と鳥のキーの形のものだけ・重複なしにする。
({String? day, List<String> birds}) cleanStoppedBirds(Object? day, Object? birds) {
  if (day is! String || !_stoppedYmd.hasMatch(day) || birds is! List) {
    return (day: null, birds: <String>[]);
  }
  final out = <String>[];
  for (final e in birds) {
    if (e is String && _birdKey.hasMatch(e) && !out.contains(e)) out.add(e);
  }
  return out.isEmpty ? (day: null, birds: <String>[]) : (day: day, birds: out);
}

final RegExp _stoppedYmd = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// ネイティブから来た日付一覧を、日付の形のものだけ・重複なし・昇順にする(壊れた値は捨てる)。
List<String> cleanStoppedDays(Iterable<Object?> raw) {
  final s = <String>{
    for (final e in raw)
      if (e is String && _stoppedYmd.hasMatch(e)) e,
  };
  return s.toList()..sort();
}
