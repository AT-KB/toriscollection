# garden_real — 植えた植物を本物寄りの3Dで描く(見本)

植えた植物を庭の絵から見分けられるようにするための見本。葉・実・枝を1つずつ置いて three.js で描き、透明の PNG にする。
**アプリの素材(`toris_app/assets/`)には何も書かない。** アプリの中で3Dを動かすものでもない(先に描いた絵を重ねる方式は今のまま)。

```
tools/garden_real/run.sh      # out/ に見本の絵。GPU なしで約20〜30秒
```

- `plants_real.js`: カキ・イロハモミジ・ナンテン・アカマツ。乱数の種が同じなら同じ絵。
- `main.js` / `shot.js`: 庭の絵と同じカメラ(`plants_kyoto.json` の `query`)で描いて書き出す。
- `kyoto.json`: 植える場所(`tools/garden_render/README.md` の京都①〜④と同じ座標)。`close.json`: 1本ずつの拡大。
- `compose.py`: 京都の庭を淡くして重ねる。餌台の手前・奥と根元の草は**手で決めた形**で隠している(見本用)。
- 樹皮は `@dgreenheck/ez-tree`(MIT)に入っている Poly Haven の2つ(`bark_brown_02`・`bark_willow_02`)だけを使う。同じ所にある
  birch・pine(texturecan.com)は利用条件を確かめていないので使わない。
