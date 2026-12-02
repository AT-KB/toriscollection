# garden_render

Pre-rendered garden backgrounds for Toris: scanned CC0 assets (Poly Haven), HDRI sky light, AO and depth of field, rendered with three.js in headless Chromium on the GPU. The chibi pixel birds are pasted on top afterwards, crisp at integer dot sizes; only their shadows are rendered in 3D.

Decisions and background: `toris_collection/docs/team/proposals/2026-12-02_庭の見た目_決定と作り方.md`.

```
py -3 tools/garden_render/fetch_assets.py                     # once: ~130 MB into tools/garden_render/assets/ (git-ignored)
py -3 tools/garden_render/render.py tools/garden_render/out satoyama "ss=2" --page=satoyama.html
```

- Pages: `satoyama.html` (current direction), `kyoto_garden.html` (trial 3, kept for reference).
- Query options: `ss` supersampling, `hdri`, `sun` (wanted sun side in the camera frame, `[x,z]`), `suni` sun intensity, `sunc` sun colour, `tint` ground tint, `env`/`bg` sky light/background intensity.
- Output: `<name>.png` (with birds), `<name>_bg.png` (background only), `<name>_perches.json` (where each bird stands, in output pixels, with its dot size).
- On this PC's GPU (Adreno, ANGLE D3D11) the driver's mipmap generation comes out black, so the pages build mip chains themselves (`noMip`). SwiftShader renders these pages black; don't use it.
