/// 本物の写真(「庭の見た目」F、CEO 2026-11-29)。「この子は、本物はこう」。
///
/// 受け入れ基準(企画部 `2026-11-29_庭の見た目_仕様と受け入れ基準.md` と同じもの):
///  F1 写真は Commons の CC0・PD・CC BY・CC BY-SA だけ。NC・ND・不明は入らない
///     (**ここで止まる**)。video_ok は CC0・PD・CC BY のときだけ
///  F2 写真に撮影者・ライセンス・出典が1行で出る。クレジット画面に全写真の一覧(縮小の旨も)
///  F3 図鑑(近くで会った鳥)と、きょうの一羽の答え合わせで、ドット絵の隣に写真。英語・日本語
///     (2026-11-29 §9: きょうの一羽のドット絵は**ちびドット**。図鑑は大きい絵のまま)
///  F5 写真が無い種は今までどおりの表示(落ちない)。きょうの一羽は §9 Q4 で
///     「写真が無い鳥は候補に入らない」になった(答え合わせには必ず写真がある)
///
/// 写真を選ぶのは `tools/photo_fetch.py`。そちらの `--check` も同じことを見るが、
/// **回さなければ無いのと同じ**なので、ここ(flutter test。監査が回す)でも見る。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/credits.dart';
import 'package:toris_app/garden/chibi.dart';
import 'package:toris_app/garden/daily_bird_card.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/guide_page.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

/// 受け取るライセンス。**これ以外は入れない**(アプリには広告がある = 商用)。
final _allowed = RegExp(
  r'^(CC0|Public domain|CC BY(-SA)? \d\.\d( [A-Za-z]{2,3})?)$',
);

/// 動画に使ってよいのは CC0・PD・CC BY だけ(BY-SA は使った動画全体に継承がかかる)。
bool _videoOk(String license) =>
    license == 'CC0' ||
    license == 'Public domain' ||
    license.startsWith('CC BY ');

void main() {
  final raw = File('assets/data/photo_credits.json').readAsStringSync();
  final credits = (jsonDecode(raw) as Map).cast<String, dynamic>();
  final data = GardenData(
    _j('birds'),
    _j('plants'),
    _j('insects'),
    _j('biomes'),
    _j('season_offset'),
    _j('predators'),
  );

  setUpAll(() {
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
  });
  setUp(() {
    setPhotoCreditsForTest(parsePhotoCredits(raw));
    // きょうの一羽の候補の材料(録音)。
    setCreditsForTest(parseBirdCredits(
        File('assets/birds/_credits.json').readAsStringSync()));
    L10n.lang.value = Lang.en;
  });
  tearDown(() => L10n.lang.value = Lang.en);

  group('写真とクレジット(F1)', () {
    test('写真とクレジットが1対1で、どれも種データにある鳥', () {
      final files = {
        for (final f in Directory('assets/photos').listSync())
          if (f.path.endsWith('.webp'))
            f.uri.pathSegments.last.replaceAll('.webp', ''),
      };
      expect(files, isNotEmpty);
      expect(files, credits.keys.toSet(), reason: '写真だけ / クレジットだけ、がある');
      expect(
        data.birds.keys.toSet().containsAll(files),
        isTrue,
        reason: '種データに無い鳥の写真: ${files.difference(data.birds.keys.toSet())}',
      );
    });

    test('ライセンスは Commons の CC0・PD・CC BY・CC BY-SA だけ(NC・ND・不明は入らない)', () {
      for (final e in credits.entries) {
        final c = (e.value as Map).cast<String, dynamic>();
        final lic = '${c['license']}';
        expect(
          _allowed.hasMatch(lic),
          isTrue,
          reason: '${e.key}: 受け取らないライセンス "$lic"',
        );
        final words = lic.toUpperCase().split(RegExp(r'[\s\-/]+'));
        expect(
          words.contains('NC') || words.contains('ND'),
          isFalse,
          reason: '${e.key}: 非営利のみ・改変禁止は使えない("$lic")',
        );
        expect(
          '${c['file_page_url']}',
          startsWith('https://commons.wikimedia.org/wiki/File:'),
          reason: '${e.key}: 出典は Commons のファイルの頁',
        );
        expect('${c['author']}'.trim(), isNotEmpty, reason: '${e.key}: 撮影者が空');
        if (lic.startsWith('CC')) {
          expect(
            '${c['license_url']}',
            startsWith('https://'),
            reason: '${e.key}: ライセンスの URL',
          );
        }
        expect(c['resized'], isTrue, reason: '${e.key}: 縮小の旨');
      }
    });

    test('video_ok は CC0・PD・CC BY のときだけ true(BY-SA は動画に使わない)', () {
      for (final e in credits.entries) {
        final c = (e.value as Map).cast<String, dynamic>();
        expect(
          c['video_ok'],
          _videoOk('${c['license']}'),
          reason: '${e.key}: ${c['license']} なのに video_ok=${c['video_ok']}',
        );
      }
    });

    test('写真は WebP で、長辺 640px 以下', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      for (final id in credits.keys) {
        final b = File('assets/photos/$id.webp').readAsBytesSync();
        expect(String.fromCharCodes(b.sublist(0, 4)), 'RIFF', reason: id);
        expect(String.fromCharCodes(b.sublist(8, 12)), 'WEBP', reason: id);
        final codec = await ui.instantiateImageCodec(b);
        final img = (await codec.getNextFrame()).image;
        final long = img.width > img.height ? img.width : img.height;
        expect(
          long,
          lessThanOrEqualTo(640),
          reason: '$id ${img.width}x${img.height}',
        );
        expect(long, greaterThanOrEqualTo(400), reason: '$id が小さすぎる');
      }
    });

    test('撮影者・ライセンス・出典のどれかが欠けた写真は、読み込まない', () {
      final m = parsePhotoCredits(
        jsonEncode({
          'a': {
            'author': 'X',
            'license': 'CC BY 4.0',
            'file_page_url': 'https://c',
          },
          'b': {
            'author': '',
            'license': 'CC BY 4.0',
            'file_page_url': 'https://c',
          },
          'c': {'author': 'X', 'license': '', 'file_page_url': 'https://c'},
          'd': {'author': 'X', 'license': 'CC BY 4.0'},
        }),
      );
      expect(m.keys, ['a']);
    });
  });

  group('写真の1行(F2)', () {
    test('「📷 Photo: 撮影者 · ライセンス · Wikimedia Commons」。日本語は「写真」。無い種は null', () {
      setPhotoCreditsForTest({
        'mejiro': const PhotoCredit(
          'Laitche',
          'CC BY-SA 4.0',
          'https://creativecommons.org/licenses/by-sa/4.0',
          'https://commons.wikimedia.org/wiki/File:X.jpg',
        ),
      });
      expect(
        photoCreditLine('mejiro'),
        '📷 Photo: Laitche · CC BY-SA 4.0 · Wikimedia Commons',
      );
      L10n.lang.value = Lang.ja;
      expect(
        photoCreditLine('mejiro'),
        '📷 写真: Laitche · CC BY-SA 4.0 · Wikimedia Commons',
      );
      expect(photoCreditLine('no_such_bird'), isNull);
      expect(photoPathFor('no_such_bird'), isNull);
    });
  });

  group('図鑑(F3・F5)', () {
    Future<void> pump(WidgetTester tester, Garden g) async {
      tester.view.physicalSize = const Size(1080, 40000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: GuidePage(garden: g)));
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester, Garden g, String id) async {
      await tester.tap(find.text(nameOf(data.birds[id], id)).first);
      await tester.pumpAndSettle();
    }

    for (final lang in Lang.values) {
      testWidgets('近くで会った鳥は、ドット絵の下に写真と1行が出る(${lang.name})', (tester) async {
        L10n.lang.value = lang;
        final id = credits.keys.firstWhere((b) => Garden.detailIds.contains(b));
        final g = Garden(data, biomeId: 'kyoto')
          ..discovered.add(id)
          ..observed[id] = 3;
        await pump(tester, g);
        await open(tester, g, id);
        expect(find.byKey(ValueKey('photo_$id')), findsOneWidget);
        expect(find.text(photoCreditLine(id)!), findsOneWidget);
        // ドット絵が主役: 大きい絵(112 の枠)が写真より上にある。
        final art = tester.getTopLeft(
          find.byWidgetPredicate(
            (w) =>
                w is Image &&
                w.image is AssetImage &&
                (w.image as AssetImage).assetName ==
                    'assets/sprites/${id}_detail.png',
          ),
        );
        final photo = tester.getTopLeft(find.byKey(ValueKey('photo_$id')));
        expect(art.dy < photo.dy, isTrue, reason: 'ドット絵の下に写真');
        if (lang == Lang.ja) {
          expect(find.textContaining('📷 写真:'), findsOneWidget);
        } else {
          expect(find.textContaining('📷 Photo:'), findsOneWidget);
          expect(
            find.textContaining('📷 写真'),
            findsNothing,
            reason: '英語を選んでいる人に日本語が漏れる',
          );
        }
      });
    }

    testWidgets('来ただけ(近くで会っていない)の鳥には、写真を出さない', (tester) async {
      final id = credits.keys.first;
      final g = Garden(data, biomeId: 'kyoto')..discovered.add(id);
      await pump(tester, g);
      await open(tester, g, id);
      expect(find.byKey(ValueKey('photo_$id')), findsNothing);
      expect(find.byKey(ValueKey('photo_credit_$id')), findsNothing);
    });

    testWidgets('写真が無い種は、今までどおり(落ちない・写真の枠も1行も出ない)', (tester) async {
      final id = credits.keys.firstWhere((b) => Garden.detailIds.contains(b));
      setPhotoCreditsForTest({}); // 写真が1枚も無い状態
      final g = Garden(data, biomeId: 'kyoto')
        ..discovered.add(id)
        ..observed[id] = 3;
      await pump(tester, g);
      await open(tester, g, id);
      expect(tester.takeException(), isNull);
      expect(find.byKey(ValueKey('photo_$id')), findsNothing);
      expect(find.textContaining('📷'), findsNothing);
      expect(
        find.byKey(const ValueKey('open_photo_credits')),
        findsNothing,
        reason: '写真が無ければ、クレジットへの入口も出さない',
      );
    });
  });

  group('きょうの一羽の答え合わせ(F3・F5)', () {
    Future<void> answer(WidgetTester tester, Garden g) async {
      final q = g.dailyQuiz()!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DailyBirdCard(g, onChanged: () async {})),
        ),
      );
      await tester.tap(find.text(t("🎧 Today's bird")));
      await tester.pumpAndSettle();
      await tester.tap(find.text(nameOf(data.birds[q.answer], q.answer)));
      await tester.pumpAndSettle();
    }

    for (final lang in Lang.values) {
      testWidgets('ドット絵の隣に写真、下に1行(${lang.name})', (tester) async {
        L10n.lang.value = lang;
        final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
        final a = g.dailyQuiz()!.answer;
        // 候補は写真がある鳥だけ(§9 Q4)。飛ばさない。
        expect(photoPathFor(a), isNotNull, reason: '$a には写真が無い');
        await answer(tester, g);
        final photo = find.byKey(ValueKey('photo_$a'));
        expect(photo, findsOneWidget);
        expect(find.text(photoCreditLine(a)!), findsOneWidget);
        // ドット絵は**ちびドット**(§9)。
        final chibi = find.byKey(ValueKey('daily_chibi_$a'));
        expect(chibi, findsOneWidget);
        final art = tester.getCenter(chibi);
        final p = tester.getCenter(photo);
        expect(art.dx < p.dx, isTrue, reason: 'ドット絵が左、写真が右(並べる)');
        expect(
          tester.getSize(chibi).width > tester.getSize(photo).width,
          isTrue,
          reason: 'ドット絵が主役(写真より大きい)',
        );
      });
    }

    testWidgets('写真が無い鳥は、きょうの一羽に出ない(落ちない・カードも出さない)', (tester) async {
      setPhotoCreditsForTest({});
      final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
      expect(g.dailyQuiz(), isNull);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DailyBirdCard(g, onChanged: () async {})),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(t("🎧 Today's bird")), findsNothing);
      expect(find.textContaining('📷'), findsNothing);
    });
  });

  group('クレジット画面(F2)', () {
    for (final lang in Lang.values) {
      testWidgets('全部の写真が、撮影者・ライセンス・出典・縮小の旨つきで並ぶ(${lang.name})', (
        tester,
      ) async {
        L10n.lang.value = lang;
        tester.view.physicalSize = const Size(1080, 60000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(home: PhotoCreditsPage(birds: data.birds)),
        );
        await tester.pumpAndSettle();
        expect(find.text(t('Photo credits')), findsOneWidget);
        for (final e in credits.entries) {
          final c = (e.value as Map).cast<String, dynamic>();
          expect(
            find.byKey(ValueKey('photo_credit_row_${e.key}')),
            findsOneWidget,
            reason: '${e.key} の行が無い',
          );
          expect(find.text('📷 ${c['author']}'), findsWidgets, reason: e.key);
          expect(find.text('${c['license']}'), findsWidgets, reason: e.key);
          expect(
            find.text(Uri.decodeFull('${c['file_page_url']}')),
            findsOneWidget,
            reason: '${e.key} の出典 URL',
          );
        }
        expect(
          find.text('  ·  ${t('Resized')}'),
          findsNWidgets(credits.length),
        );
        if (lang == Lang.ja) {
          expect(find.text('写真のクレジット'), findsOneWidget);
          expect(find.text('  ·  縮小して使用'), findsNWidgets(credits.length));
          expect(
            find.text('Wikimedia Commons の写真を、縮小して使っています。'),
            findsOneWidget,
          );
        } else {
          // 画面の言葉が英語であること(撮影者の名前は固有名なので見ない)。
          expect(find.text('Photo credits'), findsOneWidget);
          expect(find.text('  ·  Resized'), findsNWidgets(credits.length));
          expect(
            find.text('Photos from Wikimedia Commons, resized for this app.'),
            findsOneWidget,
          );
          expect(
            find.textContaining('縮小'),
            findsNothing,
            reason: '英語を選んでいる人に日本語が漏れる',
          );
        }
      });
    }

    testWidgets('まだ来ていない鳥は、名前と写真を伏せる(撮影者・ライセンス・出典は出す)', (tester) async {
      tester.view.physicalSize = const Size(1080, 60000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final met = credits.keys.first;
      await tester.pumpWidget(
        MaterialApp(
          home: PhotoCreditsPage(birds: data.birds, known: {met}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(nameOf(data.birds[met], met)), findsOneWidget);
      expect(find.byKey(ValueKey('photo_thumb_$met')), findsOneWidget);
      for (final id in credits.keys.where((k) => k != met)) {
        expect(
          find.byKey(ValueKey('photo_thumb_$id')),
          findsNothing,
          reason: id,
        );
        expect(
          find.byKey(ValueKey('photo_credit_row_$id')),
          findsOneWidget,
          reason: '$id のクレジットは出す',
        );
      }
      expect(find.text('???'), findsNWidgets(credits.length - 1));
    });
  });
}
