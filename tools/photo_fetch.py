"""図鑑の「この子は、本物はこう」— 本物の写真を Wikimedia Commons から取ってくる。

CEO 2026-11-29 承認の「庭の見た目」F(ドット絵×本物の写真)。

## 守ること
- **出どころは Wikimedia Commons だけ。** 英語版 Wikipedia の記事(学名 → 英名の順で引く)の
  代表画像から始め、使えなければ記事の他の画像を、記事に出てくる順に見る。
- **商用で使えるライセンスだけ受け取る**: CC0・パブリックドメイン・CC BY・CC BY-SA。
  アプリには広告があるので **NC(非営利のみ)は使えない**。ND(改変禁止)・GFDL だけ・
  ライセンス不明も捨てる。iNaturalist の既定(CC BY-NC)は、ここで落ちる。
- **動画に使ってよいのは CC0・PD・CC BY だけ**(`video_ok`)。BY-SA は使った動画全体に
  同じライセンスを求める読み方があるので、動画には使わない。
- 写真であること(JPEG)。分布図・絵・卵・標本・幼鳥は**ファイル名で**先に落とす。
  それでも最後は**人が見て選ぶ** — 見比べ表(`--sheet`)を見て、違う鳥・ぼやけ・
  小さすぎ・雌雄の違い(図鑑の大きい絵に近い方。多くはオス)は `PICK` に
  ファイル名と理由を書いて取り直す。`PICK` に書いた写真もライセンスは同じく調べる。
- 長辺 640px の WebP にして `toris_app/assets/photos/{id}.webp`。**縮小したことは
  クレジットに書く**(`resized`)。切り抜きはしない。
- クレジットは `toris_app/assets/data/photo_credits.json`。**差分テスト側
  (`toris_core/test/fixtures/`)にも同じものを置く** — 監査が「アセットのデータと
  差分テストのデータが同じか」を見ているため(`export_data.py` と同じ流儀)。

## 通信の約束
- User-Agent は汎用の名前だけ(個人名・メール・アプリ名を入れない)。
- 1回ごとに2秒あける。取ったものは `tools/.photo_cache/` に置き、二度は取らない。
- 429(間をあけて、の合図)は、言われた秒数だけ待って**1回だけ**取り直す。
  2回目も断られたら止まる。
- **403・451 などで止められたら、回避を試みずに止まる**(別の名前で取り直したりしない)。

## 使い方
    py -3 tools/photo_fetch.py                  # 写真がまだ無い種だけ探して取る
    py -3 tools/photo_fetch.py mejiro enaga     # 指定した種を探し直す(PICK があればそれ)
    py -3 tools/photo_fetch.py --dry-run [ids]  # 候補とライセンスの判定を出すだけ(書かない)
    py -3 tools/photo_fetch.py --check          # 通信しない。クレジットと写真の整合だけ見る
    py -3 tools/photo_fetch.py --sheet out.png  # 通信しない。取れた写真の見比べ表
"""
import argparse
import hashlib
import html
import io
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

from PIL import Image, ImageDraw, ImageOps

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
BIRDS = os.path.join(ROOT, "toris_app", "assets", "data", "birds.json")
PHOTOS = os.path.join(ROOT, "toris_app", "assets", "photos")
CREDITS = os.path.join(ROOT, "toris_app", "assets", "data", "photo_credits.json")
FIXTURE = os.path.join(ROOT, "toris_core", "test", "fixtures", "photo_credits.json")
CACHE = os.path.join(ROOT, "tools", ".photo_cache")

UA = "bird-photo-fetch/1.0"
WAIT = 2.0                 # 秒。1回ごとにあける(1.2秒では3件目で 429 になった)
WIKI_API = "https://en.wikipedia.org/w/api.php"
WIKI_REST = "https://en.wikipedia.org/api/rest_v1/page/media-list/"
COMMONS_API = "https://commons.wikimedia.org/w/api.php"
LONG_SIDE = 640            # 書き出す写真の長辺
MIN_SOURCE = 800           # 元の写真の長辺がこれ未満なら使わない
WEBP_QUALITY = 80

# ファイル名で先に落とすもの(写真でない・成鳥でない・その鳥が主役でない)。
# **語として**見る(部分一致にすると "Steiermark" が卵(eier)で落ちた)。
SKIP_NAME = re.compile(
    r"\b(maps?|range|distribution|verbreitung|eggs?|eier|nests?|skulls?|skeletons?|"
    r"specimens?|museum|illustrations?|drawings?|paintings?|plates?|stamps?|audubon|"
    r"gould|naumann|lithograph|sonogram|spectrogram|juveniles?|juv|chicks?|"
    r"nestlings?|fledglings?|immature|fossil|mhnt|mwnh|nml-vz)\b"
    r"|\.(svg|png|gif|tiff?|webm|ogg|ogv|mp3|wav|flac|pdf)$",
    re.I)

# 人が見て選んだ写真。{種: ("File:...", "なぜこれにしたか")}。
# 見比べ表で、代表画像が使えない(違う鳥・ぼやけ・小さい・雌雄が図鑑の絵と違う)と
# 分かったときにここへ書く。**ライセンスはここに書いても同じく調べる。**
PICK = {
    # ── 2026-11-29 見比べ表で選び直したもの ──
    # 京都の庭の鳥は、**日本にいる姿**(亜種)の写真にする。代表画像が欧州の亜種で、
    # 日本の鳥と見た目が違うもの(腹の色・顔の線)は「本物はこう」にならない。
    "shijukara": ("File:Parus minor (side s2).JPG",
                  "代表画像は別種(Parus cinereus、バングラデシュ)だった。日本のシジュウカラ(背が黄緑)の横向き"),
    "uso": ("File:Pyrrhula pyrrhula griseiventris a2.JPG",
            "代表画像は英国のオス(腹が赤い)。日本の亜種ウソ(腹が灰色・頬とのどが紅)にする"),
    "hakusekirei": ("File:Motacilla alba lugens.jpg",
                    "代表画像はオランダの基亜種。日本のハクセキレイ(亜種 lugens、黒い過眼線)にする"),
    "isohiyodori": ("File:Blue Rock Thrush - Flickr - coniferconifer.jpg",
                    "代表画像はスペインの全身が青い亜種。日本の亜種(腹が赤茶)のオス、横向き"),
    "kakesu": ("File:松鴉, 攝於日本長野户隱神社.jpg",
               "代表画像は欧州の亜種。日本のカケス(長野・戸隠)の横向き"),
    "hashibuto": ("File:Large-billed crow Tokyo.jpg",
                  "代表画像は頭の寄りで、体が見えない。東京の全身"),
    "aoji": ("File:Emberiza spodocephala personata (male s15).jpg",
             "代表画像は中国の基亜種(頭が灰色)。日本のアオジ(亜種 personata、緑がかった頭・黄色い腹)のオス"),
    "enaga": ("File:Long-tailed tit at Tennōji Park in Osaka, March 2016.jpg",
              "代表画像はロシアの白い頭の亜種。京都のエナガ(亜種エナガ、黒い眉)の大阪の写真にする。"
              "※図鑑の大きい絵は白い頭(北海道のシマエナガの姿)で、京都のエナガと違う"),
}

ALLOWED = re.compile(r"^(CC0|Public domain|CC BY(-SA)? \d\.\d( [A-Za-z]{2,3})?)$")


class Stopped(Exception):
    """通信を止められた。回避せずに止まる。"""


_last = [0.0]


def _get(url, params=None, binary=False):
    """間をあけて GET する。取ったものはキャッシュに置く。"""
    if params:
        url = url + "?" + urllib.parse.urlencode(params)
    os.makedirs(CACHE, exist_ok=True)
    key = hashlib.sha1(url.encode("utf-8")).hexdigest()
    path = os.path.join(CACHE, key + (".bin" if binary else ".json"))
    if os.path.exists(path):
        with open(path, "rb") as f:
            data = f.read()
        return data if binary else json.loads(data.decode("utf-8"))
    data = None
    for attempt in (1, 2):
        wait = _last[0] + WAIT - time.time()
        if wait > 0:
            time.sleep(wait)
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                data = r.read()
            break
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            # 429 は「間をあけてまた来て」。言われた秒数だけ待って、**1回だけ**取り直す
            # (2026-11-29 に3件目で 429。25秒あけたら通った)。2回目も断られたら止まる。
            # 403・451 などは止める(組織の方針で止められている可能性があるので、回避しない)。
            if e.code == 429 and attempt == 1:
                try:
                    pause = min(120, int(e.headers.get("Retry-After") or 30))
                except ValueError:
                    pause = 30
                print(f"    (429: {pause}秒あけて、1回だけ取り直す)")
                time.sleep(pause)
                continue
            raise Stopped(f"HTTP {e.code} {e.reason}: {url}") from e
        except urllib.error.URLError as e:
            raise Stopped(f"通信できない({e.reason}): {url}") from e
        finally:
            _last[0] = time.time()
    with open(path, "wb") as f:
        f.write(data)
    return data if binary else json.loads(data.decode("utf-8"))


def _text(v):
    """extmetadata の値(HTML のことがある)→ 1行の文字。"""
    v = re.sub(r"<[^>]+>", " ", str(v or ""))
    return re.sub(r"\s+", " ", html.unescape(v)).strip()


def _article(name):
    """記事の題と代表画像(File: 付き)。無ければ (None, None)。"""
    d = _get(WIKI_API, {"action": "query", "format": "json", "formatversion": "2",
                        "redirects": "1", "titles": name,
                        "prop": "pageimages", "piprop": "name"})
    pages = ((d or {}).get("query") or {}).get("pages") or []
    if not pages or pages[0].get("missing") or pages[0].get("invalid"):
        return None, None
    p = pages[0]
    lead = p.get("pageimage")
    # 代表画像は "_" 区切り、記事の画像の一覧は空白区切りで返る。空白にそろえる。
    return p["title"], ("File:" + lead.replace("_", " ") if lead else None)


def _media(title):
    """記事に出てくる順の画像(File: 付き)。"""
    d = _get(WIKI_REST + urllib.parse.quote(title.replace(" ", "_"), safe=""))
    out = []
    for it in (d or {}).get("items") or []:
        t = it.get("title") or ""
        if it.get("type") == "image" and t.startswith("File:"):
            out.append(t.replace("_", " "))
    return out


def _imageinfo(titles):
    """Commons の imageinfo(ライセンス・作者・大きさ)。{File:題: info or None}。"""
    out = {}
    for i in range(0, len(titles), 40):
        chunk = titles[i:i + 40]
        d = _get(COMMONS_API, {
            "action": "query", "format": "json", "formatversion": "2",
            "titles": "|".join(chunk), "prop": "imageinfo",
            "iiprop": "url|size|mime|extmetadata", "iiurlwidth": "1280",
            "iiextmetadatafilter": "LicenseShortName|License|LicenseUrl|Artist|"
                                   "Credit|NonFree|Restrictions",
            "iiextmetadatalanguage": "en"})
        q = (d or {}).get("query") or {}
        norm = {n["from"]: n["to"] for n in q.get("normalized") or []}
        pages = {p["title"]: p for p in q.get("pages") or []}
        for t in chunk:
            p = pages.get(norm.get(t, t))
            ii = (p or {}).get("imageinfo")
            out[t] = None if (not p or p.get("missing") or not ii) else ii[0]
    return out


def license_of(meta):
    """extmetadata → (ライセンス名, ライセンスの URL, 動画に使ってよいか) か、(None, 理由)。

    受け取るのは CC0・パブリックドメイン・CC BY・CC BY-SA だけ。
    """
    short = _text((meta.get("LicenseShortName") or {}).get("value"))
    code = _text((meta.get("License") or {}).get("value")).lower()
    # CC0 は http:// で返ってくることがある。https にそろえる(同じ頁)。
    url = re.sub(r"^http://", "https://",
                 _text((meta.get("LicenseUrl") or {}).get("value")))
    if meta.get("NonFree"):
        return None, "NonFree"
    up = short.upper()
    words = set(re.split(r"[\s\-/,()]+", up + " " + code.upper()))
    if {"NC", "ND"} & words or "NONCOMMERCIAL" in up.replace(" ", ""):
        return None, f"NC/ND: {short}"
    if code == "cc0" or up.startswith("CC0"):
        return ("CC0", url or "https://creativecommons.org/publicdomain/zero/1.0/", True), ""
    if code == "pd" or up in ("PUBLIC DOMAIN", "PD"):
        return ("Public domain", url, True), ""
    m = re.fullmatch(r"CC BY(-SA)? (\d\.\d)( [A-Za-z]{2,3})?", short)
    if m:
        sa = bool(m.group(1))
        if not url:
            url = (f"https://creativecommons.org/licenses/{'by-sa' if sa else 'by'}/"
                   f"{m.group(2)}/")
        return (short, url, not sa), ""
    return None, f"受け取らないライセンス: {short or code or '不明'}"


def judge(title, info):
    """1枚の候補 → (使える?, 理由 or クレジット)。"""
    if SKIP_NAME.search(title):
        return False, "名前で除外"
    if info is None:
        return False, "Commons に無い"
    if info.get("mime") != "image/jpeg":
        return False, f"写真でない({info.get('mime')})"
    if max(info.get("width", 0), info.get("height", 0)) < MIN_SOURCE:
        return False, f"小さい({info.get('width')}x{info.get('height')})"
    meta = info.get("extmetadata") or {}
    lic, why = license_of(meta)
    if lic is None:
        return False, why
    # 作者欄が利用者ページへのリンクだと "User:名前" になる。名前だけにする。
    author = re.sub(r"^User:\s*", "", _text((meta.get("Artist") or {}).get("value")))
    if not author:
        return False, "撮影者が分からない"
    name, url, video_ok = lic
    page = info.get("descriptionurl", "").split("?")[0]
    return True, {"file_page_url": page, "author": author, "license": name,
                  "license_url": url, "resized": True, "video_ok": video_ok,
                  "_thumb": info.get("thumburl") or info.get("url")}


def candidates(bird):
    """その鳥の候補(File: 題の並び)。代表画像 → 記事の他の画像。"""
    title = lead = None
    for name in (bird.get("scientific"), bird.get("english")):
        if name:
            title, lead = _article(name)
            if title:
                break
    if not title:
        return None, []
    out = [lead] if lead else []
    for t in _media(title):
        if t not in out:
            out.append(t)
    return title, out


def _convert(data, out_path):
    """写真 → 長辺 640px の WebP。色は sRGB にそろえる。"""
    im = Image.open(io.BytesIO(data))
    im = ImageOps.exif_transpose(im)
    icc = im.info.get("icc_profile")
    im = im.convert("RGB")
    if icc:
        try:
            from PIL import ImageCms
            src = ImageCms.ImageCmsProfile(io.BytesIO(icc))
            im = ImageCms.profileToProfile(im, src, ImageCms.createProfile("sRGB"),
                                           outputMode="RGB")
        except Exception:  # noqa: BLE001 — 色の変換ができなくても写真は使える
            pass
    im.thumbnail((LONG_SIDE, LONG_SIDE), Image.LANCZOS)
    im.save(out_path, "WEBP", quality=WEBP_QUALITY, method=6)
    return im.size


def load_credits():
    if not os.path.exists(CREDITS):
        return {}
    with open(CREDITS, encoding="utf-8") as f:
        return json.load(f)


def save_credits(credits):
    """アセットと差分テストの両方に、同じ中身を書く。"""
    text = json.dumps(credits, ensure_ascii=False, indent=1, sort_keys=True)
    for p in (CREDITS, FIXTURE):
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w", encoding="utf-8") as f:
            f.write(text)


def check(credits, birds):
    """通信しない検査。問題の一覧(空なら合格)。Dart のテストと同じことを見る。"""
    problems = []
    files = {f[:-5] for f in os.listdir(PHOTOS) if f.endswith(".webp")} \
        if os.path.isdir(PHOTOS) else set()
    for bid in sorted(set(credits) | files):
        c = credits.get(bid)
        if bid not in birds:
            problems.append(f"{bid}: 種データに無い鳥")
        if c is None:
            problems.append(f"{bid}.webp にクレジットが無い")
            continue
        if bid not in files:
            problems.append(f"{bid}: クレジットはあるのに写真が無い")
        lic = c.get("license", "")
        if not ALLOWED.match(lic):
            problems.append(f"{bid}: 受け取らないライセンス {lic!r}")
        want_video = lic in ("CC0", "Public domain") or lic.startswith("CC BY ")
        if c.get("video_ok") is not want_video:
            problems.append(f"{bid}: video_ok が {c.get('video_ok')}(ライセンス {lic} なら {want_video})")
        if not str(c.get("file_page_url", "")).startswith("https://commons.wikimedia.org/wiki/File:"):
            problems.append(f"{bid}: 出典が Commons のファイルの頁でない")
        if not str(c.get("author", "")).strip():
            problems.append(f"{bid}: 撮影者が空")
        if lic.startswith("CC") and not str(c.get("license_url", "")).startswith("https://"):
            problems.append(f"{bid}: ライセンスの URL が無い")
        if c.get("resized") is not True:
            problems.append(f"{bid}: resized が true でない")
        if bid in files:
            with Image.open(os.path.join(PHOTOS, bid + ".webp")) as im:
                if im.format != "WEBP" or max(im.size) > LONG_SIDE:
                    problems.append(f"{bid}: WebP で長辺 {LONG_SIDE}px 以下でない({im.format} {im.size})")
    if os.path.exists(FIXTURE):
        with open(CREDITS, encoding="utf-8") as a, open(FIXTURE, encoding="utf-8") as b:
            if a.read() != b.read():
                problems.append("photo_credits.json がアセットと差分テストでずれている")
    return problems


def sheet(credits, birds, out_path):
    """取れた写真の見比べ表。名前・撮影者・ライセンスを添える。"""
    ids = sorted(credits)
    cell, label = 220, 46
    cols = 5
    rows = (len(ids) + cols - 1) // cols
    im = Image.new("RGB", (cols * (cell + 8) + 8, rows * (cell + label + 8) + 8),
                   (250, 250, 246))
    d = ImageDraw.Draw(im)
    for i, bid in enumerate(ids):
        x = 8 + (i % cols) * (cell + 8)
        y = 8 + (i // cols) * (cell + label + 8)
        p = os.path.join(PHOTOS, bid + ".webp")
        if os.path.exists(p):
            ph = Image.open(p).convert("RGB")
            ph.thumbnail((cell, cell))
            im.paste(ph, (x + (cell - ph.size[0]) // 2, y + (cell - ph.size[1]) // 2))
        c = credits[bid]
        b = birds.get(bid, {})
        d.text((x, y + cell + 2), f"{bid} / {b.get('english', '')}"[:38], fill=(30, 50, 30))
        d.text((x, y + cell + 16), f"{c['license']}  video={'Y' if c['video_ok'] else 'n'}"[:38],
               fill=(90, 90, 90))
        d.text((x, y + cell + 30), c["author"][:38], fill=(90, 90, 90))
    im.save(out_path)
    return im.size


def fetch(bid, bird, dry=False):
    """1種ぶん探して(dry でなければ)取る。クレジット or None を返す。"""
    if bid in PICK:
        title, cands = "(PICK)", [PICK[bid][0]]
    else:
        title, cands = candidates(bird)
    if not cands:
        print(f"  {bid}: 記事が見つからない / 画像が無い")
        return None
    infos = _imageinfo(cands)
    chosen = None
    for t in cands:
        ok, res = judge(t, infos.get(t))
        if dry:
            print(f"    {'OK ' if ok else '-- '} {t[:70]}  "
                  f"{res['license'] + ' / ' + res['author'][:30] if ok else res}")
        if ok and chosen is None:
            chosen = (t, res)
            if not dry:
                break
    if chosen is None:
        print(f"  {bid}: 使える写真が無い(記事 {title}、候補 {len(cands)} 枚)")
        return None
    t, c = chosen
    print(f"  {bid}: {t}  [{c['license']}] {c['author'][:40]}")
    if dry:
        return None
    data = _get(c.pop("_thumb"), binary=True)
    if not data:
        print(f"  {bid}: 写真を取れなかった")
        return None
    os.makedirs(PHOTOS, exist_ok=True)
    size = _convert(data, os.path.join(PHOTOS, bid + ".webp"))
    print(f"      → {bid}.webp {size[0]}x{size[1]}")
    return c


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--sheet", metavar="PNG")
    args = ap.parse_args(argv)
    with open(BIRDS, encoding="utf-8") as f:
        birds = json.load(f)
    credits = load_credits()

    if args.check:
        problems = check(credits, birds)
        for p in problems:
            print("  !!", p)
        print(f"写真 {len(credits)}/{len(birds)} 種" + (" — 問題なし" if not problems else ""))
        return 1 if problems else 0
    if args.sheet:
        size = sheet(credits, birds, args.sheet)
        print(f"見比べ表: {args.sheet}  {size[0]}x{size[1]}  {len(credits)}種")
        return 0

    unknown = [i for i in args.ids if i not in birds]
    if unknown:
        print(f"種データに無い: {', '.join(unknown)}")
        return 1
    ids = args.ids or [b for b in sorted(birds)
                       if b not in credits
                       or not os.path.exists(os.path.join(PHOTOS, b + ".webp"))]
    missing = []
    try:
        for bid in ids:
            c = fetch(bid, birds[bid], dry=args.dry_run)
            if args.dry_run:
                continue
            if c is None:
                missing.append(bid)
                continue
            credits[bid] = c
            save_credits(credits)   # 1種ごとに書く(途中で止まっても取れたぶんは残る)
    except Stopped as e:
        print(f"\n!! 通信を止められたので、ここで止まる(回避はしない): {e}")
        return 2
    if not args.dry_run:
        save_credits(credits)
        if missing:
            print(f"取れなかった: {', '.join(missing)}")
        problems = check(credits, birds)
        for p in problems:
            print("  !!", p)
        return 1 if problems else 0
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    raise SystemExit(main())
