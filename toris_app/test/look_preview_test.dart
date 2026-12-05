/// 「庭の見た目」A(鳥の絵)と F(本物の写真)の画面を **PNG に描き出す**。
/// 2026-11-29 から、庭の枝の鳥と、きょうの一羽の答え合わせは**ちびドット**
/// (Pixel 6a の倍率 2.625 で描くので、1ドット=5物理px のまま見える)。
/// 庭の下には虫のアイコン(種名を出さない)も描く。
/// 見た目を、端末なしで見るための道具(`scene_preview_test.dart` と同じ流儀)。
///
///     flutter test test/look_preview_test.dart
///
/// `build/preview/look_*.png` に出る。**判定はしない**(絵の良し悪しは人が見る)。
/// 描けずに落ちたら、それは不具合。
///
/// ⚠️ 文字はテスト環境のフォントで出る(端末の字体ではない)。Windows に
/// Noto Sans JP があれば読み込んで使う。絵文字(📷 🎙 ★)は □ になることがある。
/// 絵文字と字体の見え方だけは実機で見ること。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/credits.dart';
import 'package:toris_app/garden/chibi.dart';
import 'package:toris_app/garden/daily_bird_card.dart';
import 'package:toris_app/garden/garden_page.dart' show GardenInsects;
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/guide_page.dart';
import 'package:toris_app/garden/tree_scene.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_app/ui/bird_mark.dart';
import 'package:toris_app/ui/theme.dart';

import 'garden_scene_fixture.dart' show loadScene;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

/// 画面の字体。**名前を付けて読み込み、テーマから当てる**(名前の無い文字は
/// テストの字体=四角になるため)。絵文字は Segoe UI Symbol で白黒の形だけ出る。
const _font = 'PreviewJP';
const _symbols = 'PreviewSym';

Future<void> _loadFonts(WidgetTester tester) async {
  for (final (family, path) in [
    (_font, 'C:/Windows/Fonts/NotoSansJP-VF.ttf'),
    (_symbols, 'C:/Windows/Fonts/seguisym.ttf'),
  ]) {
    final f = File(path);
    if (!f.existsSync()) continue;
    final bytes = f.readAsBytesSync();
    await tester.runAsync(() async {
      final loader = FontLoader(
        family,
      )..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
      await loader.load();
    });
  }
}

/// アプリのテーマに、読み込んだ字体を当てたもの(見た目の確認用。アプリは変えない)。
ThemeData _theme() {
  final base = buildTheme();
  TextStyle? f(TextStyle? s) =>
      s?.copyWith(fontFamily: _font, fontFamilyFallback: const [_symbols]);
  return base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: _font,
      fontFamilyFallback: const [_symbols],
    ),
    primaryTextTheme: base.primaryTextTheme.apply(
      fontFamily: _font,
      fontFamilyFallback: const [_symbols],
    ),
    appBarTheme: base.appBarTheme.copyWith(
      titleTextStyle: f(base.appBarTheme.titleTextStyle),
    ),
    chipTheme: base.chipTheme.copyWith(
      labelStyle: f(base.chipTheme.labelStyle),
      secondaryLabelStyle: f(base.chipTheme.secondaryLabelStyle),
    ),
  );
}

final _key = GlobalKey();

/// 使う画像を、**画面を建てる前に**本物の非同期で読み込んで画像の置き場に入れる。
/// テストの偽の時計の中で読ませると、読み終わらずに空白で写る
/// (建ててから読ませると、偽の時計側の待ちに捕まって止まることがある)。
Future<void> _preload(
  WidgetTester tester,
  Iterable<String> paths, {
  int? cacheWidth,
}) async {
  imageCache.maximumSizeBytes = 1 << 30;
  await tester.runAsync(() async {
    for (final p in paths) {
      if (!File(p).existsSync()) continue;
      ImageProvider provider = AssetImage(p);
      if (cacheWidth != null) {
        provider = ResizeImage(provider, width: cacheWidth);
      }
      final done = Completer<void>();
      final stream = provider.resolve(ImageConfiguration(bundle: rootBundle));
      late final ImageStreamListener l;
      l = ImageStreamListener(
        (_, _) {
          if (!done.isCompleted) done.complete();
          stream.removeListener(l);
        },
        onError: (e, _) {
          if (!done.isCompleted) done.complete();
        },
      );
      stream.addListener(l);
      await done.future;
    }
  });
}

List<String> _allArt() => [
  for (final f in Directory('assets/sprites').listSync())
    if (f.path.endsWith('.png')) 'assets/sprites/${f.uri.pathSegments.last}',
  for (final f in Directory('assets/photos').listSync())
    if (f.path.endsWith('.webp')) 'assets/photos/${f.uri.pathSegments.last}',
];

/// 画面いっぱいを描き出す。[pixelRatio] は端末の倍率と同じにする
/// (ちびドットは端末の倍率で物理pxにそろえて描くので)。
Future<void> _shoot(WidgetTester tester, String name,
    {double pixelRatio = 2.0}) async {
  await tester.pump();
  final boundary =
      _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/preview')..createSync(recursive: true);
    File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Widget _app(Widget home) => RepaintBoundary(
  key: _key,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: _theme(),
    home: home,
  ),
);

void _phone(WidgetTester tester, {double h = 900, double dpr = 2.0}) {
  tester.view.physicalSize = Size((412 * dpr).roundToDouble(), h * dpr);
  tester.view.devicePixelRatio = dpr;
}

/// Pixel 6a の倍率(1080 / 411.43)。
const _pixel6a = 2.625;

void main() {
  final data = GardenData(
    _j('birds'),
    _j('plants'),
    _j('insects'),
    _j('biomes'),
    _j('season_offset'),
    _j('predators'),
  );
  final rawPhotos = File('assets/data/photo_credits.json').readAsStringSync();

  setUpAll(() async {
    Garden.spriteIds = {
      for (final f in Directory('assets/sprites').listSync())
        if (f.path.endsWith('.png') && !f.path.endsWith('_detail.png'))
          f.uri.pathSegments.last.replaceAll('.png', ''),
    };
    Garden.detailIds = {
      for (final f in Directory('assets/sprites').listSync())
        if (f.path.endsWith('_detail.png'))
          f.uri.pathSegments.last.replaceAll('_detail.png', ''),
    };
    Garden.chibiDots = {
      for (final f in Directory('assets/sprites/chibi').listSync())
        if (f.path.endsWith('.png'))
          f.uri.pathSegments.last.replaceAll('.png', ''):
              pngSize(File(f.path).readAsBytesSync())!,
    };
    setPhotoCreditsForTest(parsePhotoCredits(rawPhotos));
    setCreditsForTest(
      parseBirdCredits(File('assets/birds/_credits.json').readAsStringSync()),
    );
    registerSpeciesNames(data.birds);
  });
  tearDown(() => L10n.lang.value = Lang.en);

  PerchedBird perch(String id, String depth) => PerchedBird(
    id: id,
    english: '${(data.birds[id] as Map)['english']}',
    depth: depth,
    chibi: 'assets/sprites/chibi/$id.png',
    dots: Garden.chibiDots[id],
    data: (data.birds[id] as Map).cast<String, dynamic>(),
  );

  testWidgets('庭の絵の上のちびドット(京都・シャーロット)と、チップ・虫のアイコン', (tester) async {
    _phone(tester, h: 1000, dpr: _pixel6a);
    addTearDown(tester.view.reset);
    await _loadFonts(tester);
    await _preload(tester, [
      ..._allArt(),
      for (final f in Directory('assets/sprites/chibi').listSync())
        if (f.path.endsWith('.png'))
          'assets/sprites/chibi/${f.uri.pathSegments.last}',
      'assets/garden/satoyama.jpg',
      'assets/garden/backyard.jpg',
      'assets/sprites/animals/squirrel.png',
      'assets/sprites/animals/hawk.png',
    ]);
    for (final (name, land, birds) in [
      (
        'look_garden_kyoto',
        'kyoto',
        [
          perch('mejiro', 'b1'),
          perch('shijukara', 'b2'),
          perch('enaga', 'b3'),
          perch('aosagi', 'b3'),
        ],
      ),
      (
        'look_garden_charlotte',
        'charlotte',
        [
          perch('northern_cardinal', 'b1'),
          perch('tufted_titmouse', 'b2'),
          perch('blue_jay', 'b3'),
          perch('pileated_woodpecker', 'b3'),
        ],
      ),
      (
        // 儀式の始まり: 土地でいちばん大きい4羽が、全員奥の枝に。
        'look_garden_kyoto_far4',
        'kyoto',
        [
          perch('aosagi', 'b3'),
          perch('hashibuto', 'b3'),
          perch('hiyodori', 'b3'),
          perch('isohiyodori', 'b3'),
        ],
      ),
    ]) {
      final g = Garden(data, biomeId: land)..settleFeeders();
      await tester.pumpWidget(
        _app(
          Scaffold(
            backgroundColor: kBg,
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                // 庭の絵は幅いっぱい(garden_page.dart と同じ。下の一覧だけ左右 20 の余白)。
                // 動きは止める(跳んでいる途中を写さない)。
                Builder(
                  builder: (ctx) => MediaQuery(
                    data: MediaQuery.of(ctx).copyWith(disableAnimations: true),
                    child: TreeScene(
                      scene: loadScene(g.sceneName!),
                      birds: birds,
                      bound: g.landBirdBound,
                      hasSquirrel: g.sceneAnimals.squirrel,
                      hasRaptor: g.sceneAnimals.hawk,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  const SizedBox(height: 12),
                  // 庭の下の「いま来ている鳥」のチップ(garden_page.dart と同じ作り)。
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final b in [...birds.map((e) => e.id), 'kogera'])
                        ActionChip(
                          // garden_page.dart の _birdAvatar と同じ(64px の絵、無ければ代役)。
                          avatar: Garden.spriteIds.contains(b)
                              ? Image.asset(
                                  'assets/sprites/$b.png',
                                  filterQuality: FilterQuality.none,
                                )
                              : BirdMark.forBird(
                                  (data.birds[b] as Map).cast<String, dynamic>(),
                                  size: 20,
                                ),
                          label: Text('${(data.birds[b] as Map)['english']}'),
                          onPressed: () {},
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // 虫(種名を出さない。garden_page.dart と同じ部品)。
                  Text(
                    t('Insects'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: kSub,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const GardenInsects(5),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _shoot(tester, name, pixelRatio: _pixel6a);
    }
  });

  testWidgets('A: 図鑑の一覧(来ただけの鳥は小さい絵)', (tester) async {
    _phone(tester);
    addTearDown(tester.view.reset);
    final g = Garden(data, biomeId: 'kyoto')
      ..discovered.addAll(['mejiro', 'enaga', 'kogera']);
    await _loadFonts(tester);
    await _preload(tester, _allArt());
    await tester.pumpWidget(_app(GuidePage(garden: g)));
    await tester.pumpAndSettle();
    for (final id in ['enaga', 'kogera']) {
      await tester.tap(find.text(nameOf(data.birds[id], id)).first);
      await tester.pumpAndSettle();
    }
    await _shoot(tester, 'look_guide_list');
  });

  for (final lang in Lang.values) {
    testWidgets('F: 図鑑の会った鳥の詳細(${lang.name})', (tester) async {
      L10n.lang.value = lang;
      _phone(tester, h: 1000);
      addTearDown(tester.view.reset);
      final g = Garden(data, biomeId: 'kyoto')
        ..discovered.add('mejiro')
        ..observed['mejiro'] = 3;
      await _loadFonts(tester);
      await _preload(tester, _allArt());
      await tester.pumpWidget(_app(GuidePage(garden: g)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(nameOf(data.birds['mejiro'], 'mejiro')).first);
      await tester.pumpAndSettle();
      await _shoot(tester, 'look_guide_detail_${lang.name}');
    });

    testWidgets('きょうの一羽の答え合わせ: ちびドット+写真(${lang.name})', (tester) async {
      L10n.lang.value = lang;
      _phone(tester, dpr: _pixel6a);
      addTearDown(tester.view.reset);
      final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
      final q = g.dailyQuiz(now: DateTime(2026, 11, 29))!;
      await _loadFonts(tester);
      await _preload(tester, [
        ..._allArt(),
        for (final f in Directory('assets/sprites/chibi').listSync())
          if (f.path.endsWith('.png'))
            'assets/sprites/chibi/${f.uri.pathSegments.last}',
      ]);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Center(child: DailyBirdCard(g, onChanged: () async {})),
          ),
        ),
      );
      await tester.tap(find.text(t("🎧 Today's bird")));
      await tester.pumpAndSettle();
      // 今日の日付で出る問題に答える(画面の答えは今日の鳥)。
      final today = g.dailyQuiz()!;
      await tester.tap(
        find.text(nameOf(data.birds[today.answer], today.answer)),
      );
      await tester.pumpAndSettle();
      expect(q.answer, isNotEmpty);
      await _shoot(tester, 'look_daily_${lang.name}', pixelRatio: _pixel6a);
    });

    testWidgets('F: 写真のクレジット(${lang.name})', (tester) async {
      L10n.lang.value = lang;
      _phone(tester);
      addTearDown(tester.view.reset);
      await _loadFonts(tester);
      await _preload(
        tester,
        _allArt().where((p) => p.endsWith('.webp')),
        cacheWidth: 112,
      );
      await tester.pumpWidget(
        _app(
          PhotoCreditsPage(
            birds: data.birds,
            known: {
              'mejiro',
              'enaga',
              'shijukara',
              'suzume',
              'northern_cardinal',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _shoot(tester, 'look_credits_${lang.name}');
    });
  }
}
