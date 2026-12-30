# garden_real — 植えた植物を本物寄りの3Dで描いて、アプリ用に切り抜く

葉・実・枝を1つずつ置いて three.js で描き、透明の webp にする(CEO 2026-12-30「C で京都4種」「アプリに入れて」)。
アプリの中で3Dを動かすものではない。先に描いた絵を庭の絵に重ねる方式は、前と同じ。
いまはカキ・イロハモミジ・ナンテン・アカマツの4種。残りの28種は `tools/garden_render/plants.js` の絵のまま。

- `plants_real.js`: 4種の形。乱数の種が同じなら同じ絵。`opt.state` で季節の姿(名前はアプリの `SeasonState` と同じ)。
  **花・実は本物より大きめに描く**(`FEATURE` = 1.35倍。CEO 2026-12-30。これから描く種も同じ)。
- `main.js` / `shot.js`: 庭の絵と同じカメラで描いて書き出す。餌台・草・石の前後は、庭の**距離の絵**(`satoyama_depth.png`)で決める。
- `cutouts_real.py`: 4種×①〜④×季節の姿を切り抜く。大きさ・向き・姿の一覧はこの中。
- 樹皮は `@dgreenheck/ez-tree`(MIT)に入っている Poly Haven の2つ(`bark_brown_02`・`bark_willow_02`)だけを使う。同じ所にある
  birch・pine(texturecan.com)は利用条件を確かめていないので使わない。

## アプリに入れるまで

`Q` は `tools/garden_render/cutouts.py` の `LANDS["kyoto"]["q"]` と同じ文字列(1文字でも違うとアプリは植物を重ねない)。

```
python tools/garden_render/fetch_assets.py                                             # 素材(約270MB、git に入れない)
python tools/garden_render/render.py <D> satoyama "$Q&depth=1&noao=1" --page=satoyama.html --tiers=6.2,11.5   # <D>/satoyama_depth.png
python tools/garden_render/cutouts.py kyoto <CUT> camellia,egonoki,...(4種以外)      # 今までの種
tools/garden_real/run.sh <CUT> <D>/satoyama_depth.png                                  # 本物寄りの4種
python tools/garden_render/cutouts.py kyoto <CUT> --skip-render                        # 目録(隠れる場所・covers)
python tools/garden_render/render.py <OUT> satoyama "$Q" --page=satoyama.html --tiers=6.2,11.5 --to-app
python tools/plant_cutouts_to_app.py <CUT> -                                           # 京都だけ入れ替える
```

GPU が無いパソコン・クラウドでは `render.py` / `cutouts.py` に `--swiftshader` を付ける(1枚1〜2分。大きい絵は同時に2枚まで)。
