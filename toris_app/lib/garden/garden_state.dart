/// 庭の状態。植えたもの、来ている鳥、会った回数。
///
/// この輪がこの商品の背骨:
///   **植生をつくる → 虫が来る → その虫を目当てに鳥が来る →
///     会うほど馴染んで近くで鳴く → その声で朝を迎える**
///
/// 交渉不能の原則に従う:
///  1. **受動的**。時間を早送りする仕掛けは作らない。
///  2. **罰しない**。庭が痩せても、会った記録(図鑑・回数)は減らない。
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_core/toris_core.dart' as core;

import '../credits.dart' show photoIds, recordingIds;
import '../i18n.dart';
import 'attachment.dart';
import 'chibi.dart';
import 'garden_scene.dart' show kSceneOfBiome, landBound;
import 'long_record.dart';
import 'first_bird.dart' show hearVoices;
import 'planted_scene.dart' show PlantCatalog, assignPlantSpots;
import 'regulars.dart';
import 'seeds.dart';
import 'plant_forms.dart' show plantStageFor, PlantStage;
import 'plant_season.dart' show SeasonState, seasonStateOf;

class GardenData {
  final Map<String, dynamic> birds;
  final Map<String, dynamic> plants;
  final Map<String, dynamic> insects;
  final Map<String, dynamic> biomes;
  final Map<String, dynamic> seasonOffset;

  /// 図鑑の「こわいもの」。GloBI の実際の捕食記録。
  final Map<String, dynamic> predators;

  /// 鳥が植物の**どの部位**を食べるか。鍵は `鳥|植物`、値は fruit / seed / nectar / bud。
  /// 出典は `bird_plant_links.json` の part(`tools/bird_plant_parts_to_app.py` が書く)。
  /// **載っていない組は部位を言わない**(来訪レシートが「実」と決めつけない)。
  final Map<String, String> parts;

  const GardenData(this.birds, this.plants, this.insects, this.biomes,
      this.seasonOffset, this.predators,
      {this.parts = const {}});

  static Future<GardenData> load() async {
    Future<Map<String, dynamic>> j(String n) async =>
        (jsonDecode(await rootBundle.loadString('assets/data/$n.json')) as Map)
            .cast<String, dynamic>();
    Map<String, String> parts = const {};
    try {
      parts = {
        for (final e in (await j('bird_plant_parts')).entries) e.key: '${e.value}'
      };
    } catch (_) {
      // 部位が読めなくても庭は動く(レシートが部位を言わないだけ)。
    }
    return GardenData(await j('birds'), await j('plants'), await j('insects'),
        await j('biomes'), await j('season_offset'), await j('predators'),
        parts: parts);
  }
}

/// 庭。植えたものと、会った記録を持つ。
class Garden {
  final GardenData data;

  String biomeId;
  final List<String> planted = [];

  /// 置いた餌台。開放型はリスが届き、リスがタカを呼ぶ(`feeder_chain`)。
  /// かご型ならリスは届かない — これが唯一の駆け引き。
  ///
  /// **どちらの土地にも、最初から開放型が置いてある**(シャーロット CEO 2026-12-01、
  /// 京都 CEO 2026-12-13「京都にも同じフィーダー置いていいよ」)。
  /// ただし**リスとタカが来るのはシャーロットだけ**(`core.kChainLands`。[chain] は土地を渡して解く)。
  /// 土地ごとの決まりは [feedersForLand]、当てはめるのは
  /// [settleFeeders](起動・引っ越しのあと)と [setBiome]。
  final List<String> feeders = [];

  /// 土地ごとに置いていた餌台(切り替えて戻ったときに戻すため。端末ローカル)。
  /// かご型を置いている庭が、もう一方の土地を見て戻ってきたら開放型に変わっていた、を防ぐ。
  final Map<String, List<String>> feedersByLand = {};

  /// **今日の道具**(広告リワード。6時間だけ効く)。`garden_items`。
  ///
  /// セーブコードには入れない — 6時間で消える端末ローカルの一時状態で、
  /// 機種変更で持ち歩くものではない。Python 側の SAVE_KEYS を変えずに済む。
  core.ItemPlacement? itemPlacement;

  /// 最後にリワードを受け取った日(ISO の yyyy-MM-dd)。1日1回のゲート。
  String? lastItemClaimDay;

  /// **近くで出会った回数**(儀式で手前の枝まで来た回数)。
  /// これがラジオの近さ・群れの厚みに効く(現行の観察回数)。
  /// 来訪しただけでは増えない — 会いに行くから馴染む。
  final Map<String, int> observed = {};

  /// **来訪済みの鳥**。図鑑に名前が載る(絵はまだ出ない)。
  final Set<String> discovered = {};

  /// **声が聞こえた鳥**(まだ姿は見ていない)。図鑑に「♪ 声が聞こえた」の痕跡が残り、
  /// 姿を見た(=来た)ら外れて、カラーの登録になる。**来訪の確率・図鑑の登録には効かない**
  /// (到来の仕組みは変えない。`first_bird.dart` の [GardenHeard])。端末ローカル。
  final Set<String> heard = {};

  /// 直近の `catchUp` で新しく声が聞こえた鳥(おかえりの板に一行だけ出す)。
  List<String> lastHeard = [];

  /// **会った日数**(1日1カウントの累計)。節目でバッジが付く。
  final Map<String, int> birdDays = {};

  /// 鳥ごとに「最後に数えた日」。**1日1カウントは鳥ごと**
  /// (現行の _mark_met_today は鳥ごとに last を持つ。アプリ全体で1回にすると、
  ///  同じ日に後から来た鳥が数えられない)。
  final Map<String, String> lastMetDay = {};

  /// 鳥ごとの**初めて会った日**(`YYYY-MM-DD`)。来客簿(図鑑)に出す。
  /// この記録を持つ前に出会った鳥は、日付が無い(**日付をでっち上げない**。図鑑は日付の行を出さない)。
  /// セーブの `bird_days` の各エントリに `first` として足す(読めない古い版は、この欄を無視するだけ)。
  final Map<String, String> firstMetDay = {};

  /// **アプリを開いた日数の合計**(庭のなじみ。`core.pacing`)。
  /// 連続ではなく合計 — 休んでも減らない(原則2「罰しない」)。
  int openDays = 0;

  /// 最後に数えた日(yyyy-MM-dd)。1日1カウントのため。
  String? lastOpenDay;

  /// **推し鳥**(issue #61)。図鑑に載っている鳥から1羽。**見せ方だけ**を変える —
  /// 来訪の確率・到来の仕組みには効かない。いつでも変えられ、選ばなくても何も失わない。
  /// 端末ローカル(セーブコードには入れない)。
  String? favorite;

  /// 庭の記録(来た日・そばに来てくれた日・見つけたつながり)。週の手紙と図鑑の「つながり」の元。
  /// **起きたときに書くだけ**で、増える一方(減らさない)。端末ローカル。
  GardenLog log = GardenLog();

  /// 長期の記録(issue #75): 初鳴き・初花暦・回数クラブ・多様性の満開・タイムカプセル。
  /// **起きたときに書くだけ・減らさない**。来訪の確率・たねには触れない。端末ローカル。
  LongRecord longRec = LongRecord();
  /// **庭の常連さんの台帳**(issue #74)。1種1羽・なかよしポイント・羽根・節目。**減らない**。
  /// 来訪の確率・到来の仕組みには触れない。端末ローカル(セーブコードには入れない)。
  RegularBook book = RegularBook();

  /// 直近の `catchUp` で起きた、なかよしの出来事(おかえりの板に一行ずつ)。
  List<BondEvent> lastBondEvents = [];

  /// **たねポケット**(issue #64)。新しい植物を迎えるときだけ使う。声・来訪・ラジオ・目覚ましには関係しない。
  /// 端末ローカル(セーブコードには入れない)。
  SeedPocket pocket = SeedPocket();

  /// 直近の `catchUp` で増えたたね(毎日ぶん・初めて会った鳥ぶん)。おかえりの板に一行だけ添える。
  int lastSeedGain = 0;

  /// 直近の `catchUp` で迎えた記念の日(累計の開いた日数。3/7/14/30)。
  List<int> lastMilestones = [];

  /// 推しを選ぶ(null で外す)。図鑑に載っていない鳥は選べない。変えたら true。
  bool setFavorite(String? birdId) {
    if (birdId == null) {
      final had = favorite != null;
      favorite = null;
      return had;
    }
    if (!canFavorite(this, birdId) || favorite == birdId) return false;
    favorite = birdId;
    return true;
  }

  /// 近くで会えた(儀式で手前の枝まで来た)ことを記録する。回数(`observed`)は呼び出し側が増やす。
  void noteClose(String birdId, {DateTime? at}) {
    final day = dayKeyOf(at ?? DateTime.now());
    log.addClose(birdId, day);
    book.noteClose(birdId, day);
  }

  /// **鳥につけた名前**。種ごとに最大3羽(`core.nicknameSlots`)。
  ///
  /// CEO 2026-11-08「1羽あたり3名まで。名前がある鳥と無い鳥で表示を変える。
  /// 『ルリツグミが来ました』と『ルリツグミのピョンタが来ました』」。
  ///
  /// セーブコードには入れない — Python 側の SAVE_KEYS を変えずに済ませるため。
  /// そのぶん、**引っ越しコードでは名前は移らない**(端末ローカル)。
  final Map<String, List<String>> nicknames = {};

  /// **一度きりの一言**を出したかどうか(説明戦略 2026-11-08)。出したら二度と出さない。
  final Set<String> shownHints = {};

  /// 鳥が来たのに**新しい種がいない**回が何回続いたか。5回で「植えるものを変えると…」。
  int staleVisits = 0;

  /// 一言をまだ出していなければ、出したことにして true を返す。
  bool takeHint(String key) => shownHints.add(key);

  /// いま庭に来ているのが**どの子か**(種 → 名前)。名前のない子なら入らない。
  /// 来たときに決め、帰るまで変えない。
  final Map<String, String> visitingName = {};

  /// 直前の留守のあいだに帰った子の名前(「旅立っていきました」に出すため)。
  final Map<String, String> lastDepartedName = {};

  /// いま庭に来ている鳥。
  final List<String> visiting = [];

  /// 前回ここを見た時刻。**時間は勝手に進む**ので、これが基準になる。
  DateTime? lastSeenAt;

  /// いまの儀式で既に出会えた鳥(二重に数えないため)。
  final Set<String> metThisRitual = {};

  /// **この滞在メンバーには、もう耳を澄ませた。**
  ///
  /// 同じ顔ぶれのまま儀式を繰り返すと、観察回数と会った日数を水増しできる
  /// (それがラジオの近さと群れの厚みに効く)。現行も
  /// `ritual_done_for_residents` で同じ歯止めをかけている。
  /// **減らすものは何も無い**(原則2「罰しない」)。入り口を閉じるだけ。
  Set<String>? ritualDoneFor;

  /// **いまの儀式が「出会い」として記録されるか。**
  ///
  /// 耳を澄ませること自体はいつでもできる(鳥が枝を移るのを眺められる)。
  /// ただし同じ顔ぶれに二度目からは**記録されない**
  /// (CEO 2026-08-16「リッスンしてぴょこぴょこするのはいつでもできるでいいけど、
  ///  出会い、登録にならないようにだけして」)。
  ///
  /// 現行は儀式そのものを閉じていたが、**閉じる必要は無かった**。
  /// 止めたいのは水増しであって、眺めることではない。
  bool get ritualCounts =>
      !(ritualDoneFor != null &&
          ritualDoneFor!.length == visiting.length &&
          ritualDoneFor!.containsAll(visiting));

  /// はじめての案内が、いまどの段にいるか。`kTutorialSteps` 以上で終わり。
  ///
  /// **セーブコードには入れない。** 端末ごとの案内であって、庭の状態ではない。
  int tutorialStep = 0;

  bool get tutorialRunning => !core.tutorialIsDone(tutorialStep);

  /// 留守のあいだに来た鳥が、**図鑑に新しく載ったか**。
  /// 観察回数ではなく discovered で見る(現行と同じ判定軸)。
  final Set<String> lastFirstTimers = {};

  /// 留守のあいだに来た鳥・去った鳥(画面に出すため)。
  List<String> lastArrivals = [];

  /// 直近の `catchUp` で**何コマ進んだか**。0 なら何も起きていない。
  int lastTicks = 0;
  List<String> lastDepartures = [];

  /// 留守のあいだに撹乱で倒れた植物と、その出来事。
  /// 倒れたぶんは**純減**で、自動では植え直さない(現行と同じ)。
  List<String> lastLostPlants = [];
  /// 起きた撹乱そのもの(種類・アイコン・強さ)。**アイコンだけにしない** —
  /// 嵐/落雷/伐採で言い方が変わるので、種類が要る。
  List<core.Disturbance> lastDisturbances = [];

  Garden(this.data, {this.biomeId = 'kyoto'});

  int get maxPlants =>
      (data.biomes[biomeId]?['max_plants'] as num?)?.toInt() ?? 4;

  /// いまの月。時間は実時間で進む(急かさない)。
  int get month => DateTime.now().month;

  core.FoodWeb get web => core.buildFoodWeb(
        plantedPlants: planted,
        biomeId: biomeId,
        month: month,
        plantsData: data.plants,
        insectsData: data.insects,
        birdsData: data.birds,
        biomes: data.biomes,
        seasonOffset: data.seasonOffset,
      );

  /// いまの到来確率の内訳。「なぜ来たか」を出すのに使う。
  core.Arrival arrivalOf(String birdId) => core.arrivalProbability(
        birdId: birdId,
        web: web,
        biomeId: biomeId,
        birdsData: data.birds,
        raptors: chain.raptors,
      );

  /// この土地に植えられる植物。
  List<String> get availablePlants {
    final out = <String>[];
    data.plants.forEach((id, p) {
      final b = ((p['biome'] as List?) ?? const []).map((e) => '$e');
      if (b.contains(biomeId)) out.add(id);
    });
    out.sort();
    return out;
  }

  /// 土地を変える。**植えたものは土地ごとに覚えておく**(2026-11-08)。
  ///
  /// 前は合わない植物を捨てていたので、京都に切り替えてシャーロットに戻ると
  /// 植えたものが全部消えていた(HANDOFF_00 §7-7)。土地を見比べただけで
  /// 庭が消えるのは、原則2「罰しない」に反する。
  /// 戻ってきたら、前にその土地に植えていたものがそのまま戻る。
  void setBiome(String id) {
    if (biomeId == id) return;
    plantedByLand[biomeId] = List<String>.from(planted);
    feedersByLand[biomeId] = List<String>.from(feeders);
    biomeId = id;
    final back = plantedByLand[id] ?? const <String>[];
    planted
      ..clear()
      ..addAll(back.where((p) {
        final b = ((data.plants[p]?['biome'] as List?) ?? const [])
            .map((e) => '$e');
        return b.contains(id);
      }));
    // 餌台もその土地の決まりに(前に置いていたもの、無ければ開放型)。
    feeders
      ..clear()
      ..addAll(feedersForLand(id, feedersByLand[id] ?? const []));
    // 植える場所は土地ごとに覚えている(戻ってきたら、同じ場所に同じ物)。
    syncPlantSpots();
  }

  /// 最初から開放型の餌台を置く土地。
  ///  - シャーロット: CEO 2026-12-01「シャーロットに最初から開放型の餌台」
  ///  - 京都: CEO 2026-12-13「京都にも同じフィーダー置いていいよ」(置くと京都でも
  ///    種や実を食べる鳥が来やすくなる、と伝えたうえでの返事)
  ///
  /// 土地を足すときは、ここに入れるかを決めること(入れなければ餌台は置かない)。
  static const Set<String> kFeederLands = {'charlotte', 'kyoto'};

  /// その土地に置く餌台。
  ///
  ///  - **シャーロット・京都**([kFeederLands]): 置いていなければ**開放型**(`feeder_open`)。
  ///    かご型を置いている庭はそのまま。餌台は1つだけ(開放型とかご型は同時に置けない —
  ///    [setFeeder] と同じ約束)。
  ///  - **それ以外**: 置かない。
  ///
  /// 計算は今までの `feeder_chain` のまま(種や実を食べる鳥が来やすくなる/リスが来る/
  /// リスがいるとタカが来る)。ここが決めるのは「何が置いてあるか」だけ。
  /// **リスとタカが来るかは土地で決まる**(`core.kChainLands`。シャーロットだけ)。
  /// 京都の開放型の餌台には、リスもタカも来ない(原則4。2026-12-13)。
  static List<String> feedersForLand(String biomeId, List<String> current) {
    if (!kFeederLands.contains(biomeId)) return const [];
    for (final f in current) {
      if (core.kFeeders.containsKey(f)) return [f];
    }
    return const ['feeder_open'];
  }

  /// いまの土地の決まりを、置いてある餌台に当てはめる(起動・引っ越しコードで戻したあと)。
  /// 前の版は起動時に餌台を全部片づけていた(2026-11-17〜)。空なら開放型が戻る
  /// (京都も 2026-12-13 から。京都に餌台が無かった前の版のセーブも、開くと開放型になる)。
  void settleFeeders() {
    final next = feedersForLand(biomeId, feeders);
    feeders
      ..clear()
      ..addAll(next);
  }

  /// 庭の絵にリス・タカを描くか。**`feeder_chain` が「いる」と言うときだけ**(作らない)。
  /// [chain] は土地を渡して解くので、京都では餌台があってもリスもタカも出ない。
  ({bool squirrel, bool hawk}) get sceneAnimals =>
      (squirrel: chain.animals.isNotEmpty, hawk: chain.raptors.isNotEmpty);

  /// 土地ごとに植えていたもの(切り替えて戻ったときに戻すため)。端末ローカル。
  final Map<String, List<String>> plantedByLand = {};

  /// **植えた物ごとの、庭の絵の植える場所**(土地 → 植物 → ①〜④の番号。CEO 2026-12-13「植える植物わどこだ」)。
  ///
  /// 端末ローカル。**セーブコードには入れない**(Python 側の SAVE_KEYS を変えずに済ませる)。
  /// そのぶん、引っ越しのあとは覚えていないので、植えた順に決め直す([syncPlantSpots])。
  final Map<String, Map<String, int>> plantSpotsByLand = {};

  /// いまの土地の植える場所を、植えたものに合わせる(`assignPlantSpots`)。決めた場所を返す。
  ///
  /// **一度決まった場所は動かさない**(ほかの植物が嵐で消えても)。新しく植えた物は、その形の
  /// `spot_order` で空いている最初の場所。植えていない物の場所は忘れる。
  /// 植えたものが変わるところ(植える・取り除く・嵐・土地の切り替え・引っ越し)と、保存の前に呼ぶ。
  /// 目録(`PlantCatalog`)がまだ無ければ、覚えている場所をそのまま返す(忘れない)。
  Map<String, int> syncPlantSpots() {
    final cat = PlantCatalog.cached(biomeId);
    if (cat == null) return plantSpotsByLand[biomeId] ?? const {};
    final next = assignPlantSpots(
      planted: planted,
      previous: plantSpotsByLand[biomeId] ?? const {},
      form: cat.form,
      spotOrder: cat.spotOrder,
      spots: cat.spotCount,
    );
    plantSpotsByLand[biomeId] = next;
    return next;
  }

  /// 会った回数からの「近さ」。`radio.py` の _obs_to_depth と同じ区切り。
  String depthOf(String birdId) {
    final c = observed[birdId] ?? 0;
    // なかよし(issue #74)の段で、もっと近くに来てくれる(見た目の近さだけ。来訪・滞在の確率は変えない)。
    final bt = book.tierOf(birdId);
    if (c >= 6 || bt >= 3) return 'b1';
    if (c >= 3 || bt >= 2) return 'b2';
    return 'b3';
  }

  /// ドット絵(64px。図鑑の一覧・チップ)。無い種は null(丸で代用する)。
  String? spriteFor(String birdId) =>
      spriteIds.contains(birdId) ? 'assets/sprites/$birdId.png' : null;

  /// ちびドット(庭の枝の鳥・きょうの一羽の答え合わせ)。無い種は null。
  String? chibiFor(String birdId) =>
      chibiDots.containsKey(birdId) ? 'assets/sprites/chibi/$birdId.png' : null;

  /// ちびドットの大きさ(ドット)。無い種は null。
  ChibiSize? chibiSizeOf(String birdId) => chibiDots[birdId];

  /// この土地でいちばん大きい鳥の枠(庭の絵の上の置き場所の先読みに使う。`landBound`)。
  ChibiSize get landBirdBound =>
      landBound(core.landBirds(biomeId, data.birds), chibiDots);

  /// この土地の庭の絵の名前(京都 = 里山、シャーロット = 裏庭。`kSceneOfBiome`)。
  String? get sceneName => kSceneOfBiome[biomeId];

  /// 図鑑用の大きい絵。無ければ null。
  String? detailSpriteFor(String birdId) => detailIds.contains(birdId)
      ? 'assets/sprites/${birdId}_detail.png'
      : null;

  /// 詳細絵がある種ID。
  static Set<String> detailIds = {};

  /// 同梱しているドット絵の種ID。起動時に一度だけ読む。
  static Set<String> spriteIds = {};

  /// 同梱しているちびドットの種ID → 大きさ(ドット)。起動時に一度だけ読む。
  /// 庭の席は鳥ごとの絵の幅で割るので、絵を描く前に大きさが要る。
  static Map<String, ChibiSize> chibiDots = {};

  /// アプリに入っているドット絵を数える(AssetManifest から)。
  static Future<void> loadSpriteIds() async {
    try {
      final m = await AssetManifest.loadFromAssetBundle(rootBundle);
      const dir = 'assets/sprites/';
      // ⚠️ **直下のファイルだけ**。下の階層(chibi/)まで数えると、
      // 「chibi/mejiro」という種があることになってしまう。
      final all = m.listAssets().where((k) =>
          k.startsWith(dir) &&
          k.endsWith('.png') &&
          !k.substring(dir.length).contains('/'));
      spriteIds = {
        for (final k in all)
          if (!k.endsWith('_detail.png'))
            k.substring(dir.length, k.length - 4)
      };
      detailIds = {
        for (final k in all)
          if (k.endsWith('_detail.png'))
            k.substring(dir.length, k.length - '_detail.png'.length)
      };
      const chibiDir = '${dir}chibi/';
      final chibi = <String, ChibiSize>{};
      for (final k in m.listAssets()) {
        if (!k.startsWith(chibiDir) || !k.endsWith('.png')) continue;
        final id = k.substring(chibiDir.length, k.length - 4);
        if (id.contains('/')) continue;
        try {
          final size = pngSize((await rootBundle.load(k)).buffer.asUint8List());
          if (size != null) chibi[id] = size;
        } catch (_) {
          // 1枚読めなくても、その鳥が代役で出るだけ。
        }
      }
      chibiDots = chibi;
    } catch (_) {}
  }

  /// 植物 [plantId] を迎えるのに要るたね。一度芽吹いた植物や、いま植わっている植物は 0。
  int seedCost(String plantId) =>
      planted.contains(plantId) ? 0 : pocket.costFor(plantId);
  /// 植えた日(`yyyy-MM-dd`。植物ID → 日)。庭の見た目の「成長の段階」(芽・わかば・育った)にだけ使う
  /// (issue #63。到来・図鑑・食物網には効かない)。記録の無いもの(昔から植えてある)は育った扱い。
  /// セーブコード(`toState`)には入れない端末ローカル。
  final Map<String, String> plantedOn = {};

  /// 植えてから何日か(植えた日が 0)。記録が無ければ null。
  int? daysPlanted(String plantId, [DateTime? now]) {
    final d = plantedOn[plantId];
    if (d == null || !planted.contains(plantId)) return null;
    final at = DateTime.tryParse(d);
    if (at == null) return null;
    final n = now ?? DateTime.now();
    final days = DateTime(n.year, n.month, n.day).difference(at).inDays;
    return days < 0 ? 0 : days;
  }

  /// 植えた物ごとの成長の段階(見た目だけ)。
  Map<String, PlantStage> plantStages([DateTime? now]) => {
        for (final id in planted) id: plantStageFor(id, daysPlanted(id, now)),
      };

  /// 植えた物ごとの季節の姿(見た目だけ。issue #71。**到来・来訪・図鑑・食物網には効かない**)。
  /// 季節の姿を付けない植物(根拠が無い・常緑で変わらない)は入らない。月は [month](既定は今月)。
  Map<String, SeasonState> plantSeasons([int? month]) {
    final m = month ?? this.month;
    final out = <String, SeasonState>{};
    for (final id in planted) {
      final s = seasonStateOf(id, m);
      if (s != null) out[id] = s;
    }
    return out;
  }

  bool plant(String plantId) {
    if (planted.length >= maxPlants || planted.contains(plantId)) return false;
    // たねで迎える(一度芽吹いた植物は無料)。足りなければ植えない — 何も減らさない。
    if (!pocket.spendFor(plantId)) return false;
    planted.add(plantId);
    plantedOn[plantId] = dayKeyOf(DateTime.now());
    // 植えた時点で、庭の絵の植える場所を決める(空いている最初の場所。あとから動かさない)。
    syncPlantSpots();
    return true;
  }

  void remove(String plantId) {
    planted.remove(plantId);
    plantedOn.remove(plantId);
    // 取り除いた物の場所は空く。ほかの植物の場所は動かさない。
    syncPlantSpots();
  }

  /// 餌台を置く / 片づける。餌台は1つだけ(開放型とかご型は同時に置けない —
  /// 同時に置けると開放型が常に勝ってしまい、選ぶ意味が消える)。
  void setFeeder(String? feederId) {
    feeders.clear();
    if (feederId != null) feeders.add(feederId);
  }

  /// いまの餌台から解けた連鎖(来ている動物と猛禽)。
  /// **リス返しが効いている間はリスが来ない**ので、
  /// 庭の絵も画面の文もそれに従う(見た目と中身をずらさない)。
  /// **いまの土地を渡す**(2026-12-13): リスとタカがいるのはシャーロットだけ
  /// (`core.kChainLands`)。京都の開放型の餌台には、どちらも来ない。
  /// 留守のあいだの計算(`runTurn`)も同じく土地を渡して解く。
  core.FeederChain get chain => core.resolveFeeders(feeders, planted,
      baffled: core.isBaffleActive(itemPlacement), biomeId: biomeId);

  /// **留守のあいだのぶんを進める。** 画面を開いた時に一度だけ呼ぶ。
  ///
  /// 現行の `absence_loop.evolve_state` に当たる。押して進める仕掛けは置かない
  /// (交渉不能の原則1「受動的である」)。5分未満の再訪では何も起きない。
  void catchUp(Random rng, {DateTime? at}) {
    final now = at ?? DateTime.now();
    final last = lastSeenAt;
    // ── 予約した通知どおりに進めるか(機能の戦略 F4)──
    // 閉じるときに「新しい鳥が来る」と計算して通知を予約していたら、
    // **その通知の時刻を過ぎて開いたときだけ**、予約と同じ種・同じ条件で進める。
    // 通知に書いた鳥は必ず来ている(原則4: 嘘を知らせない)。
    // 予約が無い・通知より前に開いた・庭が変わっていたら、今までどおり。
    final plan = notice;
    notice = null;
    final usePlan = plan != null &&
        last != null &&
        last == plan.base &&
        plan.planted == planted.join(',') &&
        !now.isBefore(plan.notifyAt);
    // 庭のなじみ。**この回の到来にも効く**ように、進める前に数える。
    final todayKey = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    if (lastOpenDay != todayKey) {
      lastOpenDay = todayKey;
      openDays += 1;
    }
    lastTicks = 0;
    lastArrivals = [];
    lastDepartures = [];
    if (last != null && planted.isNotEmpty) {
      final r = _evolve(
        last: last,
        now: now,
        rng: usePlan ? Random(plan.seed) : rng,
        month: usePlan ? plan.month : now.month,
        scaleOpenDays: usePlan ? plan.openDays : openDays,
        itemsAt: usePlan ? plan.evalAt : null,
      );
      lastTicks = r.ticks;
      // 帰った子の名前を控えてから外す。来た鳥は、どの子が来たかを決める。
      lastDepartedName.clear();
      for (final b in r.departures) {
        final n = visitingName.remove(b);
        if (n != null) lastDepartedName[b] = n;
      }
      for (final b in r.arrivals) {
        visitingName.remove(b);
        final n = pickVisitor(b, rng);
        if (n != null) visitingName[b] = n;
      }
      visiting
        ..clear()
        ..addAll(r.residents);
      visitingName.removeWhere((b, _) => !visiting.contains(b));
      lastArrivals = r.arrivals;
      lastDepartures = r.departures;
      // 来てくれた記録(週の手紙の元)。core が決めた来訪だけ — 空の庭に置く1羽(`keepOneBird`)は
      // 来訪ではないので書かない。
      final dayStamp = dayKeyOf(now);
      for (final b in r.arrivals) {
        log.addVisit(b, dayStamp);
        // なかよし: その日はじめてなら +2、もう会えた日の2回目以降は +1(1日4点まで)。
        book.noteRepeat(b, dayStamp);
      }
      // 撹乱で倒れた植物を反映する。庭は痩せるが、記録は減らさない。
      lastLostPlants = r.lostPlants;
      lastDisturbances = r.disturbances;
      planted
        ..clear()
        ..addAll(r.plantedFinal);
      // 倒れた物は庭の絵からも消える(CEO 2026-12-13「嵐は何もなくなるでいい」)。残った物の場所は動かさない。
      syncPlantSpots();
      // 来た鳥は図鑑に載る(名前まで)。**近くで会うのは儀式を経てから。**
      // 「はじめまして」は**図鑑への新規登録かどうか**で見る(現行と同じ)。
      lastFirstTimers
        ..clear()
        ..addAll(r.arrivals.where((b) => !discovered.contains(b)));
      if (r.arrivals.isNotEmpty) {
        staleVisits = lastFirstTimers.isEmpty ? staleVisits + 1 : 0;
      }
      discovered.addAll(r.arrivals);
      // 姿を見た鳥は、「声だけ」の痕跡から外れる(カラー登録に進む)。
      heard.removeAll(r.arrivals);
      keepOneBird();
      // 声が聞こえた(到来には効かない痕跡。来訪の乱数には触れないので、来訪の結果は変わらない)。
      lastHeard = hearVoices(this, lastTicks, Random());
      // 長期の記録(初鳴き・来訪回数)。来訪を決めたあとに書き写すだけ。
      recordLongArrivals(r.arrivals, lastHeard, dayStamp);
      // いま庭にいる鳥の、実際につながっているもの(食物網の辺)を記録する。
      recordLinks(this, visiting, dayStamp);
    } else {
      lastHeard = [];
    }
    // 会った日数は**鳥ごとに**1日1カウント。いま庭にいる鳥ぶんだけ増える。
    final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    for (final b in visiting) {
      if (lastMetDay[b] != today) {
        lastMetDay[b] = today;
        birdDays[b] = (birdDays[b] ?? 0) + 1;
        if ((birdDays[b] ?? 0) == 1) firstMetDay.putIfAbsent(b, () => today);
        book.noteDay(b, today);
        book.noteFirst(b, firstMetDay[b]);
        book.checkMarks(b, birdDays[b] ?? 0, today);
      }
    }
    // 開いた日の植物の暦と、多様性の満開(書くだけ)。
    recordLongToday(now);
    // 初めて会ってから1年(その日を迎えたとき一度だけ)。
    for (final b in book.regs.keys.toList()) {
      book.checkMarks(b, birdDays[b] ?? 0, today);
    }
    lastBondEvents = book.takeEvents();
    settleSeeds(now);
    // **進んだときだけ時計を進める。**
    // 無条件に now を書くと、5分未満で開き直すたびに経過時間が消え、
    // 数分おきに開く人の庭には鳥が永遠に来なくなる(2026-08-18 に発覚)。
    // 初回(last == null)は基準が要るので必ず置く。
    // 3時間で1コマなので、**端数を持ち越す**(`core.pacedLastSeen`)。
    if (last == null) {
      lastSeenAt = now;
    } else if (lastTicks > 0) {
      lastSeenAt = core.pacedLastSeen(last, now, lastTicks);
    }
  }

  /// 庭に植わっているもの・土地ごとに覚えているものを「芽吹いた」ことにする(増えるだけ)。
  void _syncGrown() {
    pocket.grown.addAll(planted);
    for (final l in plantedByLand.values) {
      pocket.grown.addAll(l);
    }
  }

  /// たねを数える: 毎日ぶん・初めて会った鳥ぶん・記念の日。**開いた瞬間に一度**(`catchUp`)。
  /// 来訪の乱数・確率には触れない(たねは来訪の結果を見て渡すだけ)。
  void settleSeeds(DateTime now) {
    _syncGrown();
    var gain = pocket.accrue(now);
    gain += pocket.grantFirstVisits({...discovered, ...observed.keys});
    lastSeedGain = gain;
    lastMilestones = pocket.newMilestones(openDays);
  }

  /// 留守のぶんを進める計算。`catchUp` と通知の予約(`planNewBirdNotice`)が
  /// **同じものを使う**ために切り出した。中身は今までの `catchUp` と同じ。
  core.AbsenceResult _evolve({
    required DateTime last,
    required DateTime now,
    required Random rng,
    required int month,
    required int scaleOpenDays,
    DateTime? itemsAt,
  }) =>
      core.evolveWhileAway(
        plantedPlants: planted,
        biomeId: biomeId,
        month: month,
        residents: visiting.toSet(),
        lastSeenAt: last,
        now: now,
        rng: rng,
        plantsData: data.plants,
        insectsData: data.insects,
        birdsData: data.birds,
        biomes: data.biomes,
        seasonOffset: data.seasonOffset,
        placedFeatures: feeders,
        // 今日の道具。置いていなければ全部「効かない」値になるので、
        // 何も置いていない庭の確率は今までと1ビットも変わらない。
        arrivalBonusFn: core.makeArrivalBonusFn(
            itemPlacement, biomeId, data.birds, at: itemsAt),
        departureBonus: core.itemDepartureBonus(itemPlacement, at: itemsAt),
        baffled: core.isBaffleActive(itemPlacement, at: itemsAt),
        // ── ペース(CEO 2026-11-07。`core.pacing`)──
        // 3時間で1コマ・実時間に比例。全体と珍しさ・庭のなじみ・鳥の慣れ。
        tickCountFn: core.pacedTickCount,
        arrivalScaleFn: core.makeArrivalScaleFn(data.birds,
            openDays: scaleOpenDays, meets: observed),
      );

  /// **新しい鳥が来たら知らせる**ための予約(機能の戦略 F4、CEO 2026-11-18)。
  /// 開いているあいだは null。アプリを閉じるときに作り、開いたら消す。
  NewBirdNotice? notice;

  /// 新しい鳥の知らせを受け取るか。null = まだ聞いていない。
  /// **聞いて「お知らせする」を選んだ人にだけ**送る(原則1: 受動的である)。
  bool? noticeOptIn;

  /// 閉じる今、この先「図鑑に新しく載る鳥」が来るかを**本物の計算で**先に引く。
  ///
  /// 鳥が来るかは、開いたときに `catchUp` が決める(閉じているあいだは何も
  /// 動いていない)。そこで、くじの種をここで決めておき、同じ種で
  /// 1コマ後・2コマ後…と進めてみて、最初に新しい鳥が来るコマを探す。
  /// 開いたときに同じ種・同じ条件で進めれば、前半のコマは必ず同じになる
  /// (`evolveWhileAway` はコマを順に引くので、引く順が変わらない)。
  ///
  /// 決まりごと:
  ///  - 知らせるのは**最後に開いた日の翌日以降**だけ。1日に1回まで。
  ///  - 夜(21時〜8時)には鳴らさない。朝8時にずらす。来ていたことは変わらない。
  ///  - 庭に何も植えていなければ予約しない。
  NewBirdNotice? planNewBirdNotice({DateTime? now, Random? seeds}) {
    final last = lastSeenAt;
    if (last == null || planted.isEmpty) return null;
    final n = now ?? DateTime.now();
    final seed = (seeds ?? Random()).nextInt(1 << 31);
    final od = openDays + 1; // 翌日以降に開くので、なじみは1日ぶん進んでいる
    for (var k = 1; k <= core.kMaxTicksPerVisit; k++) {
      final tk = last.add(
          Duration(seconds: (k * core.kHoursPerTick * 3600).round()));
      if (!tk.isAfter(n)) continue;
      if (_dayKey(tk) == lastOpenDay) continue;
      final r = _evolve(
        last: last,
        now: tk,
        rng: Random(seed),
        month: tk.month,
        scaleOpenDays: od,
        itemsAt: tk,
      );
      final firsts = [
        for (final b in r.arrivals)
          if (!discovered.contains(b)) b
      ];
      if (firsts.isEmpty) continue;
      return NewBirdNotice(
        seed: seed,
        base: last,
        planted: planted.join(','),
        notifyAt: _daytime(tk),
        month: tk.month,
        openDays: od,
        evalAt: tk,
        birdId: firsts.first,
      );
    }
    return null;
  }

  static String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// 夜は鳴らさない。21時〜翌8時なら、翌朝8時(0時〜8時なら同じ日の8時)。
  static DateTime _daytime(DateTime t) {
    if (t.hour < 8) return DateTime(t.year, t.month, t.day, 8);
    if (t.hour >= 21) return DateTime(t.year, t.month, t.day + 1, 8);
    return t;
  }

  /// まだ来ていない鳥を呼ぶヒント(機能の戦略 F2)。図鑑ときょうの一羽で共通。
  ///
  /// 計算は `core.suggestForBird`(Python の `suggest_for_bird` と突き合わせ済み)を
  /// そのまま使う。**新しい判定は作らない**(原則4: 食物網どおりのことしか言わない)。
  /// 今の土地に来ない鳥・今は来られない鳥には何も言わない。
  ({String line, String? plantShort})? plantHintFor(String id) {
    final pref = ((data.birds[id] as Map?)?['biome_pref'] as List?) ?? const [];
    if (!pref.map((e) => '$e').contains(biomeId)) return null;
    final s = core.suggestForBird(
      targetBirdId: id,
      plantedPlants: planted,
      biomeId: biomeId,
      month: month,
      plantsData: data.plants,
      insectsData: data.insects,
      birdsData: data.birds,
      biomes: data.biomes,
      seasonOffset: data.seasonOffset,
    );
    if (s == null) return null;
    if (s.suggestions.isNotEmpty) {
      final p = s.suggestions.first;
      final plant = nameOf(data.plants[p.plantId], p.plantId);
      final icon = '${data.plants[p.plantId]?['icon'] ?? '🌱'}';
      final insect = p.insectId == null
          ? null
          : nameOf(data.insects[p.insectId!], p.insectId!);
      return (
        line: plantHintLine(plant, insect: insect),
        plantShort: '$icon $plant'
      );
    }
    if (s.currentProbability > 0) {
      return (line: plantHintWait(), plantShort: null);
    }
    return null;
  }

  // ── きょうの一羽(戦略 統合版 P1、CEO 2026-11-19)──
  // 答えても、鳥の来やすさ・会った回数・図鑑は**何も変えない**(水増ししない)。
  // 連続正解は数えない(途切れた人が離れる)。当てた日の合計だけ。

  /// 答えた日(`土地|日の番号`)。同じ日に二度は答えない。
  String? quizDay;

  /// その日に選んだ鳥。
  String? quizPick;

  /// 当てた日の合計。**減らない**。
  int quizCorrect = 0;

  /// きょうの一羽。**ちびドット・写真・録音の3つがそろう鳥**から選ぶ
  /// (2026-11-29「庭の見た目」§9。答え合わせは「ちびドット+本物の写真」、問いは本物の録音)。
  /// 材料は毎朝の動画(Python `tools/daily_bird.py`)と同じ3つ。大きい絵は見ない(Q1)。
  core.DailyBirdQuiz? dailyQuiz({DateTime? now}) => core.dailyBirdQuiz(
        day: now ?? DateTime.now(),
        biomeId: biomeId,
        birds: data.birds,
        biomes: data.biomes,
        seasonOffset: data.seasonOffset,
        eligible: dailyEligibleIds,
      );

  /// きょうの一羽の答えになれる鳥(土地と季節は問わない)。
  static Set<String> get dailyEligibleIds => core.dailyEligible(
      chibi: chibiDots.keys, photos: photoIds, recordings: recordingIds);

  static String _quizKey(core.DailyBirdQuiz q) => '${q.biomeId}|${q.dayIndex}';

  bool answeredToday(core.DailyBirdQuiz q) => quizDay == _quizKey(q);

  /// 答える。当たれば true。**同じ日に二度目は何もしない**。
  bool answerDaily(core.DailyBirdQuiz q, String pick) {
    if (answeredToday(q)) return quizPick == q.answer;
    quizDay = _quizKey(q);
    quizPick = pick;
    final ok = pick == q.answer;
    if (ok) quizCorrect += 1;
    return ok;
  }

  /// **戻ってきた庭を、空っぽにしない**(CEO 2026-11-17)。
  ///
  /// 6日ぶりに開いたら「スズメ、エナガは旅立っていきました」→「まだ誰も
  /// 来ていません」だった。戻ってきた人が最初に見るのが空の庭では、軸
  /// 「ドット絵の鳥が、本物の声で鳴く庭」が伝わらず、原則2「罰しない」にも近い。
  ///
  /// そこで、留守のあとに誰もいなければ、**植えたものと一番縁の深い鳥を1羽**
  /// 庭に置く。選ぶのは今の食物網での到来確率(`core.arrivalProbability`)が
  /// 一番高い鳥で、0 の鳥は選ばない(原則4: 食べるものが無い鳥は来ない)。
  /// **置くのは、会ったことのある鳥だけ**(「また来てくれた」)。CEO 2026-11-18 決定(案A)。
  /// 会ったことのない鳥を置くと、くじを経ずに図鑑が1種増える(35日かけて集める
  /// 設計を早める水増しになる)。会ったことのある鳥に、植えたものを食べる鳥が
  /// いなければ、庭は空のまま。
  ///
  /// 何も植えていない庭は空のまま —「植えると来る」が伝わるように。
  /// core(Python と突き合わせている計算)には手を入れない。
  void keepOneBird() {
    if (visiting.isNotEmpty || planted.isEmpty) return;
    final w = web;
    final raptors = chain.raptors;
    String? best;
    var bestKey = 0.0;
    for (final id in data.birds.keys) {
      final p = core
          .arrivalProbability(
              birdId: id,
              web: w,
              biomeId: biomeId,
              birdsData: data.birds,
              raptors: raptors)
          .probability;
      if (p <= 0 || !discovered.contains(id)) continue;
      if (p > bestKey) {
        bestKey = p;
        best = id;
      }
    }
    if (best == null) return;
    visiting.add(best);
    if (lastDepartures.contains(best)) {
      // 帰ったはずの子が残った。「旅立っていきました」から外す。
      lastDepartures = [for (final b in lastDepartures) if (b != best) b];
      final n = lastDepartedName.remove(best);
      if (n != null) visitingName[best] = n;
    } else {
      // 図鑑には既に載っている。「はじめまして」にはしない。
      lastArrivals = [...lastArrivals, best];
    }
  }

  // ── 保存 ──
  // セーブコードと同じキー名を使う(`toris_core` の saveKeys)。
  // 将来 Streamlit 版と行き来できるようにしておく。
  Map<String, dynamic> toState() => {
        'biome': biomeId,
        'planted': planted,
        'feeders': feeders,
        'residents': visiting.toSet(),
        'discovered': discovered,
        // Python 側は {count: n} の形。読む側は素の数も受けるが、書く形は揃える。
        'observed': {
          for (final e in observed.entries) e.key: {'count': e.value}
        },
        // Python 側 `_mark_met_today` と同じ形 {days, last}。
        // last を持たないと、同じ日にアプリを開き直すたびに二重に数えてしまう。
        'bird_days': {
          for (final e in birdDays.entries)
            e.key: {
              'days': e.value,
              'last': lastMetDay[e.key] ?? '',
              if (firstMetDay[e.key] != null) 'first': firstMetDay[e.key],
            }
        },
        'saved_at': core.isoSeconds(lastSeenAt ?? DateTime.now()),
      };

  void applyState(Map<String, dynamic> s) {
    biomeId = (s['biome'] as String?) ?? biomeId;
    planted
      ..clear()
      ..addAll(((s['planted'] as List?) ?? const []).map((e) => '$e'));
    feeders
      ..clear()
      ..addAll(((s['feeders'] as List?) ?? const []).map((e) => '$e'));
    visiting
      ..clear()
      ..addAll(((s['residents'] as Iterable?) ?? const []).map((e) => '$e'));

    // **図鑑と会った日数は必ず戻す。** 保存はしていたのに読み戻していなかったため、
    // アプリを閉じるたびに図鑑が白紙に戻っていた(交渉不能の原則2「罰しない」に反する)。
    discovered
      ..clear()
      ..addAll(((s['discovered'] as Iterable?) ?? const []).map((e) => '$e'));
    // ⚠️ **`eco_log` は読まない**(2026-09-22 に「なぜ来たか」を製品から
    // 外した)。古いセーブコードには `eco_log` が入っているが、
    // `save_code.dart` の `saveKeys` には残してあるので**読めて落ちない**。
    // 単に使わないだけ。SAVE_KEYS を触ると Python 版との互換が崩れる。
    birdDays.clear();
    lastMetDay.clear();
    firstMetDay.clear();
    final days = s['bird_days'];
    if (days is Map) {
      days.forEach((k, v) {
        // Python は {days, last}。素の数で書かれた古い保存も読めるようにする。
        if (v is Map) {
          birdDays['$k'] = (v['days'] as num?)?.toInt() ?? 0;
          final l = v['last'];
          if (l is String && l.isNotEmpty) lastMetDay['$k'] = l;
          final f = v['first'];
          if (f is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(f)) {
            firstMetDay['$k'] = f;
          }
        } else {
          birdDays['$k'] = (v as num?)?.toInt() ?? 0;
        }
      });
    }
    // 前回見た時刻。セーブコードの saved_at をそのまま使う
    // (現行も「離れていた時間」をこれで測っている)。
    // 読めなければ静かに null( と同じ)。
    lastSeenAt = core.parseIso(s['saved_at']) ?? lastSeenAt;
    observed.clear();
    final obs = s['observed'];
    if (obs is Map) {
      obs.forEach((k, v) {
        final n = v is Map ? v['count'] : v;
        observed['$k'] = (n as num?)?.toInt() ?? 0;
      });
    }
    // 常連さんを記録から起こす(前の版から来た人・引っ越しで戻した人。増やすだけで減らさない)。
    book.reconcile(
        birdDays: birdDays,
        observed: observed,
        firstMetDay: firstMetDay,
        lastMetDay: lastMetDay);
  }

  static const _key = 'toris_save';
  static const _tutorialKey = 'toris_tutorial_step';
  static const _itemKey = 'toris_garden_item';
  static const _claimKey = 'toris_item_claim_day';
  static const _openDaysKey = 'toris_open_days';
  static const _openDayKey = 'toris_last_open_day';
  static const _nicknamesKey = 'toris_nicknames';
  static const _visitingNameKey = 'toris_visiting_name';
  static const _hintsKey = 'toris_hints';
  static const _heardKey = 'toris_heard';
  static const _plantedByLandKey = 'toris_planted_by_land';
  static const _plantSpotsKey = 'toris_plant_spots';
  static const _plantedOnKey = 'toris_planted_on';
  static const _feedersByLandKey = 'toris_feeders_by_land';
  static const _staleKey = 'toris_stale_visits';
  static const _noticeKey = 'toris_new_bird_notice';
  static const _noticeOptKey = 'toris_new_bird_notice_on';
  static const _favoriteKey = 'toris_favorite';
  static const _seedsKey = 'toris_seeds';
  static const _logKey = 'toris_garden_log';
  static const _longKey = 'toris_long_record';
  static const _bookKey = 'toris_regulars';
  static const _quizDayKey = 'toris_quiz_day';
  static const _quizPickKey = 'toris_quiz_pick';
  static const _quizCorrectKey = 'toris_quiz_correct';

  /// その種に、あといくつ名前をつけられるか。
  int freeNameSlots(String birdId) =>
      core.nicknameSlots(observed[birdId] ?? 0) -
      (nicknames[birdId]?.length ?? 0);

  /// 名前をつけられるか(枠が1つ以上空いている)。
  bool canNickname(String birdId) => freeNameSlots(birdId) > 0;

  /// 来た子を決める。名前のある子それぞれと「名前のない子」を同じ重みで引く
  /// (名前が2つなら 1/3 ずつ)。名前のない子なら null。
  String? pickVisitor(String birdId, Random rng) {
    final names = nicknames[birdId] ?? const <String>[];
    if (names.isEmpty) return null;
    final i = rng.nextInt(names.length + 1);
    return i < names.length ? names[i] : null;
  }

  /// 画面に出す名前。名前のある子なら「ルリツグミのピョンタ」、なければ種名。
  String labelFor(String birdId) {
    final species = nameOf(data.birds[birdId], birdId);
    // 名前のある子(旧「最大3羽」)が先。無ければ**常連さんの名前**(issue #74。その種の姿は一羽に託している)。
    final n = visitingName[birdId] ??
        lastDepartedName[birdId] ??
        ((nicknames[birdId]?.isEmpty ?? true) ? book.nameOf(birdId) : null);
    return n == null ? species : individualLabel(species, n);
  }

  /// 名前を足す。枠が無ければ何もしない。12文字まで。
  void addNickname(String birdId, String name) {
    final n = name.trim();
    if (n.isEmpty || !canNickname(birdId)) return;
    (nicknames[birdId] ??= []).add(n.length > 12 ? n.substring(0, 12) : n);
  }

  /// 名前を変える / 外す(空なら外す)。
  void renameNickname(String birdId, String oldName, String name) {
    final list = nicknames[birdId];
    if (list == null) return;
    final i = list.indexOf(oldName);
    if (i < 0) return;
    final n = name.trim();
    if (n.isEmpty) {
      list.removeAt(i);
      if (list.isEmpty) nicknames.remove(birdId);
      if (visitingName[birdId] == oldName) visitingName.remove(birdId);
    } else {
      final v = n.length > 12 ? n.substring(0, 12) : n;
      list[i] = v;
      if (visitingName[birdId] == oldName) visitingName[birdId] = v;
    }
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    // 植える場所を、いま植えているものに合わせてから書く(引っ越しで戻した直後も)。
    syncPlantSpots();
    await p.setString(_key, core.encodeCurrentState(toState()));
    await p.setInt(_tutorialKey, tutorialStep);
    final it = itemPlacement;
    if (it == null) {
      await p.remove(_itemKey);
    } else {
      await p.setString(_itemKey,
          '${it.itemId}|${core.isoSeconds(it.placedAt)}');
    }
    final d = lastItemClaimDay;
    if (d == null) {
      await p.remove(_claimKey);
    } else {
      await p.setString(_claimKey, d);
    }
    await p.setInt(_openDaysKey, openDays);
    final od = lastOpenDay;
    if (od != null) await p.setString(_openDayKey, od);
    await p.setString(_nicknamesKey, jsonEncode(nicknames));
    await p.setString(_visitingNameKey, jsonEncode(visitingName));
    await p.setStringList(_hintsKey, shownHints.toList());
    await p.setStringList(_heardKey, heard.toList());
    await p.setInt(_staleKey, staleVisits);
    await p.setString(_plantedByLandKey, jsonEncode(plantedByLand));
    await p.setString(_plantSpotsKey, jsonEncode(plantSpotsByLand));
    await p.setString(_plantedOnKey, jsonEncode(plantedOn));
    await p.setString(_feedersByLandKey, jsonEncode(feedersByLand));
    final nb = notice;
    if (nb == null) {
      await p.remove(_noticeKey);
    } else {
      await p.setString(_noticeKey, jsonEncode(nb.toJson()));
    }
    final qd = quizDay;
    if (qd != null) await p.setString(_quizDayKey, qd);
    final qp = quizPick;
    if (qp != null) await p.setString(_quizPickKey, qp);
    await p.setInt(_quizCorrectKey, quizCorrect);
    _syncGrown();
    await p.setString(_seedsKey, pocket.toJsonString());
    final fav = favorite;
    if (fav == null) {
      await p.remove(_favoriteKey);
    } else {
      await p.setString(_favoriteKey, fav);
    }
    await p.setString(_logKey, log.toJsonString());
    await p.setString(_longKey, longRec.toJsonString());
    await p.setString(_bookKey, book.toJsonString());
    final on = noticeOptIn;
    if (on == null) {
      await p.remove(_noticeOptKey);
    } else {
      await p.setBool(_noticeOptKey, on);
    }
  }

  Future<void> restore() async {
    final p = await SharedPreferences.getInstance();
    tutorialStep = p.getInt(_tutorialKey) ?? 0;
    lastItemClaimDay = p.getString(_claimKey);
    openDays = p.getInt(_openDaysKey) ?? 0;
    shownHints
      ..clear()
      ..addAll(p.getStringList(_hintsKey) ?? const []);
    heard
      ..clear()
      ..addAll(p.getStringList(_heardKey) ?? const []);
    staleVisits = p.getInt(_staleKey) ?? 0;
    noticeOptIn = p.getBool(_noticeOptKey);
    quizDay = p.getString(_quizDayKey);
    quizPick = p.getString(_quizPickKey);
    quizCorrect = p.getInt(_quizCorrectKey) ?? 0;
    favorite = p.getString(_favoriteKey);
    final seedsRaw = p.getString(_seedsKey);
    final saved = SeedPocket.fromJsonString(seedsRaw);
    pocket = saved ?? SeedPocket();
    _pocketIsNew = saved == null;
    log = GardenLog.fromJsonString(p.getString(_logKey));
    longRec = LongRecord.fromJsonString(p.getString(_longKey));
    // 常連さんの台帳。無ければ(前の版から来た人)、applyState の最後で記録から起こす。
    book = RegularBook.fromJsonString(p.getString(_bookKey)) ?? RegularBook();
    try {
      final raw = p.getString(_noticeKey);
      notice = raw == null
          ? null
          : NewBirdNotice.fromJson(
              (jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      notice = null; // 読めなければ予約なし(今までどおり進むだけ)
    }
    try {
      final raw = p.getString(_plantedByLandKey);
      if (raw != null) {
        plantedByLand.clear();
        (jsonDecode(raw) as Map).forEach((k, v) {
          if (v is List) plantedByLand['$k'] = [for (final x in v) '$x'];
        });
      }
    } catch (_) {}
    try {
      final raw = p.getString(_plantedOnKey);
      if (raw != null) {
        plantedOn.clear();
        (jsonDecode(raw) as Map).forEach((k, v) {
          if (v is String) plantedOn['$k'] = v;
        });
      }
    } catch (_) {}
    try {
      final raw = p.getString(_plantSpotsKey);
      if (raw != null) {
        plantSpotsByLand.clear();
        (jsonDecode(raw) as Map).forEach((land, m) {
          if (m is! Map) return;
          plantSpotsByLand['$land'] = {
            for (final e in m.entries)
              if (e.value is num) '${e.key}': (e.value as num).toInt(),
          };
        });
      }
    } catch (_) {
      // 読めなければ覚えていないだけ(植えた順に決め直す)。
    }
    try {
      final raw = p.getString(_feedersByLandKey);
      if (raw != null) {
        feedersByLand.clear();
        (jsonDecode(raw) as Map).forEach((k, v) {
          if (v is List) feedersByLand['$k'] = [for (final x in v) '$x'];
        });
      }
    } catch (_) {
      // 読めなければ覚えていないだけ(どちらの土地も開放型から)。
    }
    lastOpenDay = p.getString(_openDayKey);
    try {
      final raw = p.getString(_nicknamesKey);
      if (raw != null) {
        nicknames.clear();
        (jsonDecode(raw) as Map).forEach((k, v) {
          // 2.0.7 の開発中は1種1つ(文字列)だった。どちらの形も読む。
          final list = v is List ? [for (final x in v) '$x'] : ['$v'];
          if (list.isNotEmpty) nicknames['$k'] = list.take(core.kMaxNicknames).toList();
        });
      }
      final vn = p.getString(_visitingNameKey);
      if (vn != null) {
        visitingName
          ..clear()
          ..addAll((jsonDecode(vn) as Map).map((k, v) => MapEntry('$k', '$v')));
      }
    } catch (_) {
      // 読めなければ名前なしで続ける(落ちない)。
    }
    final raw = p.getString(_itemKey);
    if (raw != null) {
      final i = raw.indexOf('|');
      final at = i < 0 ? null : DateTime.tryParse(raw.substring(i + 1));
      // 期限切れは読んだ時点で捨てる(切れたものを持ち歩かない)。
      if (at != null) {
        final placed = core.placeItem(raw.substring(0, i), now: at);
        if (core.itemIsActive(placed)) itemPlacement = placed;
      }
    }
    final code = p.getString(_key);
    if (code == null) {
      settleFeeders();
      // 推しは、図鑑に載っている鳥だけ(外れるだけ。何も失わない)。
      if (favorite != null && !canFavorite(this, favorite!)) favorite = null;
      _adoptExistingForSeeds();
      return;
    }
    final s = core.decodeSave(code);
    if (s != null) applyState(s);
    // 餌台を土地の決まりに(空なら開放型。かご型はそのまま。京都も 2026-12-13 から同じ)。
    // ⚠️ `applyState` の中ではやらない — 状態の往復(書いたものがそのまま読み戻せる)を崩さないため。
    settleFeeders();
    // 植える場所(覚えている場所はそのまま。覚えていない物は植えた順に)。同じ理由で applyState の外で。
    syncPlantSpots();
    // **前の版から使っている人の通った日数を埋める。** 数え始めたのは 2.0.7 からなので、
    // そのままだと何週間も使ってきた人が「1日目」から始まる。会った日数(鳥ごと)の
    // 最大は、少なくともその日数は開いていた証拠になる。増やすだけで減らさない。
    if (birdDays.isNotEmpty) {
      final most = birdDays.values.reduce((a, b) => a > b ? a : b);
      if (most > openDays) openDays = most;
    }
    // **既に庭がある人には案内しない。** セーブコードで移してきた人や、
    // 前の版から使っている人に、いまさら「土地を選びましょう」は失礼。
    if (planted.isNotEmpty || discovered.isNotEmpty) {
      tutorialStep = core.kTutorialSteps;
    }
    // 推しは、図鑑に載っている鳥だけ(読めない・載っていない記録は外すだけ。何も失わない)。
    final fav = favorite;
    if (fav != null && !canFavorite(this, fav)) favorite = null;
    _adoptExistingForSeeds();
  }

  bool _pocketIsNew = false;

  /// **前の版から使っている人が、たねで困らない**ための引き継ぎ(初めてポケットができたときだけ)。
  ///  - いま植えている物・土地ごとに覚えている物は「芽吹いた」(取り除いても植え直しは無料)。
  ///  - もう会った鳥は「初めて会った」たねを渡さない(過去ぶんを遡って渡さない = 二重にならない)。
  ///  - もう過ぎた記念の日は静かに済みにする(開いた途端に3つ並ばない)。
  ///  - たねは [kSeedStart] 個(`SeedPocket` の既定)。
  /// 以後は普通に数える。
  void _adoptExistingForSeeds() {
    _syncGrown();
    if (!_pocketIsNew) return;
    _pocketIsNew = false;
    pocket.firstRewarded.addAll({...discovered, ...observed.keys});
    for (final m in kMilestoneDays) {
      if (openDays >= m) pocket.milestones.add(m);
    }
  }
}

/// 新しい鳥の知らせの予約(機能の戦略 F4)。`Garden.planNewBirdNotice` が作る。
class NewBirdNotice {
  /// くじの種。開いたときに同じ種で進める。
  final int seed;

  /// 予約したときの「前回見た時刻」。これがずれていたら使わない。
  final DateTime base;

  /// 予約したときに植えていたもの。変わっていたら使わない。
  final String planted;

  /// 知らせる時刻。これより前に開いたら、予約は使わない。
  final DateTime notifyAt;

  /// 予約の計算に使った月・開いた日数・道具を見る時刻。開いたときも同じ値で進める。
  final int month;
  final int openDays;
  final DateTime evalAt;

  /// 知らせる鳥(図鑑に新しく載る鳥)。
  final String birdId;

  const NewBirdNotice({
    required this.seed,
    required this.base,
    required this.planted,
    required this.notifyAt,
    required this.month,
    required this.openDays,
    required this.evalAt,
    required this.birdId,
  });

  Map<String, dynamic> toJson() => {
        'seed': seed,
        'base': base.toIso8601String(),
        'planted': planted,
        'notifyAt': notifyAt.toIso8601String(),
        'month': month,
        'openDays': openDays,
        'evalAt': evalAt.toIso8601String(),
        'birdId': birdId,
      };

  factory NewBirdNotice.fromJson(Map<String, dynamic> j) => NewBirdNotice(
        seed: (j['seed'] as num).toInt(),
        base: DateTime.parse('${j['base']}'),
        planted: '${j['planted']}',
        notifyAt: DateTime.parse('${j['notifyAt']}'),
        month: (j['month'] as num).toInt(),
        openDays: (j['openDays'] as num).toInt(),
        evalAt: DateTime.parse('${j['evalAt']}'),
        birdId: '${j['birdId']}',
      );
}
