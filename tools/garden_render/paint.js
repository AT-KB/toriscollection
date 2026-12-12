// The painted-3D look shared by the garden pages (style=paint).
// CEO 12/12: "ドット絵すぎるな、ぼやける、汚い", then three references (mogmek's forest, Where Water Goes, raea's fishing game) and
// "リアル感とか". Read as: shapes and paint are drawn (big leaf masses, no photo grain), the light, sky and water stay real, and
// the picture stays sharp. The birds stay chibi pixel sprites drawn by the app.
//
// Foliage = big painted leaves on cards that face the camera. Each card corner's normal points out of its clump (and a little out
// of the whole crown), so a clump shades like one soft ball while its outline stays leafy: the usual way painted 3D trees are made.
export function makePainter({ THREE, scene, world, camera, noMip, log, seed = 3 }) {
  let ps = seed; const PR = () => (ps = (ps * 16807) % 2147483647) / 2147483647;
  const rgb = (c, k) => `rgb(${Math.round(c[0] * k)},${Math.round(c[1] * k)},${Math.round(c[2] * k)})`;

  // double-sided cards keep the normals we give them on both faces (no flip on the back face)
  const keepNormals = m => {
    m.onBeforeCompile = sh => { const a = THREE.ShaderChunk.normal_fragment_begin, b = a.replace("normal *= faceDirection;", "");
      if (a === b) log("paint: normal chunk not patched"); sh.fragmentShader = sh.fragmentShader.replace("#include <normal_fragment_begin>", b); };
    m.customProgramCacheKey = () => "keepNormals"; return m; };

  // a painted texture: colour on an opaque map (gaps filled with the mean colour, so no dark fringes), the cut-out in an alpha map
  const paintedTex = (S, draw) => { const c = document.createElement("canvas"); c.width = c.height = S; const g = c.getContext("2d"); draw(g, S);
    const id = g.getImageData(0, 0, S, S), d = id.data; let r = 0, gg = 0, b = 0, n = 0;
    for (let i = 0; i < d.length; i += 4) if (d[i + 3] > 200) { r += d[i]; gg += d[i + 1]; b += d[i + 2]; n++; }
    r /= n || 1; gg /= n || 1; b /= n || 1;
    const ac = document.createElement("canvas"); ac.width = ac.height = S; const ag = ac.getContext("2d"), ad = ag.createImageData(S, S);
    for (let i = 0; i < d.length; i += 4) { const a = d[i + 3]; ad.data[i] = ad.data[i + 1] = ad.data[i + 2] = a; ad.data[i + 3] = 255;
      if (a < 250) { const t = a / 255; d[i] = d[i] * t + r * (1 - t); d[i + 1] = d[i + 1] * t + gg * (1 - t); d[i + 2] = d[i + 2] * t + b * (1 - t); } d[i + 3] = 255; }
    g.putImageData(id, 0, 0); ag.putImageData(ad, 0, 0);
    const map = new THREE.CanvasTexture(c), alphaMap = new THREE.CanvasTexture(ac); map.colorSpace = THREE.SRGBColorSpace;
    noMip(map); noMip(alphaMap, true); return { map, alphaMap }; };

  // one leaf: a soft shadow on what is under it, a gradient from the stem to the tip, a pale midrib
  const leaf = (g, x, y, len, wid, ang, c0, c1) => { g.save(); g.translate(x, y); g.rotate(ang);
    const shape = () => { g.beginPath(); g.moveTo(0, 0); g.bezierCurveTo(len * 0.25, -wid * 1.05, len * 0.7, -wid * 0.8, len, 0); g.bezierCurveTo(len * 0.7, wid * 0.8, len * 0.25, wid * 1.05, 0, 0); };
    g.save(); g.translate(2.5, 4); g.fillStyle = "rgba(10,30,20,0.28)"; shape(); g.fill(); g.restore();
    const gr = g.createLinearGradient(0, 0, len, 0); gr.addColorStop(0, c0); gr.addColorStop(1, c1); g.fillStyle = gr; shape(); g.fill();
    g.strokeStyle = "rgba(235,245,200,0.18)"; g.lineWidth = Math.max(1, wid * 0.09); g.beginPath(); g.moveTo(len * 0.08, 0); g.quadraticCurveTo(len * 0.5, -wid * 0.08, len * 0.86, 0); g.stroke(); g.restore(); };
  // a spray of leaves hanging from a few twig points in the upper half (leaves point down and out, like layered foliage);
  // the ones drawn last (in front) are a little lighter
  const leafCluster = (base, tip, n) => paintedTex(256, (g, S) => {
    const twigs = [[0.5, 0.26], [0.3, 0.36], [0.7, 0.34], [0.42, 0.5], [0.6, 0.52]].map(([x, y]) => [x * S, y * S]), L = [];
    for (let i = 0; i < n; i++) { const [tx, ty] = twigs[i % twigs.length], side = PR() < 0.5 ? -1 : 1, ang = Math.PI / 2 + side * (0.25 + PR() * 1.05);
      L.push({ x: tx + (PR() - 0.5) * 22, y: ty + (PR() - 0.5) * 16, ang, z: PR() }); }
    L.sort((p, q) => p.z - q.z).forEach((l, i) => { const len = 50 + PR() * 38, wid = 14 + PR() * 8, k = 0.7 + 0.34 * i / n + (PR() - 0.5) * 0.1;
      leaf(g, l.x, l.y, len, wid, l.ang, rgb(base, k), rgb(tip, k)); }); });
  const cardMat = (t, opts = {}) => keepNormals(new THREE.MeshStandardMaterial({ map: t.map, alphaMap: t.alphaMap, alphaTest: 0.5, side: THREE.DoubleSide, roughness: 0.9, ...opts }));
  const leafMat = (t, color) => cardMat(t, { color: color || 0xffffff });

  // cards facing the camera; each corner's normal points out of its clump (and a little out of the whole crown)
  camera.updateMatrixWorld(true);
  const camR = new THREE.Vector3().setFromMatrixColumn(camera.matrixWorld, 0), camU = new THREE.Vector3().setFromMatrixColumn(camera.matrixWorld, 1);
  const buildCards = (cards, mat) => { const P = [], N = [], U = [], I = []; const v = new THREE.Vector3(), n = new THREE.Vector3();
    for (const c of cards) { const ca = Math.cos(c.spin), sa = Math.sin(c.spin), base = P.length / 3;
      for (const [cx, cy, u, w] of [[-0.5, -0.5, 0, 0], [0.5, -0.5, 1, 0], [0.5, 0.5, 1, 1], [-0.5, 0.5, 0, 1], [0, 0, 0.5, 0.5]]) {
        const rx = (cx * ca - cy * sa) * c.s, ry = (cx * sa + cy * ca) * c.s; v.copy(c.p).addScaledVector(camR, rx).addScaledVector(camU, ry);
        n.copy(v).sub(c.clump).normalize().add(v.clone().sub(c.crown).normalize().multiplyScalar(c.crownW ?? 0.6)).add(new THREE.Vector3(0, 0.2, 0)).normalize();
        P.push(v.x, v.y, v.z); N.push(n.x, n.y, n.z); U.push(u, w); }
      I.push(base, base + 1, base + 4, base + 1, base + 2, base + 4, base + 2, base + 3, base + 4, base + 3, base, base + 4); }
    const g = new THREE.BufferGeometry(); g.setAttribute("position", new THREE.Float32BufferAttribute(P, 3)); g.setAttribute("normal", new THREE.Float32BufferAttribute(N, 3));
    g.setAttribute("uv", new THREE.Float32BufferAttribute(U, 2)); g.setIndex(I); const m = new THREE.Mesh(g, mat); m.castShadow = m.receiveShadow = true; scene.add(m); return cards.length; };

  // the leaves of a plant (its meshes whose material name matches re) -> clumps -> cards on the outer part of each clump
  const foliage = (root, re, cell, per, size, mat, crownW) => {
    const pts = [], v = new THREE.Vector3(); root.updateMatrixWorld(true);
    root.traverse(o => { if (o.isMesh && re.test(o.material.name || "")) { const pos = o.geometry.attributes.position;
      for (let i = 0; i < pos.count; i += 3) pts.push(v.fromBufferAttribute(pos, i).applyMatrix4(o.matrixWorld).clone()); o.visible = false; } });
    if (!pts.length) { log("paint: no leaves in", root.name); return 0; }
    const cells = new Map(); for (const p of pts) { const key = Math.floor(p.x / cell) + "," + Math.floor(p.y / cell) + "," + Math.floor(p.z / cell);
      const c = cells.get(key) || { x: 0, y: 0, z: 0, n: 0 }; c.x += p.x; c.y += p.y; c.z += p.z; c.n++; cells.set(key, c); }
    const min = Math.max(3, pts.length / cells.size * 0.25);
    const clumps = [...cells.values()].filter(c => c.n >= min).map(c => new THREE.Vector3(c.x / c.n, c.y / c.n, c.z / c.n));
    const crown = clumps.reduce((a, c) => a.add(c), new THREE.Vector3()).multiplyScalar(1 / clumps.length), cards = [];
    for (const c of clumps) for (let j = 0; j < per; j++) { const d = new THREE.Vector3(PR() * 2 - 1, PR() * 2 - 1, PR() * 2 - 1); if (d.lengthSq() > 1) { j--; continue; }
      cards.push({ p: c.clone().addScaledVector(d, cell * 0.55), s: size[0] + PR() * (size[1] - size[0]), spin: (PR() - 0.5) * 1.2, clump: c, crown, crownW }); }
    log("paint:", root.name || "?", "clumps", clumps.length, "cards", buildCards(cards, mat)); return clumps.length; };

  // rounded plants given as domes in garden coordinates {x, z, r, h?} (clipped shrubs, tall shrubs): clumps on the skin, cards on the clumps
  const domes = (list, mat, { hk = 0.6, size = [0.55, 0.8], maxCard = 0.75 } = {}) => { const cards = [];
    for (const md of list) { const h = md.h ?? md.r * hk, s0 = Math.min(maxCard, md.r * size[0]), s1 = Math.min(maxCard * 1.3, md.r * size[1]), sm = (s0 + s1) / 2;
      const n = Math.max(12, Math.round(4.8 * 2 * Math.PI * md.r * Math.max(h, md.r * 0.5) / (sm * sm))), top = world.localToWorld(new THREE.Vector3(md.x, h * 0.55, md.z));
      for (let i = 0; i < n; i++) { const u = PR() * Math.PI * 2, vv = Math.acos(1 - PR()), nn = new THREE.Vector3(Math.sin(vv) * Math.cos(u), Math.cos(vv), Math.sin(vv) * Math.sin(u));
        const c = world.localToWorld(new THREE.Vector3(md.x + nn.x * md.r * 0.75, Math.max(Math.min(0.12, h * 0.3), nn.y * h), md.z + nn.z * md.r * 0.75));
        for (let j = 0; j < 4; j++) { const d = new THREE.Vector3(PR() * 2 - 1, PR() * 2 - 1, PR() * 2 - 1).normalize();
          cards.push({ p: c.clone().addScaledVector(d, md.r * 0.22 * PR()), s: s0 + PR() * (s1 - s0), spin: (PR() - 0.5) * 1.2, clump: c, crown: top, crownW: 1.0 }); } } }
    return buildCards(cards, mat); };

  // the woods across the open ground: crowns {x, z, r, h} in garden coordinates, as painted clumps on each crown
  const farWoods = (crowns, mat) => { const cards = [];
    for (const md of crowns) { const base = world.localToWorld(new THREE.Vector3(md.x, md.h * 0.45, md.z));
      for (let i = 0; i < 24; i++) { const u = PR() * Math.PI * 2, vv = Math.acos(1 - 1.05 * PR());
        const c = world.localToWorld(new THREE.Vector3(md.x + Math.sin(vv) * Math.cos(u) * md.r * 0.85, Math.cos(vv) * md.h * 0.9, md.z + Math.sin(vv) * Math.sin(u) * md.r * 0.85));
        for (let j = 0; j < 8; j++) { const d = new THREE.Vector3(PR() * 2 - 1, PR() * 2 - 1, PR() * 2 - 1).normalize();
          cards.push({ p: c.clone().addScaledVector(d, md.r * 0.3 * PR()), s: 2.2 + PR() * 1.6, spin: (PR() - 0.5) * 1.2, clump: c, crown: base, crownW: 0.8 }); } } }
    log("paint: far cards", buildCards(cards, mat)); };

  // conifers on a far slope ([{o, h}], the scanned saplings are hidden): painted spires, tiers of drooping needle sprays on a narrow cone
  const spires = (firs, dark = [26, 56, 50], light = [80, 116, 88]) => {
    const needleT = paintedTex(256, (g, S) => { for (let i = 0; i < 46; i++) { const x = S * (0.15 + PR() * 0.7), y = S * (0.12 + PR() * 0.5), len = 60 + PR() * 70, k = 0.72 + 0.34 * i / 46;
      const ang = Math.PI / 2 + (x < S / 2 ? 1 : -1) * (0.5 + PR() * 0.7); g.save(); g.translate(x, y); g.rotate(ang);
      const gr = g.createLinearGradient(0, 0, len, 0); gr.addColorStop(0, rgb(dark, k)); gr.addColorStop(1, rgb(light, k)); g.fillStyle = gr;
      g.beginPath(); g.moveTo(0, -5); g.quadraticCurveTo(len * 0.6, -9, len, 0); g.quadraticCurveTo(len * 0.6, 9, 0, 5); g.fill(); g.restore(); } });
    const mat = leafMat(needleT), cards = [];
    for (const f of firs) { f.o.visible = false; f.o.updateMatrixWorld(true); const base = new THREE.Vector3().setFromMatrixPosition(f.o.matrixWorld), h = f.h, R0 = h * 0.17;
      for (let y = h * 0.22; y < h; y += 0.9) { const t = (y - h * 0.22) / (h * 0.78), r = R0 * Math.pow(1 - t, 0.85) + 0.3, ring = Math.max(2, Math.round(r * 2.2));
        for (let j = 0; j < ring; j++) { const a = (j / ring + PR() * 0.3) * Math.PI * 2, c = base.clone().add(new THREE.Vector3(Math.cos(a) * r * 0.7, y, Math.sin(a) * r * 0.7));
          cards.push({ p: c, s: 1.4 + r * 0.9, spin: (PR() - 0.5) * 0.5, clump: base.clone().add(new THREE.Vector3(0, y + 0.8, 0)), crown: base.clone().add(new THREE.Vector3(0, h * 0.55, 0)), crownW: 0.3 }); } } }
    log("paint: spire cards", buildCards(cards, mat)); };

  // grass: painted tufts (two crossed cards, lit like the ground under them, each a slightly different green) and a few small flowers
  const crossGeo = () => { const a = new THREE.PlaneGeometry(1, 1); a.translate(0, 0.5, 0); const b = a.clone(); b.rotateY(Math.PI / 2);
    const g = new THREE.BufferGeometry(); g.setAttribute("position", new THREE.Float32BufferAttribute([...a.attributes.position.array, ...b.attributes.position.array], 3));
    g.setAttribute("uv", new THREE.Float32BufferAttribute([...a.attributes.uv.array, ...b.attributes.uv.array], 2)); g.setIndex([...a.index.array, ...[...b.index.array].map(i => i + 4)]);
    g.setAttribute("normal", new THREE.Float32BufferAttribute(new Array(8).fill([0, 1, 0]).flat(), 3)); return g; };
  const flowerT = (petal, centre, n) => paintedTex(64, (g, S) => { g.translate(S / 2, S / 2);
    for (let i = 0; i < n; i++) { g.rotate(Math.PI * 2 / n); g.fillStyle = petal; g.beginPath(); g.ellipse(0, -S * 0.24, S * 0.09, S * 0.2, 0, 0, Math.PI * 2); g.fill(); }
    g.fillStyle = centre; g.beginPath(); g.arc(0, 0, S * 0.11, 0, Math.PI * 2); g.fill(); });
  const flowerGeo = new THREE.PlaneGeometry(1, 1); flowerGeo.rotateX(-Math.PI / 2 + 0.6);   // tipped toward the camera a little
  const meadow = ({ scatter, qy, free, area, tufts, height = [0.11, 0.24], lo = [44, 82, 36], hi = [112, 150, 58], blades = 30, flowers = [], farea }) => {
    const tex = paintedTex(128, (g, S) => { for (let i = 0; i < blades; i++) { const x = 14 + PR() * (S - 28), h = S * (0.4 + PR() * 0.55), lean = (PR() - 0.5) * 34, k = 0.78 + PR() * 0.34;
      const gr = g.createLinearGradient(0, S, 0, S - h); gr.addColorStop(0, rgb(lo, k)); gr.addColorStop(1, rgb(hi, k)); g.fillStyle = gr;
      g.beginPath(); g.moveTo(x - 4, S); g.quadraticCurveTo(x + lean * 0.3, S - h * 0.6, x + lean, S - h); g.quadraticCurveTo(x + lean * 0.35 + 2.5, S - h * 0.55, x + 4, S); g.fill(); } });
    const [x0, x1, z0, z1] = area;
    const ims = scatter([crossGeo()], cardMat(tex, { roughness: 1 }), tufts, () => { const x = x0 + PR() * (x1 - x0), z = z0 + PR() * (z1 - z0); if (!free(x, z)) return null;
      const k = height[0] + PR() * (height[1] - height[0]); return { p: new THREE.Vector3(x, 0, z), q: qy(PR() * 6.28), s: new THREE.Vector3(k * 1.6, k, k * 1.6) }; });
    const col = new THREE.Color(); for (const im of ims) { for (let i = 0; i < im.count; i++) { const v = 0.84 + PR() * 0.26; im.setColorAt(i, col.setRGB(v * (0.94 + PR() * 0.12), v, v * (0.9 + PR() * 0.1))); } im.instanceColor.needsUpdate = true; }
    const [fx0, fx1, fz0, fz1] = farea || area;
    for (const [petal, centre, n, count, size] of flowers) scatter([flowerGeo], cardMat(flowerT(petal, centre, n), { roughness: 0.8 }), count, () => {
      const x = fx0 + PR() * (fx1 - fx0), z = fz0 + PR() * (fz1 - fz0); if (!free(x, z)) return null; const k = size[0] + PR() * (size[1] - size[0]);
      return { p: new THREE.Vector3(x, 0.06 + PR() * 0.1, z), q: qy(PR() * 0.6 - 0.3), s: new THREE.Vector3(k, k, k) }; }); };

  // wood, stone, paths: their own colours with the fine photo grain painted out (Kuwahara: each pixel takes the mean of the calmest
  // of its four neighbouring squares, so the edges between tones stay sharp), and the fine bumps turned down
  const kuwahara = (img, rad) => { const w = img.width, h = img.height, W2 = w + 2 * rad, H2 = h + 2 * rad;
    const c = document.createElement("canvas"); c.width = W2; c.height = H2; const g = c.getContext("2d");
    for (const ox of [-w, 0, w]) for (const oy of [-h, 0, h]) g.drawImage(img, rad + ox, rad + oy, w, h);   // wrapped, so tiling textures stay seamless
    const d = g.getImageData(0, 0, W2, H2).data, S = (W2 + 1) * (H2 + 1), sr = new Float64Array(S), sg = new Float64Array(S), sb = new Float64Array(S), sl = new Float64Array(S), sq = new Float64Array(S);
    for (let y = 0; y < H2; y++) { let ar = 0, ag = 0, ab = 0, al = 0, aq = 0;
      for (let x = 0; x < W2; x++) { const i = (y * W2 + x) * 4, l = 0.3 * d[i] + 0.59 * d[i + 1] + 0.11 * d[i + 2]; ar += d[i]; ag += d[i + 1]; ab += d[i + 2]; al += l; aq += l * l;
        const k = (y + 1) * (W2 + 1) + x + 1, u = k - (W2 + 1); sr[k] = sr[u] + ar; sg[k] = sg[u] + ag; sb[k] = sb[u] + ab; sl[k] = sl[u] + al; sq[k] = sq[u] + aq; } }
    const box = (A, x0, y0, x1, y1) => A[(y1 + 1) * (W2 + 1) + x1 + 1] - A[y0 * (W2 + 1) + x1 + 1] - A[(y1 + 1) * (W2 + 1) + x0] + A[y0 * (W2 + 1) + x0];
    const oc = document.createElement("canvas"); oc.width = w; oc.height = h; const og = oc.getContext("2d"), od = og.createImageData(w, h), n = (rad + 1) * (rad + 1);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const X = x + rad, Y = y + rad; let best = 1e18, bq = null;
      for (const [x0, y0] of [[X - rad, Y - rad], [X, Y - rad], [X - rad, Y], [X, Y]]) { const m = box(sl, x0, y0, x0 + rad, y0 + rad) / n, v = box(sq, x0, y0, x0 + rad, y0 + rad) / n - m * m;
        if (v < best) { best = v; bq = [x0, y0]; } }
      const [x0, y0] = bq, o = (y * w + x) * 4; od.data[o] = box(sr, x0, y0, x0 + rad, y0 + rad) / n; od.data[o + 1] = box(sg, x0, y0, x0 + rad, y0 + rad) / n; od.data[o + 2] = box(sb, x0, y0, x0 + rad, y0 + rad) / n; od.data[o + 3] = 255; }
    og.putImageData(od, 0, 0); return oc; };
  const paintTextures = (test, KR = 4) => { const painted = new Map();
    scene.traverse(o => { if (!o.isMesh || !o.visible || !o.material || o.material.isShaderMaterial) return; const m = o.material;
      if (!m.map || !m.map.image || !test(m)) return;
      if (!painted.has(m.map)) { const src = m.map.mipmaps && m.map.mipmaps[0] || m.map.image, t = new THREE.CanvasTexture(kuwahara(src, src.width > 1500 ? KR * 2 : KR));
        t.wrapS = m.map.wrapS; t.wrapT = m.map.wrapT; t.repeat.copy(m.map.repeat); t.offset.copy(m.map.offset); t.flipY = m.map.flipY; t.colorSpace = THREE.SRGBColorSpace; noMip(t); painted.set(m.map, t); }
      m.map = painted.get(m.map); if (m.normalMap) m.normalScale = new THREE.Vector2(0.45, 0.45); m.needsUpdate = true; });
    log("paint: painted textures", painted.size); };

  return { PR, rgb, keepNormals, paintedTex, leafCluster, cardMat, leafMat, buildCards, foliage, domes, farWoods, spires, meadow, flowerT, flowerGeo, paintTextures };
}
