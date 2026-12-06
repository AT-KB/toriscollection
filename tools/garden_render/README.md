# garden_render

Pre-rendered garden backgrounds for Toris: scanned CC0 assets (Poly Haven), HDRI sky light, AO and depth of field, rendered with three.js in headless Chromium on the GPU. The app shows one picture per land and places the chibi pixel birds on it itself (crisp, integer dot sizes). One picture: no time of day, no seasons (CEO 2026-12-02).

Decisions: `toris_collection/docs/team/proposals/2026-12-02_庭の見た目_決定と作り方.md`. How the app uses the pictures: `toris_collection/docs/team/proposals/2026-12-02_庭の絵をアプリに入れる_設計.md`.

```
py -3 tools/garden_render/fetch_assets.py      # once: the CC0 assets into tools/garden_render/assets/ (git-ignored, ~270 MB)

# the app pictures (1080x1350). --to-app writes toris_app/assets/garden/<name>.jpg and <name>.json
py -3 tools/garden_render/render.py tools/garden_render/out satoyama "mode=app&w=1080&h=1350&ss=2&fov=46&cam=[0.2,1.45,9.5]&look=[-0.4,1.6,0]&fog=0.011&focus=8&frange=9&bokeh=2.5" --page=satoyama.html --tiers=6.2,11.5 --to-app
py -3 tools/garden_render/render.py tools/garden_render/out backyard "w=1080&h=1350&ss=2&fov=46&cam=[0.2,1.45,9.5]&look=[-0.4,1.6,0]&fog=0.009&focus=8&frange=9&bokeh=2.5&tint=7fa85a" --page=backyard.html --tiers=6.2,12.5 --to-app
```

- Pages: `satoyama.html` (Kyoto: a meadow, a path, a pond, a big tree, a stump and a fallen log near you), `backyard.html` (Charlotte: a lawn, an open platform feeder on a post, a picnic table, clipped shrubs, a shade tree), `kyoto_garden.html` (trial 3, kept for reference). Without `mode=app`, `satoyama.html` draws the 9:16 trial with seven birds pasted in.
- The woods across the meadow / behind the yard are rounded crowns (moss sprigs on big domes) with young firs scaled up rising above them, seen in the haze; the old rows of island trees read as an olive orchard (`oldwoods=1` brings them back). These extras use their own random numbers, so every place a bird can stand stays the same.
- The camera sits low (1.45 m): you are sitting in the garden. Birds come closer from the tree (far, b3) to the stump, the log, the feeder (near, b1).
- Query options: `w`/`h` output size, `ss` supersampling, `fov`/`cam`/`look` camera, `hdri`, `sun` (wanted sun side in the camera frame, `[x,z]`), `suni` sun intensity, `sunc` sun colour, `tint` ground tint, `env`/`bg` sky light/background intensity, `fog` haze density, `focus`/`frange`/`bokeh` depth of field.
- App output: `<name>.jpg`, `<name>.json` (every place a bird can stand: the feet point in pixels, tier b1/b2/b3 by distance (`--tiers=near,mid` metres), dot size 6/5/4 at 1080 px wide, kind, shadow direction, `g` = where it is in the garden in metres; Charlotte also has the squirrel's and the hawk's places in `anchors`), plus `<name>_preview.png` (a few birds where the app would put them) and `<name>_perchmap.png` (every place, coloured by tier) for looking. The script prints, per tier, how many of the largest birds (25x22 dots) fit without touching (keep it at 4 or more), and the smallest radius that links every place in small hops (keep it near 2 m: birds move only to nearby places).
- On this PC's GPU (Adreno, ANGLE D3D11) the driver's mipmap generation comes out black, so the pages build mip chains themselves (`noMip`). SwiftShader renders these pages black; don't use it.
