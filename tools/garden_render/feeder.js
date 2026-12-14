// feeder.js — the feeder on a post, for both gardens: Charlotte has it from the start (CEO 2026-12-01), Kyoto on trial
// (CEO 12/13「京都にも同じフィーダー置いていいよ」).
// An open tray of seed on a wooden post (squirrels reach it; that is the point of feeder_chain). With style=paint, a little cottage
// stands on the same open tray (CEO 12/13「おしゃれなバードフィーダー」): cedar walls, a window of seed behind glass on the front and
// back, a sage-green roof with an overhang. The tray stays open all round. Birds stand on the tray's front and sides, and on the roof ridge.
//
// The steps run in the order backyard.html used before this file existed. Charlotte's picture comes out the same to the pixel.
// `R` is the random-number source used for the seed spilled under the tray.
export async function makeFeeder({ THREE, world, texSet, noMip, R, at, top = 1.0, rotY = 0.3, paint = false }) {
  const TOP = top, HOP = { w: 0.26, d: 0.25, h: 0.22, peak: 0.13 };
  // wood with the same texel size on every face, so a small board shows planks of the right size
  const woodBox = (w, h, d, mat, tile = 1.0) => {
    const g = new THREE.BoxGeometry(w, h, d), uv = g.attributes.uv, dims = [[d, h], [d, h], [w, d], [w, d], [w, h], [w, h]];
    for (let f = 0; f < 6; f++) for (let k = 0; k < 4; k++) { const i = f * 4 + k; uv.setXY(i, uv.getX(i) * dims[f][0] / tile, uv.getY(i) * dims[f][1] / tile); }
    const m = new THREE.Mesh(g, mat); m.castShadow = m.receiveShadow = true; return m; };
  const plank = await texSet("brown_planks_04", 1, 0xc8b090), postWood = await texSet("old_planks_02", 1, 0xa89078);
  const feeder = new THREE.Group(); feeder.position.set(at[0], 0, at[1]); feeder.rotation.y = rotY; world.add(feeder);
  { const post = woodBox(0.09, TOP, 0.09, postWood, 0.7); post.position.y = TOP / 2; feeder.add(post);
    const tray = woodBox(0.64, 0.028, 0.46, plank, 0.9); tray.position.y = TOP + 0.014; feeder.add(tray);
    for (const [w, d, x, z] of [[0.66, 0.02, 0, 0.23], [0.66, 0.02, 0, -0.23], [0.02, 0.44, 0.32, 0], [0.02, 0.44, -0.32, 0]]) { const r = woodBox(w, 0.05, d, plank, 0.9); r.position.set(x, TOP + 0.028 + 0.025, z); feeder.add(r); }
    const brace = woodBox(0.05, 0.05, 0.34, postWood, 0.7); brace.position.y = TOP - 0.035; feeder.add(brace);
    const brace2 = woodBox(0.34, 0.05, 0.05, postWood, 0.7); brace2.position.y = TOP - 0.035; feeder.add(brace2); }
  const seedMat = await texSet("gravel", 1, 0x6e6152); for (const k of ["map", "normalMap", "roughnessMap"]) seedMat[k].repeat.set(1.3, 0.9);
  { const seed = new THREE.Mesh(new THREE.BoxGeometry(0.6, 0.014, 0.42), seedMat); seed.position.y = TOP + 0.034; seed.castShadow = seed.receiveShadow = true; feeder.add(seed); }
  if (paint) { const y0 = TOP + 0.028, cot = new THREE.Group(); cot.position.y = y0; cot.rotation.y = Math.PI / 2; feeder.add(cot);   // the gable end faces you
    const m4 = (g, mat) => { const m = new THREE.Mesh(g, mat); m.castShadow = m.receiveShadow = true; return m; };
    const canvasTex = (S, draw, rep) => { const c = document.createElement("canvas"); c.width = c.height = S; draw(c.getContext("2d"), S); const t = new THREE.CanvasTexture(c);
      t.colorSpace = THREE.SRGBColorSpace; t.wrapS = t.wrapT = THREE.RepeatWrapping; if (rep) t.repeat.set(rep, rep); noMip(t); return t; };
    // painted boards (honey-coloured cedar, four boards to a tile) and painted shingles (sage green, rounded, each row a little shaded)
    const boards = canvasTex(128, (g, S) => { for (let i = 0; i < 4; i++) { const k = 0.94 + ((i * 37) % 9) / 80, gr = g.createLinearGradient(i * 32, 0, i * 32 + 32, 0);
      gr.addColorStop(0, `rgb(${222 * k | 0},${170 * k | 0},${112 * k | 0})`); gr.addColorStop(1, `rgb(${206 * k | 0},${154 * k | 0},${98 * k | 0})`); g.fillStyle = gr; g.fillRect(i * 32, 0, 32, S);
      g.fillStyle = "rgba(90,55,30,0.55)"; g.fillRect(i * 32 + 30, 0, 2, S); } });
    const shingles = canvasTex(256, (g, S) => { g.fillStyle = "#7d9f80"; g.fillRect(0, 0, S, S);
      for (let r = 0; r < 8; r++) for (let c = -1; c < 7; c++) { const x = c * 40 + (r % 2) * 20, y = r * 32, k = 0.92 + ((r * 7 + c * 13) % 10) / 60;
        g.fillStyle = `rgb(${132 * k | 0},${168 * k | 0},${134 * k | 0})`; g.beginPath(); g.moveTo(x + 2, y); g.lineTo(x + 38, y); g.lineTo(x + 38, y + 24); g.quadraticCurveTo(x + 20, y + 34, x + 2, y + 24); g.closePath(); g.fill();
        g.fillStyle = "rgba(40,60,45,0.35)"; g.fillRect(x + 2, y + 27, 36, 3); } });
    shingles.center.set(0.5, 0.5); shingles.rotation = Math.PI / 2;
    const cedar = new THREE.MeshStandardMaterial({ map: boards, roughness: 0.85, name: "feeder_cedar_painted" }), gableWood = new THREE.MeshStandardMaterial({ map: boards.clone(), roughness: 0.85 });
    gableWood.map.repeat.set(1 / 0.1, 1 / 0.1); gableWood.map.needsUpdate = true;
    const roofMat = new THREE.MeshStandardMaterial({ map: shingles, roughness: 0.8 }), trim = new THREE.MeshStandardMaterial({ color: 0xf3eee2, roughness: 0.7 });
    const glassSeed = new THREE.MeshPhysicalMaterial({ map: seedMat.map, normalMap: seedMat.normalMap, color: 0xc2a882, roughness: 0.9, clearcoat: 1, clearcoatRoughness: 0.05 });
    for (const sx of [-1, 1]) {   // the gable ends, pentagons (after the turn, these face you and away from you)
      const sh = new THREE.Shape(); sh.moveTo(-HOP.d / 2, 0); sh.lineTo(HOP.d / 2, 0); sh.lineTo(HOP.d / 2, HOP.h); sh.lineTo(0, HOP.h + HOP.peak); sh.lineTo(-HOP.d / 2, HOP.h); sh.closePath();
      const g = new THREE.ExtrudeGeometry(sh, { depth: 0.018, bevelEnabled: false }); g.rotateY(Math.PI / 2); g.translate(sx * HOP.w / 2 - (sx > 0 ? 0.018 : 0), 0, 0); cot.add(m4(g, gableWood)); }
    for (const sz of [-1, 1]) {   // the long sides: a window of seed between a sill and a lintel, a gap under it where the seed runs out
      const win = m4(new THREE.BoxGeometry(HOP.w - 0.036, HOP.h - 0.07, 0.01), glassSeed); win.position.set(0, 0.025 + (HOP.h - 0.07) / 2, sz * (HOP.d / 2 - 0.01)); cot.add(win);
      const sill = woodBox(HOP.w, 0.022, 0.024, cedar, 0.1); sill.position.set(0, 0.018, sz * (HOP.d / 2 - 0.006)); cot.add(sill);
      const lintel = woodBox(HOP.w, 0.028, 0.024, cedar, 0.1); lintel.position.set(0, HOP.h - 0.016, sz * (HOP.d / 2 - 0.006)); cot.add(lintel); }
    const slope = Math.atan2(HOP.peak, HOP.d / 2), run = Math.hypot(HOP.peak, HOP.d / 2) + 0.055;
    for (const sz of [-1, 1]) {   // the roof: two shingled boards meeting at the ridge, overhanging all round, with a pale edge
      const b = woodBox(HOP.w + 0.12, 0.018, run, roofMat, 0.12); b.rotation.x = sz * slope; b.position.set(0, HOP.h + HOP.peak / 2 + 0.01, sz * (run / 2 - 0.028) * Math.cos(slope)); cot.add(b);
      const edge = m4(new THREE.BoxGeometry(HOP.w + 0.125, 0.008, 0.012), trim); edge.rotation.x = sz * slope; edge.position.set(0, HOP.h + HOP.peak / 2 + 0.01 - Math.sin(slope) * 0 , sz * (run - 0.03) * Math.cos(slope)); edge.position.y -= Math.sin(slope) * (run / 2) ; cot.add(edge); }
    const ridge = m4(new THREE.BoxGeometry(HOP.w + 0.13, 0.022, 0.03), trim); ridge.position.set(0, HOP.h + HOP.peak + 0.014, 0); cot.add(ridge);
    // the tray and its rails in a slightly deeper cedar (their faces were cut for planks 0.9 m to a tile; these boards are 0.1 m to a tile)
    const trayWood = new THREE.MeshStandardMaterial({ map: boards.clone(), color: 0xb9a690, roughness: 0.85, name: "feeder_tray_painted" }); trayWood.map.repeat.set(9, 9); trayWood.map.needsUpdate = true;
    feeder.traverse(o => { if (o.isMesh && o.material === plank) o.material = trayWood; }); }
  // seed spilled on the ground under the tray
  { const sm = await texSet("gravel", 1, 0x6e6152); for (const k of ["map", "normalMap", "roughnessMap"]) sm[k].repeat.set(2.4, 2.4);
    const c = document.createElement("canvas"); c.width = c.height = 128; const g = c.getContext("2d"), grd = g.createRadialGradient(64, 64, 4, 64, 64, 62);
    grd.addColorStop(0, "#bbb"); grd.addColorStop(0.5, "#555"); grd.addColorStop(1, "#000"); g.fillStyle = grd; g.fillRect(0, 0, 128, 128);
    for (let i = 0; i < 1400; i++) { g.fillStyle = "rgba(0,0,0,0.55)"; g.fillRect(R() * 128, R() * 128, 2, 2); }
    const am = new THREE.CanvasTexture(c); noMip(am); Object.assign(sm, { alphaMap: am, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2 });
    const spill = new THREE.Mesh(new THREE.CircleGeometry(0.6, 32), sm); spill.rotation.x = -Math.PI / 2; spill.position.set(at[0] + 0.12, 0.007, at[1] + 0.12); spill.receiveShadow = true; world.add(spill); }
  // where a bird can stand, in the feeder's own coordinates (the page turns them into world points once the garden's matrices are set):
  // the tray, left, middle and right along its front edge and two at the back; with the cottage, two on the roof ridge (it runs toward you)
  const stands = (paint ? [[-0.22, 0.15], [0.0, 0.16], [0.22, 0.15], [-0.27, -0.02], [0.27, -0.02]] : [[-0.2, 0.12], [0.0, 0.14], [0.2, 0.12], [-0.1, -0.1], [0.12, -0.1]])
    .map(([x, z]) => new THREE.Vector3(x, TOP + 0.042, z));
  if (paint) for (const z of [-0.07, 0.07]) stands.push(new THREE.Vector3(0, TOP + 0.028 + HOP.h + HOP.peak + 0.026, z));
  return { feeder, plank, postWood, TOP, HOP, stands };
}
