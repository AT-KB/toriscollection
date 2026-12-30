/// 録音者のクレジットと、短い試聴。軸「ドット絵の鳥が、本物の声で鳴く庭」(2026-11-13)。
///
/// 「本物の録音」と言うだけでは見えない。**誰の録音かを、鳴っている行に出す**
/// (原則4「生態に誠実」。xeno-canto のライセンスの表記義務にも当たる)。
/// 元は `assets/birds/_credits.json`(`tools/bird_audio_collect.py` が書く)。
///
/// ## 本物の写真(2026-11-29、「庭の見た目」F)
/// 図鑑で近くで会った鳥と、きょうの一羽の答え合わせに、ドット絵と並べて
/// **本物の写真**を出す(「この子は、本物はこう」)。写真は Wikimedia Commons の
/// CC0・パブリックドメイン・CC BY・CC BY-SA だけ(`tools/photo_fetch.py` が選び、
/// `assets/data/photo_credits.json` に撮影者・ライセンス・出典を書く)。
/// **写真には必ず撮影者・ライセンス・出典を1行で添える。** 全部の一覧は
/// [PhotoCreditsPage](縮小して使っていることもそこに書く)。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import 'i18n.dart';
import 'ui/open_link.dart';
import 'ui/theme.dart';

class BirdCredit {
  final String recordist;
  final String url;
  final String license;
  const BirdCredit(this.recordist, this.url, this.license);
}

/// 鳥ID → クレジット。起動時に `loadBirdCredits` で入れる。無ければ空。
final Map<String, BirdCredit> _credits = {};

Future<void> loadBirdCredits() async {
  try {
    final raw = await rootBundle.loadString('assets/birds/_credits.json');
    _credits.addAll(parseBirdCredits(raw));
  } catch (_) {
    // 読めなければクレジットの行が出ないだけ。アプリは止めない。
  }
}

/// `_credits.json` の中身 → 鳥ID → クレジット。**録音者が空の録音は入れない**
/// (誰の録音かを出せない録音は「録音がある」に数えない)。
/// きょうの一羽の「録音がある鳥」も、これで決める(Python の
/// `tools/daily_bird.py` の `recording_ids()` と同じ決まり)。
Map<String, BirdCredit> parseBirdCredits(String raw) {
  final out = <String, BirdCredit>{};
  final list = jsonDecode(raw);
  if (list is! List) return out;
  for (final e in list) {
    if (e is! Map) continue;
    final id = '${e['id'] ?? ''}'.trim();
    final who = '${e['recordist'] ?? ''}'.trim();
    if (id.isEmpty || who.isEmpty) continue;
    out[id] = BirdCredit(who, '${e['url'] ?? ''}', '${e['license'] ?? ''}');
  }
  return out;
}

BirdCredit? creditOf(String birdId) => _credits[birdId];

/// 録音(録音者つき)がある鳥。
Set<String> get recordingIds => _credits.keys.toSet();

/// 試験から中身を差し替える窓。
void setCreditsForTest(Map<String, BirdCredit> m) => _credits
  ..clear()
  ..addAll(m);

/// 「🎙 録音: Peter Boesman · xeno-canto」。録音が無い種は null(行を出さない)。
String? creditLine(String birdId) {
  final c = _credits[birdId];
  if (c == null) return null;
  return '🎙 ${t('Recording')}: ${c.recordist} · xeno-canto';
}

/// `_credits.json` の license(Creative Commons の URL)→ 読める名前。
/// 例: `.../licenses/by-nc-sa/4.0/` → 「CC BY-NC-SA 4.0」。**URL に書いてある
/// 種類と版を大文字にするだけ**(新しい事実は足さない)。読み解けなければ URL をそのまま返す
/// (ライセンスを黙って落とさない)。
String licenseLabel(String url) {
  final m = RegExp(r'creativecommons\.org/licenses/([a-z-]+)/(\d\.\d)')
      .firstMatch(url);
  if (m == null) return url;
  return 'CC ${m.group(1)!.toUpperCase()} ${m.group(2)}';
}

/// 録音のクレジットの一覧用。試験が読む窓。
List<String> get recordingCreditIds => _credits.keys.toList();

/// 録音のクレジットの一覧。録音者・ライセンス名(押すとライセンスの頁)・出典(xeno-canto の頁)。
///
/// 図鑑の一番下から開く(写真のクレジットと同じ置き方。副次的な操作は下に小さく)。
/// **アプリに入っている録音は全部ここに載せる**。ただし [known](来た鳥)に無い鳥は
/// 名前を伏せて「???」にする(図鑑の「まだ来ていない鳥は、何も明かさない」を崩さない)。
/// 録音者・ライセンス・出典はそのまま出す。声は変えない・聴かせない(読むだけの画面)。
class RecordingCreditsPage extends StatelessWidget {
  final Map<String, dynamic> birds;
  final Set<String>? known;
  const RecordingCreditsPage({super.key, required this.birds, this.known});

  bool _known(String id) => known == null || known!.contains(id);

  @override
  Widget build(BuildContext context) {
    final ids = _credits.keys.toList()
      ..sort((a, b) {
        final ka = _known(a), kb = _known(b);
        if (ka != kb) return ka ? -1 : 1;
        return ka
            ? nameOf(birds[a], a).compareTo(nameOf(birds[b], b))
            : a.compareTo(b);
      });
    const sub = TextStyle(fontSize: 12, height: 1.45, color: kSub);
    const link = TextStyle(
        fontSize: 12,
        height: 1.45,
        color: Color(0xFF3A5A3A),
        decoration: TextDecoration.underline);
    return Scaffold(
      appBar: AppBar(title: Text(t('Recording credits'))),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        itemCount: ids.length + 1,
        itemBuilder: (_, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(t('Bird songs are recordings from xeno-canto.'),
                  style: const TextStyle(fontSize: 13, color: kSub)),
            );
          }
          final id = ids[i - 1];
          final c = _credits[id]!;
          final licUrl = c.license.trim();
          return Padding(
            key: ValueKey('recording_credit_row_$id'),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_known(id) ? nameOf(birds[id], id) : '???',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600, color: kInk)),
              Text('🎙 ${c.recordist}', style: sub),
              InkWell(
                onTap: licUrl.startsWith('http')
                    ? () => openOutside(licUrl)
                    : null,
                child: Text(licenseLabel(licUrl),
                    style: licUrl.startsWith('http') ? link : sub),
              ),
              if (c.url.isNotEmpty)
                InkWell(
                  onTap: () => openOutside(c.url),
                  child: Text(c.url, style: link),
                ),
            ]),
          );
        },
      ),
    );
  }
}

/// 土地を選んだときに3秒だけ聴かせる、その土地の代表の鳥(軸を最初の60秒で)。
const Map<String, String> kSignatureBird = {
  'kyoto': 'mejiro',
  'charlotte': 'northern_cardinal',
};

SoundHandle? _previewHandle;
AudioSource? _previewSrc;

/// 録音を [seconds] 秒だけ鳴らして、静かに止める。
///
/// 試聴は**ラジオでも儀式でもない**。図鑑にも慣れにも数えない。
/// 「会えた鳥だけがラジオで歌う」の約束は、ここでは触らない(試聴は庭の外の音)。
/// 音が出せない状態(目覚ましが鳴っている等)なら、黙って何もしない。
Future<void> playPreview(String birdId, {double seconds = 3}) async {
  try {
    if (!SoLoud.instance.isInitialized) await SoLoud.instance.init();
    await stopPreview();
    final src = await SoLoud.instance.loadAsset('assets/birds/$birdId.mp3');
    _previewSrc = src;
    final h = SoLoud.instance.play(src, volume: 0.9);
    _previewHandle = h;
    final total = Duration(milliseconds: (seconds * 1000).round());
    SoLoud.instance
        .fadeVolume(h, 0, Duration(milliseconds: (seconds * 1000).round()));
    SoLoud.instance.scheduleStop(h, total);
  } catch (_) {}
}

Future<void> stopPreview() async {
  final h = _previewHandle;
  final s = _previewSrc;
  _previewHandle = null;
  _previewSrc = null;
  try {
    if (h != null) await SoLoud.instance.stop(h);
    if (s != null) await SoLoud.instance.disposeSource(s);
  } catch (_) {}
}

// ── 本物の写真(Wikimedia Commons)─────────────────────────────

/// 写真1枚ぶんのクレジット。`assets/data/photo_credits.json` の1件。
class PhotoCredit {
  /// 撮影者(Commons の作者欄。作者が求めた表記のまま)。
  final String author;

  /// 'CC BY-SA 4.0' / 'CC BY 2.0' / 'CC0' / 'Public domain'。
  final String license;
  final String licenseUrl;

  /// 出典。Commons のファイルの頁。
  final String filePageUrl;

  /// 縮小して使っているか(いまは全部 true。クレジット画面に書く)。
  final bool resized;
  const PhotoCredit(this.author, this.license, this.licenseUrl, this.filePageUrl,
      {this.resized = true});
}

/// 鳥ID → 写真のクレジット。起動時に [loadPhotoCredits] で入れる。無ければ空。
final Map<String, PhotoCredit> _photos = {};

Future<void> loadPhotoCredits() async {
  try {
    final raw = await rootBundle.loadString('assets/data/photo_credits.json');
    _photos
      ..clear()
      ..addAll(parsePhotoCredits(raw));
  } catch (_) {
    // 読めなければ写真が出ないだけ(今までどおりの表示)。アプリは止めない。
  }
}

/// photo_credits.json の中身 → 鳥ID → クレジット。**撮影者・ライセンス・出典の
/// どれかが欠けている写真は入れない**(クレジットを出せない写真は出さない)。
Map<String, PhotoCredit> parsePhotoCredits(String raw) {
  final out = <String, PhotoCredit>{};
  final m = jsonDecode(raw);
  if (m is! Map) return out;
  m.forEach((id, v) {
    if (v is! Map) return;
    final author = '${v['author'] ?? ''}'.trim();
    final license = '${v['license'] ?? ''}'.trim();
    final page = '${v['file_page_url'] ?? ''}'.trim();
    if (author.isEmpty || license.isEmpty || page.isEmpty) return;
    out['$id'] = PhotoCredit(
        author, license, '${v['license_url'] ?? ''}'.trim(), page,
        resized: v['resized'] != false);
  });
  return out;
}

PhotoCredit? photoOf(String birdId) => _photos[birdId];

/// 写真(撮影者・ライセンス・出典つき)がある鳥。きょうの一羽の候補の材料
/// (Python の `tools/daily_bird.py` の `photo_ids()` と同じ決まり)。
Set<String> get photoIds => _photos.keys.toSet();

/// 写真が1枚でもあるか(図鑑の一番下に、クレジットへの入口を出すか)。
bool get hasPhotoCredits => _photos.isNotEmpty;

/// 写真の道。写真が無い種は null(今までどおりの表示)。
String? photoPathFor(String birdId) =>
    _photos.containsKey(birdId) ? 'assets/photos/$birdId.webp' : null;

/// 試験から中身を差し替える窓。
void setPhotoCreditsForTest(Map<String, PhotoCredit> m) => _photos
  ..clear()
  ..addAll(m);

/// 「📷 Photo: Laitche · CC BY-SA 4.0 · Wikimedia Commons」。写真が無い種は null。
/// 撮影者・ライセンス・出典を**1行で**(録音の行 [creditLine] と同じ形)。
String? photoCreditLine(String birdId) {
  final c = _photos[birdId];
  if (c == null) return null;
  return '📷 ${t('Photo')}: ${c.author} · ${c.license} · Wikimedia Commons';
}

/// 写真に添える1行。押すと出典(Commons のファイルの頁)を開く。
class PhotoCreditLine extends StatelessWidget {
  final String birdId;
  final TextAlign align;
  final double size;
  const PhotoCreditLine(this.birdId,
      {super.key, this.align = TextAlign.start, this.size = 11});

  @override
  Widget build(BuildContext context) {
    final c = photoOf(birdId);
    final line = photoCreditLine(birdId);
    if (c == null || line == null) return const SizedBox.shrink();
    return InkWell(
      key: ValueKey('photo_credit_$birdId'),
      onTap: () => openOutside(c.filePageUrl),
      child: Text(line,
          textAlign: align,
          style: TextStyle(fontSize: size, height: 1.35, color: kSub)),
    );
  }
}

/// 本物の写真。**ドット絵が主役なので、小さく出す**。押すと大きく見られる。
/// 写真が無い種は何も出さない(呼ぶ側の並びは今までどおり)。
class BirdPhoto extends StatelessWidget {
  final String birdId;
  final double width;
  final double maxHeight;
  const BirdPhoto(this.birdId,
      {super.key, this.width = 112, this.maxHeight = 112});

  @override
  Widget build(BuildContext context) {
    final path = photoPathFor(birdId);
    if (path == null) return const SizedBox.shrink();
    return GestureDetector(
      key: ValueKey('photo_$birdId'),
      onTap: () => _showLarge(context, path),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width, maxHeight: maxHeight),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          // 写真は**切り抜かない**(縮小だけ。クレジットにそう書いている)。
          child: Image.asset(path,
              width: width,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              // 写真が読めなくても、図鑑は止めない。
              errorBuilder: (_, _, _) => const SizedBox.shrink()),
        ),
      ),
    );
  }

  void _showLarge(BuildContext context, String path) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(path,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink()),
            ),
            const SizedBox(height: 8),
            PhotoCreditLine(birdId, align: TextAlign.center, size: 12),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(t('Close'))),
        ],
      ),
    );
  }
}

/// 写真のクレジットの一覧。撮影者・ライセンス・出典 URL・縮小して使っていること。
///
/// 図鑑の一番下から開く(副次的な操作は下に小さく。`ui/theme.dart`)。
/// [birds] は名前を引くための種データ(`birds.json`)。
///
/// **アプリに入っている写真は全部ここに載せる**(会っていない鳥の写真も、端末には
/// 入っているので)。ただし [known](来た鳥)に無い鳥は、図鑑と同じく**名前と写真を
/// 伏せて**「???」にする — 図鑑の「まだ来ていない鳥は、何も明かさない」を、
/// クレジットの画面から崩さないため。撮影者・ライセンス・出典はそのまま出す。
class PhotoCreditsPage extends StatelessWidget {
  final Map<String, dynamic> birds;

  /// 来た鳥(名前を出してよい鳥)。null なら全部の名前を出す。
  final Set<String>? known;
  const PhotoCreditsPage({super.key, required this.birds, this.known});

  bool _known(String id) => known == null || known!.contains(id);

  @override
  Widget build(BuildContext context) {
    // 来た鳥を名前順に上へ。まだの鳥は、その下に並び順だけ固定して。
    final ids = _photos.keys.toList()
      ..sort((a, b) {
        final ka = _known(a), kb = _known(b);
        if (ka != kb) return ka ? -1 : 1;
        return ka
            ? nameOf(birds[a], a).compareTo(nameOf(birds[b], b))
            : a.compareTo(b);
      });
    return Scaffold(
      appBar: AppBar(title: Text(t('Photo credits'))),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        itemCount: ids.length + 1,
        itemBuilder: (_, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                  t('Photos from Wikimedia Commons, resized for this app.'),
                  style: const TextStyle(fontSize: 13, color: kSub)),
            );
          }
          final id = ids[i - 1];
          final shown = _known(id);
          return _PhotoCreditTile(
              id, shown ? nameOf(birds[id], id) : '???', _photos[id]!,
              thumb: shown);
        },
      ),
    );
  }
}

/// 出典の URL を読める形に(%E5… を文字に戻す)。戻せなければそのまま。
String _readableUrl(String url) {
  try {
    return Uri.decodeFull(url);
  } catch (_) {
    return url;
  }
}

class _PhotoCreditTile extends StatelessWidget {
  final String id;
  final String name;
  final PhotoCredit c;

  /// 写真の小窓を出すか(まだ来ていない鳥は伏せる)。
  final bool thumb;
  const _PhotoCreditTile(this.id, this.name, this.c, {this.thumb = true});

  @override
  Widget build(BuildContext context) {
    const sub = TextStyle(fontSize: 12, height: 1.45, color: kSub);
    const link = TextStyle(
        fontSize: 12,
        height: 1.45,
        color: Color(0xFF3A5A3A),
        decoration: TextDecoration.underline);
    return Padding(
      key: ValueKey('photo_credit_row_$id'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          // 一覧でも切り抜かない(縮小だけ)。
          child: thumb
              ? Image.asset('assets/photos/$id.webp',
                  key: ValueKey('photo_thumb_$id'),
                  width: 56,
                  height: 42,
                  fit: BoxFit.contain,
                  cacheWidth: 112,
                  errorBuilder: (_, _, _) =>
                      const SizedBox(width: 56, height: 42))
              : Container(
                  width: 56,
                  height: 42,
                  color: const Color(0xFFEDF1E6),
                  alignment: Alignment.center,
                  child: const Text('?',
                      style: TextStyle(fontSize: 18, color: kSub))),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600, color: kInk)),
            Text('📷 ${c.author}', style: sub),
            Wrap(children: [
              InkWell(
                onTap: c.licenseUrl.isEmpty
                    ? null
                    : () => openOutside(c.licenseUrl),
                child:
                    Text(c.license, style: c.licenseUrl.isEmpty ? sub : link),
              ),
              if (c.resized) Text('  ·  ${t('Resized')}', style: sub),
            ]),
            InkWell(
              onTap: () => openOutside(c.filePageUrl),
              child: Text(_readableUrl(c.filePageUrl), style: link),
            ),
          ]),
        ),
      ]),
    );
  }
}
