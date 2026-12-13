// Planted plants drawn in the painted style (trial, CEO 12/13「植える植物わどこだ」). The player's plant stands on one of the four
// planting spots of the garden and is drawn like the rest of the painted garden (paint.js): a short trunk or stems (tubes with
// painted bark), leaf sprays on camera-facing cards, and the plant's own berries, fruit or flowers painted into some of the sprays,
// so each kind reads at a glance. The picture has no seasons (CEO), so each plant shows the look it is known by (persimmon with
// its fruit, nandina with its berries, yabu-tsubaki with its flowers).
// All 32 kinds of the game (Kyoto 17, Charlotte 15): trees as a short trunk under a round crown, shrubs as a round dome, conifers as a
// small cone or (アカマツ) a garden pine with three cloud pads, grasses (ススキ・イネ) as a clump of painted blades.
// CEO 12/13 after the first look:「茎が長すぎる」「もっと背が低く可愛い感じ」「いろんな木を植えるからシンプルがいい」「ナンテンはいい感じ」.
// plant(id, [x, z]) returns { perches: [{ g, kind }] }: places on the plant where a bird can sit, in garden metres.
export function makePlants({ THREE, world, camera, P, log, seed = 101 }) {
  let ps = seed; const R = () => (ps = (ps * 16807) % 2147483647) / 2147483647;
  const rnd = (a, b) => a + R() * (b - a), rgb = P.rgb, V = (x, y, z) => new THREE.Vector3(x, y, z), W = v => world.localToWorld(v.clone());

  // ---------- painted parts ----------
  // a smooth outline through control points (upper margin from the stalk to the tip), mirrored for the lower margin
  const sym = (g, pts, len, wid) => { const P2 = pts.map(([u, v]) => [u * len, v * wid]), M = [...P2].reverse().map(([u, v]) => [u, -v]), all = [...P2, ...M.slice(1)];
    g.moveTo(...all[0]); for (let i = 1; i < all.length - 1; i++) g.quadraticCurveTo(...all[i], (all[i][0] + all[i + 1][0]) / 2, (all[i][1] + all[i + 1][1]) / 2); g.lineTo(...all[all.length - 1]); g.closePath(); };
  const leafPath = (g, shape, len, wid) => { g.beginPath();
    if (shape === "oak") {   // white oak: rounded lobes along the midrib (circles on a narrow core, filled as one shape)
      g.ellipse(len * 0.5, 0, len * 0.5, wid * 0.32, 0, 0, 7);
      for (const [t, w] of [[0.2, 0.6], [0.42, 0.95], [0.64, 0.85], [0.84, 0.55]]) for (const sd of [-1, 1]) { g.moveTo(len * t + wid * 0.4 * w, sd * wid * 0.55 * w); g.arc(len * t, sd * wid * 0.55 * w, wid * 0.4 * w, 0, 7); }
      g.moveTo(len * 0.98, 0); g.arc(len * 0.9, 0, wid * 0.24, 0, 7); return; }
    if (shape === "tulip") { sym(g, [[0, 0], [0.04, -0.45], [0.18, -0.85], [0.38, -1.0], [0.46, -0.78], [0.52, -0.62], [0.7, -0.72], [0.94, -0.86], [0.97, -0.55], [0.9, -0.18], [0.84, 0]], len, wid); return; }
    if (shape === "palm" || shape === "palm5") { const n = shape === "palm" ? 7 : 5, spread = shape === "palm" ? 2.7 : 2.3; g.moveTo(0, 0);   // a maple leaf: pointed lobes fanned out from the stalk
      for (let i = 0; i < n; i++) { const t = i / (n - 1) - 0.5, a = t * spread, L = len * (1 - Math.pow(Math.abs(t) * 2, 1.6) * 0.42);
        g.lineTo(Math.cos(a - 0.21) * L * 0.36, Math.sin(a - 0.21) * L * 0.36);
        g.quadraticCurveTo(Math.cos(a - 0.13) * L * 0.78, Math.sin(a - 0.13) * L * 0.78, Math.cos(a) * L, Math.sin(a) * L);
        g.quadraticCurveTo(Math.cos(a + 0.13) * L * 0.78, Math.sin(a + 0.13) * L * 0.78, Math.cos(a + 0.21) * L * 0.36, Math.sin(a + 0.21) * L * 0.36); }
      g.closePath(); return; }
    const k = shape === "heart" ? [-0.12, 1.5, 0.66, 0.9] : shape === "lance" ? [0.3, 0.95, 0.72, 0.55] : [0.25, 1.05, 0.7, 0.8];
    g.moveTo(0, 0); g.bezierCurveTo(len * k[0], -wid * k[1], len * k[2], -wid * k[3], len, 0); g.bezierCurveTo(len * k[2], wid * k[3], len * k[0], wid * k[1], 0, 0); };
  const drawLeaf = (g, l) => { const { x, y, ang, len, wid, c0, c1, shape, gloss } = l; g.save(); g.translate(x, y); g.rotate(ang);
    g.save(); g.translate(2.5, 4); g.fillStyle = "rgba(10,30,20,0.28)"; leafPath(g, shape, len, wid); g.fill(); g.restore();
    const gr = g.createLinearGradient(0, 0, len, 0); gr.addColorStop(0, c0); gr.addColorStop(1, c1); g.fillStyle = gr; leafPath(g, shape, len, wid); g.fill();
    if (gloss) { g.strokeStyle = `rgba(255,255,235,${gloss})`; g.lineCap = "round"; g.lineWidth = Math.max(1.5, wid * 0.16);
      g.beginPath(); g.moveTo(len * 0.22, -wid * 0.3); g.quadraticCurveTo(len * 0.5, -wid * 0.5, len * 0.78, -wid * 0.16); g.stroke(); }
    g.strokeStyle = "rgba(235,245,200,0.2)"; g.lineWidth = Math.max(1, (shape === "palm" || shape === "palm5" ? len * 0.2 : wid) * 0.08);
    if (shape === "palm" || shape === "palm5") { const n = shape === "palm" ? 7 : 5, spread = shape === "palm" ? 2.7 : 2.3; for (let i = 0; i < n; i++) { const a = (i / (n - 1) - 0.5) * spread; g.beginPath(); g.moveTo(0, 0); g.lineTo(Math.cos(a) * len * 0.72, Math.sin(a) * len * 0.72); g.stroke(); } }
    else { g.beginPath(); g.moveTo(len * 0.08, 0); g.quadraticCurveTo(len * 0.5, -wid * 0.08, len * 0.86, 0); g.stroke(); }
    g.restore(); };
  // a glossy berry or fruit: a dark rim below, the colour, a highlight
  const berry = (g, x, y, r, col) => { g.fillStyle = rgb(col, 0.42); g.beginPath(); g.arc(x + r * 0.12, y + r * 0.18, r * 1.06, 0, 7); g.fill();
    const gr = g.createRadialGradient(x - r * 0.35, y - r * 0.4, r * 0.1, x, y, r); gr.addColorStop(0, rgb(col, 1.3)); gr.addColorStop(0.55, rgb(col, 1)); gr.addColorStop(1, rgb(col, 0.66));
    g.fillStyle = gr; g.beginPath(); g.arc(x, y, r, 0, 7); g.fill();
    g.fillStyle = "rgba(255,255,255,0.7)"; g.beginPath(); g.arc(x - r * 0.36, y - r * 0.38, Math.max(1, r * 0.22), 0, 7); g.fill(); };
  const stalk = (g, col, w, pts) => { g.strokeStyle = col; g.lineWidth = w; g.lineCap = "round"; g.beginPath(); g.moveTo(...pts[0]);
    if (pts.length === 3) g.quadraticCurveTo(...pts[1], ...pts[2]); else g.lineTo(...pts[1]); g.stroke(); };
  // a flower seen from the front: round petals around a tuft of stamens
  const bloom = (g, x, y, r, petal, centre, n = 5) => { g.save(); g.translate(x, y); g.rotate(R() * 6.28);
    for (let i = 0; i < n; i++) { g.rotate(Math.PI * 2 / n);
      g.fillStyle = "rgba(50,10,10,0.25)"; g.beginPath(); g.ellipse(1.5, -r * 0.48 + 2.5, r * 0.44, r * 0.56, 0, 0, 7); g.fill();
      const gr = g.createRadialGradient(0, -r * 0.15, r * 0.05, 0, -r * 0.5, r * 0.7); gr.addColorStop(0, rgb(petal, 0.62)); gr.addColorStop(1, rgb(petal, 1.1));
      g.fillStyle = gr; g.beginPath(); g.ellipse(0, -r * 0.48, r * 0.44, r * 0.56, 0, 0, 7); g.fill(); }
    for (let i = 0; i < 16; i++) { const a = R() * 6.28, d = R() * r * 0.24; g.fillStyle = rgb(centre, 0.8 + R() * 0.35); g.beginPath(); g.arc(Math.cos(a) * d, Math.sin(a) * d, r * 0.08, 0, 7); g.fill(); }
    g.restore(); };

  // a spray: leaves hanging from a few twig points, extras (berries, fruit, flowers) mixed in at random depths
  const TWIGS = [[0.5, 0.26], [0.3, 0.36], [0.7, 0.34], [0.42, 0.5], [0.6, 0.52]];
  const spray = ({ n = 30, shape = "ovate", len = [50, 88], wid = [14, 22], base, tip, gloss = 0, extras = [], twigs = TWIGS, droop = [0.25, 1.3], S = 256 }) =>
    P.paintedTex(S, (g) => { const items = [];
      for (let i = 0; i < n; i++) { const [tx, ty] = twigs[i % twigs.length], side = R() < 0.5 ? -1 : 1;
        items.push({ z: R(), leaf: { x: tx * S + (R() - 0.5) * 22, y: ty * S + (R() - 0.5) * 16, ang: Math.PI / 2 + side * rnd(...droop), len: rnd(...len), wid: rnd(...wid), shape, gloss } }); }
      for (const e of extras) items.push({ z: e.z ?? rnd(0.45, 1), e });
      items.sort((a, b) => a.z - b.z).forEach((it, i) => { if (it.leaf) { const k = 0.7 + 0.34 * i / items.length + (R() - 0.5) * 0.1; drawLeaf(g, { ...it.leaf, c0: rgb(base, k), c1: rgb(tip, k) }); } else it.e.draw(g, S); }); });
  const mat = t => P.leafMat(t);
  const barkMat = (c0, c1) => { const t = P.paintedTex(128, (g, S) => { g.fillStyle = rgb(c0, 1); g.fillRect(0, 0, S, S);
      for (let i = 0; i < 70; i++) { g.fillStyle = rgb(R() < 0.5 ? c0 : c1, 0.75 + R() * 0.5); g.fillRect(0, R() * S, S, 1 + R() * 4); } });   // streaks along the stem
    t.map.wrapS = t.map.wrapT = THREE.RepeatWrapping; t.map.needsUpdate = true; return new THREE.MeshStandardMaterial({ map: t.map, roughness: 0.95 }); };
  // a stem: a tapered tube along a smooth curve through garden points
  const tube = (pts, r0, r1, m) => { const curve = new THREE.CatmullRomCurve3(pts), segs = Math.max(6, pts.length * 4), rad = 8, geo = new THREE.TubeGeometry(curve, segs, 1, rad, false), pos = geo.attributes.position;
    for (let i = 0; i <= segs; i++) { const c = curve.getPointAt(i / segs), r = r0 + (r1 - r0) * i / segs;
      for (let j = 0; j <= rad; j++) { const k = i * (rad + 1) + j; pos.setXYZ(k, c.x + (pos.getX(k) - c.x) * r, c.y + (pos.getY(k) - c.y) * r, c.z + (pos.getZ(k) - c.z) * r); } }
    pos.needsUpdate = true; geo.computeVertexNormals(); const me = new THREE.Mesh(geo, m); me.castShadow = me.receiveShadow = true; world.add(me); return curve; };
  // cards around a clump (garden coordinates): flat < 1 squashes the clump into a layer, as maples and dogwoods hold their leaves
  const clump = (cards, c, r, n, s, crown, { crownW = 0.7, flat = 1, m } = {}) => { const cw = W(c), crw = W(crown);
    for (let j = 0; j < n; j++) { let d; do d = V(R() * 2 - 1, R() * 2 - 1, R() * 2 - 1); while (d.lengthSq() > 1); d.y *= flat;
      cards.push({ p: W(c.clone().addScaledVector(d, r)), s: rnd(...s), spin: (R() - 0.5) * 1.2, clump: cw, crown: crw, crownW, m }); } };
  // build the cards, each with its own spray (plain leaves, or leaves with berries / fruit / flowers)
  const flush = (cards) => { const by = new Map(); for (const c of cards) { if (!by.has(c.m)) by.set(c.m, []); by.get(c.m).push(c); }
    let n = 0; for (const [m, cs] of by) n += P.buildCards(cs, m); return n; };
  const pick = (list) => { let t = R() * list.reduce((a, [w]) => a + w, 0); for (const [w, m] of list) { if ((t -= w) <= 0) return m; } return list[list.length - 1][1]; };
  // a young tree, drawn simply and small (CEO 12/13「茎が長すぎる」「もっと背が低く可愛い感じ」「いろんな木を植えるからシンプルがいい」):
  // a short trunk under one round crown of painted leaf cards. Kinds differ only by the crown's proportions, the leaves and their fruit or flowers.
  const ballTree = (x, z, o) => { const { trunk = 0.4, rx = 0.55, ry = 0.5, mats, bark, lean = 0.04, cpc = 7, cs = [0.32, 0.46], cr = 0.2, r0 = 0.05 } = o, cards = [];
    const cy = trunk + ry * 0.85, crown = V(x + lean, cy, z);
    tube([V(x, -0.05, z), V(x + lean * 0.4, trunk * 0.6, z), V(x + lean, cy, z)], r0, r0 * 0.55, bark);
    const n = Math.max(12, Math.round(4 * Math.PI * rx * ry / (cr * cr * 3.2)));
    for (let i = 0; i < n; i++) { const u = R() * Math.PI * 2, cv = 1 - 1.84 * R(), sv = Math.sqrt(1 - cv * cv);   // all round but the underside
      clump(cards, V(x + lean + sv * Math.cos(u) * rx * 0.82, cy + cv * ry * 0.82, z + sv * Math.sin(u) * rx * 0.82), cr, cpc, cs, crown, { crownW: 1.0, m: pick(mats) }); }
    return { n: flush(cards), top: V(x + lean, cy + ry * 0.92, z + 0.08), side: V(x + lean + rx * 0.6, cy + ry * 0.5, z + rx * 0.45) }; };
  // a rounded shrub or a bushy small tree: clumps on an egg shape over a short stem
  const bush = (x, z, o) => { const { r, h, mats, bark, cpc = 7, cs = [0.3, 0.44], cr = 0.2, y0 = 0.15 } = o, cards = [];
    if (bark) tube([V(x, -0.05, z), V(x + 0.02, y0 + 0.15, z), V(x + 0.03, y0 + h * 0.35, z)], 0.045, 0.025, bark);
    const crown = V(x, y0 + h * 0.5, z), n = Math.max(10, Math.round(2.6 * Math.PI * r * h / (cr * cr * 2.2)));
    for (let i = 0; i < n; i++) { const u = R() * Math.PI * 2, v = Math.acos(1 - 1.9 * R()), sv = Math.sin(v);
      const c = V(x + sv * Math.cos(u) * r * 0.82, y0 + h * 0.5 + Math.cos(v) * h * 0.46, z + sv * Math.sin(u) * r * 0.82);
      clump(cards, c, cr, cpc, cs, crown, { crownW: 1.0, m: pick(mats) }); }
    return { n: flush(cards), crown, top: V(x, y0 + h * 0.95, z), side: V(x + r * 0.55, y0 + h * 0.75, z + r * 0.5) }; };

  // ---------- the kinds ----------
  // Small and simple (CEO 12/13): trees are a short trunk under a round crown (about 1.5 m), shrubs a low dome (about 0.9 m), the
  // sunflower about 0.8 m with big heads. ナンテン stays as it was (CEO「ナンテンはいい感じ」).
  const K = {}, onTree = t => [{ g: t.top, kind: "branch" }, { g: t.side, kind: "branch" }], onBush = t => [{ g: t.top, kind: "shrub" }, { g: t.side, kind: "shrub" }];
  // カキ (Diospyros kaki): broad glossy leaves, orange fruit (ヒヨドリ・メジロ・シロハラ… eat them)
  K.kaki = (x, z) => { const leaves = { shape: "ovate", len: [54, 70], wid: [24, 30], base: [30, 66, 30], tip: [98, 142, 52], gloss: 0.3, n: 22 };
    const fruit = (fx, fy, r) => ({ draw: (g, S) => { stalk(g, "#4a3a22", 3, [[fx * S, fy * S - r * 1.9], [fx * S, fy * S - r * 0.7]]); berry(g, fx * S, fy * S, r, [238, 124, 30]);
      g.fillStyle = "#47561f"; for (let i = 0; i < 4; i++) { g.save(); g.translate(fx * S, fy * S - r * 0.8); g.rotate(-Math.PI / 2 + (i - 1.5) * 0.75); g.beginPath(); g.ellipse(r * 0.3, 0, r * 0.34, r * 0.15, 0, 0, 7); g.fill(); g.restore(); } } });
    const plain = mat(spray(leaves)), withFruit = mat(spray({ ...leaves, extras: [fruit(0.38, 0.6, 21), fruit(0.64, 0.7, 19)] }));
    const t = ballTree(x, z, { trunk: 0.4, rx: 0.55, ry: 0.5, bark: barkMat([132, 112, 92], [100, 84, 70]), mats: [[0.5, plain], [0.5, withFruit]] });
    return { n: t.n, perches: onTree(t) }; };
  // ナンテン (Nandina domestica): canes topped by fine leaflets (some reddened), drooping clusters of red berries (ヒヨドリ・ジョウビタキ)
  K.nanten = (x, z) => { const fine = { shape: "lance", len: [26, 38], wid: [8, 11], n: 70, droop: [0.15, 1.5] };
    const berries = (bx, by) => ({ z: rnd(0.75, 1), draw: (g, S) => { const X = bx * S, Y = by * S; stalk(g, "#6b4c30", 2.5, [[X, Y - 20], [X + 6, Y + 10], [X + 3, Y + 50]]);
      for (let i = 0; i < 30; i++) { const t = R(); berry(g, X + (R() - 0.5) * (16 + 34 * t), Y - 8 + t * 62, rnd(6.5, 8), [146, 8, 16]); } } });
    const green = mat(spray({ ...fine, base: [30, 64, 32], tip: [96, 134, 50] })), red = mat(spray({ ...fine, base: [104, 48, 34], tip: [176, 90, 52] }));
    const ripe = mat(spray({ ...fine, n: 46, base: [30, 64, 32], tip: [96, 134, 50], extras: [berries(0.38, 0.46), berries(0.64, 0.54)] }));
    const bark = barkMat([150, 128, 92], [118, 100, 70]), cards = [], tops = [], crown = V(x, 0.7, z);
    for (let i = 0; i < 9; i++) { const a = i * 2.4, rr = 0.04 + R() * 0.12, h = rnd(0.75, 1.15), bx = x + Math.cos(a) * rr, bz = z + Math.sin(a) * rr, tx = bx + Math.cos(a) * rnd(0.1, 0.24), tz = bz + Math.sin(a) * rnd(0.1, 0.24);
      tube([V(bx, -0.05, bz), V((bx + tx) / 2, h * 0.5, (bz + tz) / 2), V(tx, h, tz)], 0.009, 0.006, bark); tops.push(V(tx, h, tz));
      clump(cards, V(tx, h + 0.04, tz), 0.19, 7, [0.28, 0.4], crown, { crownW: 0.8, m: pick([[0.5, green], [0.1, red], [0.4, ripe]]) });
      for (const k of [0.72, 0.48]) clump(cards, V(bx + (tx - bx) * k, h * k, bz + (tz - bz) * k), 0.17, 6, [0.26, 0.38], crown, { crownW: 0.8, m: pick([[0.85, green], [0.15, red]]) }); }
    const front = tops.slice().sort((a, b) => (b.z + b.y) - (a.z + a.y));
    return { n: flush(cards), perches: front.slice(0, 3).map(p => ({ g: p.clone().add(V(0, 0.16, 0.06)), kind: "shrub" })) }; };
  // イロハモミジ (Acer palmatum): small seven-lobed leaves in fresh green, a wide low crown (シメ・ウソ eat the seeds)
  K.momiji = (x, z) => { const palm = { shape: "palm", len: [30, 42], wid: [0, 0], n: 30, droop: [0.1, 1.2] };
    const a = mat(spray({ ...palm, base: [66, 110, 40], tip: [164, 198, 76] })), b = mat(spray({ ...palm, base: [80, 118, 40], tip: [182, 204, 84] }));
    const t = ballTree(x, z, { trunk: 0.36, rx: 0.6, ry: 0.42, lean: 0.06, bark: barkMat([128, 132, 118], [98, 104, 92]), mats: [[0.6, a], [0.4, b]] });
    return { n: t.n, perches: onTree(t) }; };
  // ヤブツバキ (Camellia japonica): dark glossy leaves, red cup flowers with yellow stamens (メジロ・ヒヨドリ visit)
  K.camellia = (x, z) => { const glossy = { shape: "ovate", len: [40, 54], wid: [17, 22], base: [18, 46, 28], tip: [58, 98, 46], gloss: 0.14, n: 30 };
    const fl = (fx, fy) => ({ z: rnd(0.6, 1), draw: (g, S) => bloom(g, fx * S, fy * S, rnd(21, 25), [154, 8, 28], [250, 216, 84]) });
    const plain = mat(spray(glossy)), blooming = mat(spray({ ...glossy, extras: [fl(0.36, 0.42), fl(0.64, 0.58), fl(0.5, 0.74)] }));
    const t = bush(x, z, { r: 0.4, h: 0.85, y0: 0.1, mats: [[0.55, plain], [0.45, blooming]], bark: barkMat([126, 116, 102], [96, 88, 76]), cs: [0.3, 0.42], cr: 0.19 });
    return { n: t.n, perches: onBush(t) }; };
  // アメリカハナミズキ (Cornus florida, North Carolina's own tree): clusters of glossy red fruit (コマツグミ・ルリツグミ・ショウジョウコウカンチョウ…)
  K.dogwood = (x, z) => { const leaves = { shape: "ovate", len: [48, 62], wid: [21, 27], base: [46, 78, 36], tip: [136, 160, 62], n: 26, droop: [0.1, 1.1] };
    const fr = (fx, fy) => ({ z: rnd(0.6, 1), draw: (g, S) => { const X = fx * S, Y = fy * S; stalk(g, "#5a4630", 2.5, [[X, Y + 26], [X, Y + 4]]);
      for (let i = 0; i < 4; i++) { const a = -Math.PI / 2 + (i - 1.5) * 0.5; berry(g, X + Math.cos(a) * 9, Y + Math.sin(a) * 9 + 4, rnd(7, 8.5), [180, 20, 30]); } } });
    const plain = mat(spray(leaves)), ripe = mat(spray({ ...leaves, extras: [fr(0.36, 0.3), fr(0.62, 0.36), fr(0.5, 0.62)] }));
    const t = ballTree(x, z, { trunk: 0.42, rx: 0.58, ry: 0.45, bark: barkMat([124, 114, 104], [94, 86, 78]), mats: [[0.5, plain], [0.5, ripe]] });
    return { n: t.n, perches: onTree(t) }; };
  // ヨウシュヤマゴボウ (Phytolacca americana): big leaves on a purple-red stem, hanging strings of dark purple berries (チャイロツグミモドキ・ルリツグミ・ナゲキバト)
  K.pokeweed = (x, z) => { const big = { shape: "lance", len: [72, 98], wid: [20, 28], base: [40, 78, 34], tip: [104, 144, 54], n: 16, droop: [0.3, 1.4] };
    const raceme = (fx, fy) => ({ z: rnd(0.6, 1), draw: (g, S) => { const X = fx * S, Y = fy * S, bend = rnd(-12, 12); stalk(g, "#9a2f5c", 3, [[X, Y], [X + bend, Y + 50], [X + bend * 0.5, Y + 104]]);
      for (let i = 0; i < 17; i++) { const t = i / 16; berry(g, X + bend * (2 * t * (1 - t) + 0.5 * t * t) + (R() - 0.5) * 10, Y + 6 + t * 98, rnd(6.5, 8) * (1 - t * 0.25), [50, 20, 58]); } } });
    const plain = mat(spray(big)), fruiting = mat(spray({ ...big, n: 12, extras: [raceme(0.34, 0.34), raceme(0.64, 0.4)] }));
    const t = bush(x, z, { r: 0.42, h: 0.85, y0: 0.12, mats: [[0.45, plain], [0.55, fruiting]], bark: new THREE.MeshStandardMaterial({ color: 0x84405c, roughness: 0.7 }), cs: [0.34, 0.48], cr: 0.21 });
    return { n: t.n, perches: onBush(t) }; };
  // アメリカムラサキシキブ (Callicarpa americana): soft light-green leaves, tight balls of violet berries along the stems
  K.beautyberry = (x, z) => { const soft = { shape: "ovate", len: [46, 62], wid: [19, 25], base: [40, 78, 34], tip: [106, 146, 58], n: 24 };
    const balls = { z: 0.55, draw: (g, S) => { stalk(g, "#7a6a4a", 3, [[S * 0.2, S * 0.2], [S * 0.5, S * 0.42], [S * 0.78, S * 0.86]]);
      for (const [bx, by] of [[0.32, 0.31], [0.52, 0.47], [0.68, 0.68]]) for (let i = 0; i < 16; i++) { const a = R() * 6.28, d = Math.sqrt(R()) * 17; berry(g, bx * S + Math.cos(a) * d, by * S + Math.sin(a) * d * 0.8, rnd(5.5, 7), [156, 62, 184]); } } };
    const plain = mat(spray(soft)), ripe = mat(spray({ ...soft, n: 18, extras: [balls] }));
    const t = bush(x, z, { r: 0.48, h: 0.75, y0: 0.06, mats: [[0.45, plain], [0.55, ripe]], bark: barkMat([116, 104, 80], [88, 78, 60]), cs: [0.3, 0.42], cr: 0.19 });
    return { n: t.n, perches: onBush(t) }; };
  // ヒマワリ (Helianthus annuus): three short stalks in big heart leaves, big heads of yellow petals round a dark seed disc (オウゴンヒワ・アオカケス・カロライナコガラ…)
  K.sunflower = (x, z) => { const hearts = mat(spray({ shape: "heart", len: [78, 98], wid: [40, 50], base: [40, 80, 34], tip: [108, 146, 56], n: 9, twigs: [[0.5, 0.3], [0.38, 0.42], [0.62, 0.44]], droop: [0.5, 1.3] }));
    const headT = P.paintedTex(256, (g, S) => { const c = S / 2; g.translate(c, c);
      for (const [n, r0, k] of [[22, 0.47, 0.86], [21, 0.44, 1.0]]) for (let i = 0; i < n; i++) { g.save(); g.rotate((i + (k < 1 ? 0.5 : 0)) / n * Math.PI * 2); const gr = g.createLinearGradient(0, 0, 0, -c * r0);
        gr.addColorStop(0.4, rgb([226, 140, 14], k)); gr.addColorStop(1, rgb([252, 204, 40], k)); g.fillStyle = gr; g.beginPath(); g.ellipse(0, -c * r0 * 0.62, c * 0.075, c * r0 * 0.42, 0, 0, 7); g.fill(); g.restore(); }
      const dg = g.createRadialGradient(-c * 0.06, -c * 0.06, 2, 0, 0, c * 0.36); dg.addColorStop(0, "#5c3a18"); dg.addColorStop(1, "#2a170a"); g.fillStyle = dg; g.beginPath(); g.arc(0, 0, c * 0.36, 0, 7); g.fill();
      for (let i = 0; i < 160; i++) { const r = Math.sqrt(i / 160) * c * 0.33, a = i * 2.39996; g.fillStyle = i % 3 ? "rgba(120,80,30,0.55)" : "rgba(20,10,4,0.5)"; g.beginPath(); g.arc(Math.cos(a) * r, Math.sin(a) * r, 2.2, 0, 7); g.fill(); } });
    const headMat = P.keepNormals(new THREE.MeshStandardMaterial({ map: headT.map, alphaMap: headT.alphaMap, alphaTest: 0.5, side: THREE.DoubleSide, roughness: 0.75 }));
    const stem = new THREE.MeshStandardMaterial({ color: 0x5f8436, roughness: 0.8 }), cards = [], perches = [];
    const cw = camera.getWorldPosition(new THREE.Vector3());
    for (const [dx, dz, h] of [[-0.15, 0.03, 0.64], [0.1, -0.09, 0.82], [0.18, 0.13, 0.72]]) { const bx = x + dx, bz = z + dz, top = V(bx + 0.03, h, bz + 0.03);
      tube([V(bx, -0.05, bz), V(bx + 0.01, h * 0.5, bz), top], 0.02, 0.015, stem);
      for (let y = 0.14; y < h - 0.1; y += 0.15) clump(cards, V(bx + 0.02, y, bz), 0.13, 3, [0.3, 0.38], V(bx, h * 0.45, bz), { crownW: 0.5, m: hearts });   // leaves up most of the stalk
      // the head: a disc turned toward you (and a little down), its normal kept facing out
      const head = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), headMat), k = 0.52 + R() * 0.06; head.scale.setScalar(k); head.position.copy(top).add(V(0, 0.04, 0.05));
      world.add(head); head.lookAt(cw.x, cw.y - 0.6, cw.z); head.castShadow = head.receiveShadow = true;
      perches.push({ g: top.clone().add(V(0, 0.04 + k * 0.22, 0.05)), kind: "branch" }); }   // on the top of the head (petal tips reach k * 0.245)
    return { n: flush(cards), perches }; };

  // ---------- more forms (12/13, the other 24 kinds; still simple and small) ----------
  // a young conifer: a short trunk under a cone of needle sprays (dense = red cedar, open = loblolly pine)
  const coneTree = (x, z, o) => { const { h = 1.55, r = 0.5, trunk = 0.25, mats, bark, cpc = 6, cs = [0.3, 0.42], cr = 0.18, dens = 1 } = o, cards = [];
    tube([V(x, -0.05, z), V(x, trunk, z), V(x, trunk + h * 0.5, z)], 0.045, 0.02, bark);
    const crown = V(x, trunk + h * 0.38, z), n = Math.max(12, Math.round(dens * Math.PI * r * h / (cr * cr * 1.6)));
    for (let i = 0; i < n; i++) { const t = Math.pow(R(), 0.8), y = trunk + t * h * 0.92, rr = r * Math.pow(1 - t, 0.9) * (0.7 + R() * 0.3), u = R() * Math.PI * 2;
      clump(cards, V(x + Math.cos(u) * rr, y, z + Math.sin(u) * rr), cr * (1 - t * 0.45), cpc, cs.map(v => v * (1 - t * 0.35)), crown, { crownW: 1.0, m: pick(mats) }); }
    return { n: flush(cards), top: V(x + r * 0.22, trunk + h * 0.66, z + r * 0.3), side: V(x - r * 0.42, trunk + h * 0.36, z + r * 0.42) }; };
  // a garden pine (Japanese style, and kept small): a red trunk with a slight bend, three flat cloud pads of needles
  const padPine = (x, z, o) => { const { mats, bark, twig } = o, cards = [];
    const top = V(x + 0.03, 1.02, z); tube([V(x, -0.05, z), V(x + 0.06, 0.36, z), V(x - 0.02, 0.72, z), top], 0.065, 0.03, bark);
    const pads = [{ c: V(x + 0.03, 1.12, z), rx: 0.42, ry: 0.19 }, { c: V(x - 0.36, 0.8, z + 0.08), rx: 0.36, ry: 0.16, from: V(x - 0.01, 0.66, z) }, { c: V(x + 0.36, 0.56, z + 0.02), rx: 0.34, ry: 0.15, from: V(x + 0.05, 0.44, z) }];
    for (const pd of pads) { if (pd.from) tube([pd.from, V((pd.from.x + pd.c.x) / 2, pd.c.y - 0.04, (pd.from.z + pd.c.z) / 2), pd.c.clone().add(V(0, -0.05, 0))], 0.022, 0.012, twig || bark);
      const m = Math.max(6, Math.round(pd.rx * pd.rx * 110));
      for (let i = 0; i < m; i++) { const u = R() * Math.PI * 2, d = Math.sqrt(R());
        clump(cards, pd.c.clone().add(V(Math.cos(u) * d * pd.rx * 0.8, (R() - 0.3) * pd.ry, Math.sin(u) * d * pd.rx * 0.8)), 0.15, 6, [0.24, 0.34], pd.c, { crownW: 1.2, flat: 0.5, m: pick(mats) }); } }
    return { n: flush(cards), top: pads[0].c.clone().add(V(0, pads[0].ry * 0.9, 0.05)), side: pads[2].c.clone().add(V(0.05, pads[2].ry * 0.9, 0.05)) }; };
  // a grass clump (susuki, rice): a few big painted cards of blades standing on the ground, facing you
  const grassClump = (x, z, o) => { const { h = 0.9, mats, hills = [[0, 0]], per = 3 } = o, cards = [];
    for (const [dx, dz] of hills) { const c = V(x + dx, h * 0.5, z + dz);
      for (let j = 0; j < per; j++) cards.push({ p: W(V(x + dx + (R() - 0.5) * 0.08, h * 0.5, z + dz + (R() - 0.5) * 0.08)), s: h * (0.92 + R() * 0.12), spin: (R() - 0.5) * 0.12, clump: W(c.clone().add(V(0, -h * 0.4, 0))), crown: W(c), crownW: 0.4, m: pick(mats) }); }
    return { n: flush(cards) }; };

  // ---------- more painted parts ----------
  const ell = (g, x, y, rx, ry, col, k = 1, a = 0) => { g.fillStyle = rgb(col, k); g.beginPath(); g.ellipse(x, y, rx, ry, a, 0, 7); g.fill(); };
  const shine = (g, x, y, r) => { g.fillStyle = "rgba(255,255,255,0.6)"; g.beginPath(); g.arc(x, y, Math.max(1, r), 0, 7); g.fill(); };
  // needle tufts (pines): fans of thin needles from a twig end, pointing up and out; `long` droops them (loblolly)
  const needles = ({ base, tip, tufts = 7, n = 26, len = [40, 62], long = 0, cones = 0, cone = [150, 108, 66] }) => P.paintedTex(256, (g, S) => {
    const pts = [[0.5, 0.42], [0.3, 0.5], [0.7, 0.5], [0.42, 0.62], [0.6, 0.64], [0.24, 0.66], [0.76, 0.68], [0.5, 0.75]].slice(0, tufts);
    for (const [tx, ty] of pts) { const X = tx * S + (R() - 0.5) * 16, Y = ty * S + (R() - 0.5) * 12;
      stalk(g, "#6a4a34", 3, [[X, Y + 26], [X, Y + 4]]);
      for (let i = 0; i < n; i++) { const a = -Math.PI / 2 + (R() - 0.5) * (2.2 + long * 0.9), L = rnd(...len), k = 0.7 + 0.4 * R(), bend = long * L * 0.35;
        const ex = X + Math.cos(a) * L, ey = Y + Math.sin(a) * L + bend;
        g.strokeStyle = rgb(R() < 0.5 ? base : tip, k); g.lineWidth = rnd(1.6, 2.6); g.lineCap = "round"; g.beginPath(); g.moveTo(X, Y); g.quadraticCurveTo(X + Math.cos(a) * L * 0.6, Y + Math.sin(a) * L * 0.6, ex, ey); g.stroke(); } }
    for (let i = 0; i < cones; i++) { const X = S * rnd(0.32, 0.68), Y = S * rnd(0.6, 0.8), rx = 9, ry = 13;   // a cone: an egg of scales
      ell(g, X + 1.5, Y + 2, rx, ry, cone, 0.45); ell(g, X, Y, rx, ry, cone, 1);
      g.strokeStyle = rgb(cone, 0.6); g.lineWidth = 1.4; for (let j = -2; j <= 2; j++) { g.beginPath(); g.moveTo(X - rx, Y + j * 5); g.quadraticCurveTo(X, Y + j * 5 + 4, X + rx, Y + j * 5); g.stroke(); } } });
  // scale-leaf sprays (red cedar): dense feathery fronds of tiny scales, and pale blue berries with a bloom
  const scales = ({ base, tip, berries = 0 }) => P.paintedTex(256, (g, S) => {
    for (let f = 0; f < 9; f++) { const X = S * rnd(0.2, 0.8), Y = S * rnd(0.25, 0.75), a = -Math.PI / 2 + (R() - 0.5) * 2.4, L = rnd(60, 90);
      for (let i = 0; i < 22; i++) { const t = i / 21, px = X + Math.cos(a) * L * t, py = Y + Math.sin(a) * L * t, w = (1 - t) * 13 + 3;
        for (const sd of [-1, 1]) ell(g, px + Math.cos(a + sd * 1.2) * w * 0.6, py + Math.sin(a + sd * 1.2) * w * 0.6, w * 0.55, w * 0.3, R() < 0.5 ? base : tip, 0.72 + 0.4 * R(), a + sd * 1.2); } }
    for (let i = 0; i < berries; i++) { const X = S * rnd(0.25, 0.75), Y = S * rnd(0.3, 0.75), r = rnd(4.5, 5.8);
      ell(g, X + 1, Y + 1.5, r, r, [40, 50, 80], 0.6); ell(g, X, Y, r, r, [118, 138, 186], 1); ell(g, X - r * 0.2, Y - r * 0.3, r * 0.6, r * 0.45, [214, 222, 236], 0.9); } });
  // blossoms on twigs (sakura, ume, redbud): dark twigs across the card, flowers along them, a few young leaves
  const blossoms = ({ twig, draw, per = 9, leaves = 0, leafCol }) => P.paintedTex(256, (g, S) => {
    const tw = [];
    for (let i = 0; i < 4; i++) { const x0 = S * rnd(0.38, 0.62), y0 = S * rnd(0.58, 0.74), x1 = S * rnd(0.08, 0.92), y1 = S * rnd(0.08, 0.4), mx = (x0 + x1) / 2 + (R() - 0.5) * 40, my = (y0 + y1) / 2;
      stalk(g, twig, rnd(3, 4.5), [[x0, y0], [mx, my], [x1, y1]]); tw.push([x0, y0, mx, my, x1, y1]); }
    for (let i = 0; i < leaves; i++) { const [x0, y0, mx, my, x1, y1] = tw[i % tw.length], t = rnd(0.35, 0.9), q = 1 - t, X = q * q * x0 + 2 * q * t * mx + t * t * x1, Y = q * q * y0 + 2 * q * t * my + t * t * y1;
      drawLeaf(g, { x: X, y: Y, ang: -Math.PI / 2 + (R() - 0.5) * 2.2, len: rnd(26, 34), wid: rnd(11, 14), c0: rgb(leafCol[0], 1), c1: rgb(leafCol[1], 1), shape: "ovate", gloss: 0 }); }
    for (const [x0, y0, mx, my, x1, y1] of tw) for (let i = 0; i < per; i++) { const t = 0.12 + 0.88 * Math.sqrt(R()), q = 1 - t;
      draw(g, q * q * x0 + 2 * q * t * mx + t * t * x1 + (R() - 0.5) * 10, q * q * y0 + 2 * q * t * my + t * t * y1 + (R() - 0.5) * 10); } });
  // flowers
  const petals = (g, x, y, r, n, col, notch, rot = R() * 6.28) => { g.save(); g.translate(x, y); g.rotate(rot);
    for (let i = 0; i < n; i++) { g.rotate(Math.PI * 2 / n); const gr = g.createRadialGradient(0, 0, r * 0.1, 0, -r * 0.5, r); gr.addColorStop(0, rgb(col, 0.86)); gr.addColorStop(1, rgb(col, 1.06));
      g.fillStyle = gr; g.beginPath(); g.moveTo(0, 0);
      if (notch) { g.bezierCurveTo(-r * 0.5, -r * 0.3, -r * 0.46, -r * 0.95, -r * 0.13, -r * 0.98); g.lineTo(0, -r * 0.84); g.lineTo(r * 0.13, -r * 0.98); g.bezierCurveTo(r * 0.46, -r * 0.95, r * 0.5, -r * 0.3, 0, 0); }
      else g.ellipse(0, -r * 0.55, r * 0.42, r * 0.5, 0, 0, 7);
      g.fill(); }
    g.restore(); };
  const stamens = (g, x, y, r, col, tipCol, n = 10) => { for (let i = 0; i < n; i++) { const a = R() * 6.28, d = r * rnd(0.3, 0.55);
    g.strokeStyle = rgb(col, 1); g.lineWidth = 1; g.beginPath(); g.moveTo(x, y); g.lineTo(x + Math.cos(a) * d, y + Math.sin(a) * d); g.stroke(); ell(g, x + Math.cos(a) * d, y + Math.sin(a) * d, 1.6, 1.6, tipCol, 1); } };
  const sakuraFl = (g, x, y) => { const r = rnd(10, 12.5); g.fillStyle = "rgba(60,20,30,0.18)"; g.beginPath(); g.arc(x + 1.5, y + 2.5, r * 0.95, 0, 7); g.fill();
    petals(g, x, y, r, 5, [248, 196, 206], true); ell(g, x, y, r * 0.24, r * 0.24, [208, 84, 104], 1); stamens(g, x, y, r, [236, 150, 170], [240, 210, 120], 8); };
  const umeFl = (g, x, y) => { const r = rnd(9, 11); g.fillStyle = "rgba(60,20,30,0.2)"; g.beginPath(); g.arc(x + 1.5, y + 2.5, r * 0.95, 0, 7); g.fill();
    petals(g, x, y, r, 5, [232, 96, 136], false); ell(g, x, y, r * 0.22, r * 0.22, [150, 40, 70], 1); stamens(g, x, y, r * 1.5, [240, 200, 210], [250, 222, 110], 12); };
  const peaFl = (g, x, y) => { for (let i = 0; i < 5; i++) { const a = R() * 6.28, d = R() * 7; ell(g, x + Math.cos(a) * d + 1, y + Math.sin(a) * d + 1.5, 4.6, 3.4, [90, 20, 60], 0.5, a);
    ell(g, x + Math.cos(a) * d, y + Math.sin(a) * d, 4.6, 3.4, R() < 0.5 ? [206, 64, 146] : [232, 116, 186], 1, a); } };
  const cupFl = (g, x, y, r, col, centre, n = 7) => { g.fillStyle = "rgba(40,40,20,0.22)"; g.beginPath(); g.arc(x + 2, y + 3, r, 0, 7); g.fill();   // an open cup seen from the front (magnolias)
    for (let i = 0; i < n; i++) { const a = -Math.PI / 2 + (i / n) * Math.PI * 2 + (R() - 0.5) * 0.2, k = 0.86 + 0.2 * Math.sin(a + 1);
      ell(g, x + Math.cos(a) * r * 0.42, y + Math.sin(a) * r * 0.42, r * 0.5, r * 0.32, col, k, a); }
    ell(g, x, y, r * 0.24, r * 0.3, centre, 1); for (let i = 0; i < 10; i++) ell(g, x + (R() - 0.5) * r * 0.3, y + (R() - 0.5) * r * 0.4, 1.4, 1.4, centre, 0.7); };
  const hang = (g, X, Y, len, bend) => stalk(g, "#5a4630", 2, [[X, Y], [X + bend, Y + len * 0.6], [X + bend * 0.6, Y + len]]);
  const fruitGroup = (fx, fy, f) => ({ z: rnd(0.55, 1), draw: (g, S) => f(g, fx * S, fy * S) });

  // ---------- the other kinds (12/13) ----------
  // Kyoto
  // エゴノキ (Styrax japonica): fresh green leaves, grey-green egg-shaped fruit hanging on long stalks (ヤマガラ takes the seeds, キジバト the fruit)
  K.egonoki = (x, z) => { const lv = { shape: "ovate", len: [42, 56], wid: [17, 23], base: [44, 84, 40], tip: [130, 166, 68], n: 22 };
    const fr = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { for (let i = 0; i < 3; i++) { const bx = X + (i - 1) * 13, L = rnd(26, 40), b = rnd(-5, 5); hang(g, bx, Y - 26, L, b);
      ell(g, bx + b * 0.6 + 1.5, Y - 26 + L + 9, 7.5, 10, [60, 70, 50], 0.5); ell(g, bx + b * 0.6, Y - 26 + L + 8, 7.5, 10, [126, 140, 104], 1); ell(g, bx + b * 0.6 - 2.2, Y - 26 + L + 4.5, 2.6, 3.2, [168, 180, 140], 1); } });
    const plain = mat(spray(lv)), ripe = mat(spray({ ...lv, n: 18, extras: [fr(0.36, 0.5), fr(0.64, 0.58)] }));
    const t = ballTree(x, z, { trunk: 0.42, rx: 0.58, ry: 0.44, bark: barkMat([98, 94, 90], [74, 72, 68]), mats: [[0.5, plain], [0.5, ripe]] });
    return { n: t.n, perches: onTree(t) }; };
  // エノキ (Celtis sinensis): a wide crown, small orange-brown fruit on thin stalks (ヒヨドリ・メジロ・シロハラ・イカル…)
  K.enoki = (x, z) => { const lv = { shape: "ovate", len: [40, 54], wid: [18, 24], base: [36, 72, 34], tip: [116, 152, 60], n: 24 };
    const fr = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { for (let i = 0; i < 4; i++) { const bx = X + (R() - 0.5) * 30, by = Y + (R() - 0.5) * 20; hang(g, bx, by - 14, 14, rnd(-4, 4)); berry(g, bx, by + 2, rnd(6.2, 7.4), R() < 0.6 ? [214, 112, 30] : [170, 70, 28]); } });
    const plain = mat(spray(lv)), ripe = mat(spray({ ...lv, n: 18, extras: [fr(0.34, 0.46), fr(0.62, 0.42), fr(0.5, 0.68)] }));
    const t = ballTree(x, z, { trunk: 0.42, rx: 0.64, ry: 0.46, bark: barkMat([130, 128, 120], [102, 100, 94]), mats: [[0.35, plain], [0.65, ripe]] });
    return { n: t.n, perches: onTree(t) }; };
  // コブシ (Magnolia kobus): broad leaves, knobbly fist-shaped fruit splitting to show red seeds (ハシブトガラス)
  K.kobushi = (x, z) => { const lv = { shape: "ovate", len: [52, 68], wid: [22, 29], base: [40, 78, 36], tip: [122, 160, 64], n: 20 };
    const fr = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { stalk(g, "#5a4630", 3, [[X, Y - 30], [X + 2, Y - 10]]); const a = rnd(-0.5, 0.5);
      for (let i = 0; i < 6; i++) { const t = i / 5 - 0.5, cx = X + Math.sin(a) * t * 34, cy = Y + Math.cos(a) * t * 34 + 6; ell(g, cx + 1.5, cy + 2, 9, 8, [90, 50, 40], 0.5); ell(g, cx, cy, 9, 8, [206, 128, 112], 1); }
      for (let i = 0; i < 4; i++) { const t = (i + 0.5) / 4 - 0.5; berry(g, X + Math.sin(a) * t * 30 + 5, Y + Math.cos(a) * t * 30 + 6, 5.2, [226, 30, 28]); } });
    const plain = mat(spray(lv)), ripe = mat(spray({ ...lv, n: 16, extras: [fr(0.38, 0.5), fr(0.64, 0.6)] }));
    const t = ballTree(x, z, { trunk: 0.44, rx: 0.56, ry: 0.5, bark: barkMat([140, 138, 130], [112, 110, 102]), mats: [[0.4, plain], [0.6, ripe]] });
    return { n: t.n, perches: onTree(t) }; };
  // クヌギ (Quercus acutissima): long narrow toothed leaves, big round acorns in shaggy cups (カケス・ヤマガラ・イカル・キジバト)
  K.kunugi = (x, z) => { const lv = { shape: "lance", len: [62, 80], wid: [13, 17], base: [40, 74, 30], tip: [130, 152, 58], gloss: 0.16, n: 22 };
    const acorn = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { const r = rnd(11, 13); ell(g, X + 2, Y + 3, r, r, [60, 40, 20], 0.5);
      const gr = g.createRadialGradient(X - r * 0.3, Y - r * 0.2, 2, X, Y, r); gr.addColorStop(0, rgb([176, 120, 66], 1.15)); gr.addColorStop(1, rgb([130, 84, 44], 1)); g.fillStyle = gr; g.beginPath(); g.arc(X, Y + 2, r, 0, 7); g.fill(); shine(g, X - r * 0.3, Y - r * 0.05, 2.2);
      for (let i = 0; i < 22; i++) { const a = Math.PI + (i / 21) * Math.PI, c = [146, 128, 98]; g.strokeStyle = rgb(c, 0.8 + 0.3 * R()); g.lineWidth = 2.2; g.lineCap = "round";
        g.beginPath(); g.moveTo(X + Math.cos(a) * r * 0.7, Y - 2 + Math.sin(a) * r * 0.55); g.quadraticCurveTo(X + Math.cos(a) * r * 1.2, Y - 2 + Math.sin(a) * r * 0.9, X + Math.cos(a + 0.4) * r * 1.35, Y - 2 + Math.sin(a + 0.4) * r * 1.0); g.stroke(); } });
    const plain = mat(spray(lv)), ripe = mat(spray({ ...lv, n: 16, extras: [acorn(0.34, 0.54), acorn(0.62, 0.62), acorn(0.5, 0.36)] }));
    const t = ballTree(x, z, { trunk: 0.44, rx: 0.55, ry: 0.52, bark: barkMat([104, 92, 80], [72, 64, 56]), mats: [[0.35, plain], [0.65, ripe]] });
    return { n: t.n, perches: onTree(t) }; };
  // クワ (Morus australis): broad heart-shaped leaves, mulberries red and ripe dark purple (ハシブトガラス)
  K.kuwa = (x, z) => { const lv = { shape: "heart", len: [48, 62], wid: [24, 30], base: [40, 82, 36], tip: [118, 158, 62], gloss: 0.18, n: 18, droop: [0.3, 1.3] };
    const mul = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { for (let k = 0; k < 3; k++) { const bx = X + (k - 1) * 16, by = Y + (R() - 0.5) * 12, col = R() < 0.55 ? [74, 22, 56] : [196, 44, 54];
      stalk(g, "#5a6a30", 2, [[bx, by - 16], [bx, by - 8]]); for (let i = 0; i < 11; i++) berry(g, bx + (R() - 0.5) * 9, by + (i / 10 - 0.5) * 17, 4.1, col); } });
    const plain = mat(spray(lv)), ripe = mat(spray({ ...lv, n: 15, extras: [mul(0.36, 0.52), mul(0.64, 0.6)] }));
    const t = ballTree(x, z, { trunk: 0.38, rx: 0.58, ry: 0.46, bark: barkMat([132, 114, 92], [102, 88, 72]), mats: [[0.35, plain], [0.65, ripe]] });
    return { n: t.n, perches: onTree(t) }; };
  // ムラサキシキブ (Callicarpa japonica): arching stems, small violet berries in clusters at the leaf bases (ジョウビタキ・メジロ・シロハラ)
  K.murasaki_shikibu = (x, z) => { const lv = { shape: "ovate", len: [42, 56], wid: [15, 20], base: [40, 80, 36], tip: [120, 158, 64], n: 22 };
    const cl = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { for (let i = 0; i < 9; i++) { const a = R() * 6.28, d = Math.sqrt(R()) * 11; berry(g, X + Math.cos(a) * d, Y + Math.sin(a) * d * 0.8, rnd(4.6, 5.6), [150, 70, 182]); } });
    const plain = mat(spray(lv)), ripe = mat(spray({ ...lv, n: 18, extras: [cl(0.32, 0.44), cl(0.56, 0.56), cl(0.72, 0.4)] }));
    const t = bush(x, z, { r: 0.46, h: 0.8, y0: 0.06, mats: [[0.45, plain], [0.55, ripe]], bark: barkMat([128, 112, 90], [98, 86, 70]), cs: [0.3, 0.42], cr: 0.19 });
    return { n: t.n, perches: onBush(t) }; };
  // ノイバラ (Rosa multiflora): a sprawling mound of small leaflets, little red hips in loose bunches (ジョウビタキ・シロハラ・ウソ…)
  K.noibara = (x, z) => { const lv = { shape: "ovate", len: [22, 30], wid: [10, 13], base: [38, 78, 34], tip: [112, 152, 58], n: 48, droop: [0.2, 1.4] };
    const hips = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { for (let i = 0; i < 7; i++) { const bx = X + (R() - 0.5) * 34, by = Y + (R() - 0.5) * 22; stalk(g, "#6a5a34", 1.6, [[X, Y - 16], [bx, by - 5]]);
      ell(g, bx + 1, by + 1.5, 5.2, 6.6, [90, 20, 10], 0.5); ell(g, bx, by, 5.2, 6.6, [216, 66, 32], 1); ell(g, bx, by + 6.2, 1.8, 1.4, [60, 30, 20], 1); shine(g, bx - 1.6, by - 2.4, 1.4); } });
    const plain = mat(spray(lv)), ripe = mat(spray({ ...lv, n: 36, extras: [hips(0.34, 0.48), hips(0.64, 0.56)] }));
    const t = bush(x, z, { r: 0.5, h: 0.72, y0: 0.04, mats: [[0.45, plain], [0.55, ripe]], cs: [0.3, 0.42], cr: 0.2 });
    return { n: t.n, perches: onBush(t) }; };
  // アカマツ (Pinus densiflora): a red trunk, three cloud pads of needles like a garden pine, a few small cones (イカル・カワラヒワ・シジュウカラ・ウソ)
  K.pine = (x, z) => { const a = mat(needles({ base: [44, 80, 50], tip: [118, 150, 80] })), b = mat(needles({ base: [40, 74, 46], tip: [108, 142, 74], cones: 1 }));
    const t = padPine(x, z, { mats: [[0.7, a], [0.3, b]], bark: barkMat([170, 98, 70], [128, 74, 56]) });
    return { n: t.n, perches: onTree(t) }; };
  // イネ (Oryza sativa, a paddy plant): three hills of rice, golden ears drooping (スズメ・カワラヒワ・アオジ・ヒバリ・キジバト)
  K.rice = (x, z) => { const riceT = () => P.paintedTex(256, (g, S) => {
      for (let i = 0; i < 26; i++) { const x0 = S * 0.5 + (R() - 0.5) * 30, a = -Math.PI / 2 + (R() - 0.5) * 1.3, L = S * rnd(0.55, 0.85), ex = x0 + Math.cos(a) * L, ey = S + Math.sin(a) * L, sag = (ex - x0) * 0.25;
        const gr = g.createLinearGradient(0, S, 0, S - L); gr.addColorStop(0, rgb([58, 96, 40], 1)); gr.addColorStop(0.7, rgb([104, 140, 52], 1)); gr.addColorStop(1, rgb([156, 160, 70], 1)); g.fillStyle = gr;
        g.beginPath(); g.moveTo(x0 - 3, S); g.quadraticCurveTo(x0 + (ex - x0) * 0.5 - sag, S - L * 0.55, ex, ey); g.quadraticCurveTo(x0 + (ex - x0) * 0.5 - sag + 4, S - L * 0.5, x0 + 3, S); g.fill(); }
      for (let e = 0; e < 6; e++) { const x0 = S * 0.5 + (R() - 0.5) * 24, sd = R() < 0.5 ? -1 : 1, topY = S * rnd(0.12, 0.26), tx = x0 + sd * rnd(30, 62), ty = topY + rnd(40, 70);
        stalk(g, "#8a8a40", 2.4, [[x0, S * 0.7], [x0 + sd * 6, topY], [tx, ty]]);
        for (let i = 0; i < 12; i++) { const t = i / 11, q = 1 - t, X = q * q * (x0) + 2 * q * t * (x0 + sd * 6) + t * t * tx, Y = q * q * (S * 0.7) + 2 * q * t * topY + t * t * ty; if (t < 0.45) continue;
          ell(g, X + 1, Y + 1.5, 3.6, 5.2, [96, 64, 10], 0.55); ell(g, X + (R() - 0.5) * 4, Y, 3.6, 5.2, [204, 150, 40], 0.85 + 0.2 * R(), sd * 0.6); } } });
    const ms = [[0.5, mat(riceT())], [0.5, mat(riceT())]];
    const c = grassClump(x, z, { h: 0.7, mats: ms, hills: [[-0.2, -0.05], [0.2, -0.08], [0, 0.18]], per: 2 });
    return { n: c.n, perches: [{ g: V(x - 0.1, 0, z + 0.42), kind: "ground" }, { g: V(x + 0.3, 0, z + 0.32), kind: "ground" }, { g: V(x, 0.56, z + 0.2), kind: "shrub" }] }; };
  // サクラ (Prunus serrulata, yama-zakura): pale pink blossoms with bronze young leaves (ヒヨドリ・メジロ・シメ・ウソ…)
  K.sakura = (x, z) => { const bl = () => mat(blossoms({ twig: "#4e3430", draw: (g, X, Y) => { for (let i = 0; i < 3; i++) sakuraFl(g, X + (R() - 0.5) * 16, Y + (R() - 0.5) * 14); }, per: 4, leaves: 5, leafCol: [[112, 84, 40], [168, 132, 66]] }));
    const t = ballTree(x, z, { trunk: 0.45, rx: 0.62, ry: 0.48, bark: barkMat([98, 64, 58], [72, 48, 44]), mats: [[0.5, bl()], [0.5, bl()]], cpc: 6 });
    return { n: t.n, perches: onTree(t) }; };
  // サザンカ (Camellia sasanqua): small dark glossy leaves, open pink flowers with yellow stamens
  K.sazanka = (x, z) => { const glossy = { shape: "ovate", len: [32, 42], wid: [13, 17], base: [18, 48, 28], tip: [58, 98, 46], gloss: 0.14, n: 34 };
    const fl = (fx, fy) => ({ z: rnd(0.6, 1), draw: (g, S) => bloom(g, fx * S, fy * S, rnd(17, 20), [232, 110, 156], [250, 214, 90], 6) });
    const plain = mat(spray(glossy)), blooming = mat(spray({ ...glossy, extras: [fl(0.34, 0.42), fl(0.64, 0.5), fl(0.48, 0.74)] }));
    const t = bush(x, z, { r: 0.42, h: 0.88, y0: 0.1, mats: [[0.5, plain], [0.5, blooming]], bark: barkMat([126, 116, 102], [96, 88, 76]), cs: [0.28, 0.4], cr: 0.18 });
    return { n: t.n, perches: onBush(t) }; };
  // ススキ (Miscanthus sinensis): an arching clump of blades with silvery plumes (カワラヒワ・アオジ・ヒバリ)
  K.susuki = (x, z) => { const susT = () => P.paintedTex(256, (g, S) => {
      for (let i = 0; i < 30; i++) { const x0 = S * 0.5 + (R() - 0.5) * 26, sd = R() < 0.5 ? -1 : 1, L = S * rnd(0.45, 0.75), ex = x0 + sd * rnd(30, 100), ey = S - L + rnd(10, 60);
        const gr = g.createLinearGradient(0, S, 0, S - L); gr.addColorStop(0, rgb([74, 110, 50], 1)); gr.addColorStop(1, rgb([150, 170, 92], 1)); g.fillStyle = gr;
        g.beginPath(); g.moveTo(x0 - 3, S); g.quadraticCurveTo(x0 + sd * 8, S - L, ex, ey); g.quadraticCurveTo(x0 + sd * 8 + 4, S - L + 6, x0 + 3, S); g.fill(); }
      for (let p = 0; p < 6; p++) { const x0 = S * 0.5 + (R() - 0.5) * 20, sd = R() < 0.5 ? -1 : 1, tx = x0 + sd * rnd(14, 46), ty = S * rnd(0.05, 0.2);
        stalk(g, "#9a9a6a", 2.2, [[x0, S * 0.8], [x0 + sd * 4, S * 0.4], [tx, ty]]);
        for (let i = 0; i < 26; i++) { const t = R(), px = x0 + sd * 4 + (tx - x0 - sd * 4) * (0.55 + 0.45 * t), py = S * 0.4 + (ty - S * 0.4) * (0.55 + 0.45 * t), a = Math.PI / 2 + sd * rnd(0.2, 0.9), L = rnd(16, 30);
          g.strokeStyle = rgb(R() < 0.5 ? [184, 140, 116] : [160, 116, 100], 0.9 + 0.15 * R()); g.lineWidth = 1.6; g.beginPath(); g.moveTo(px, py); g.quadraticCurveTo(px + Math.cos(a) * L * 0.5 + sd * 4, py + Math.sin(a) * L * 0.5, px + Math.cos(a) * L, py + Math.sin(a) * L); g.stroke(); } } });
    const c = grassClump(x, z, { h: 1.0, mats: [[0.5, mat(susT())], [0.5, mat(susT())]], per: 4 });
    return { n: c.n, perches: [{ g: V(x + 0.05, 0.86, z + 0.08), kind: "shrub" }, { g: V(x + 0.25, 0, z + 0.4), kind: "ground" }] }; };
  // ウメ (Prunus mume): straight dark twigs covered in deep pink round flowers (紅梅) (イソヒヨドリ・シメ・ウソ)
  K.ume = (x, z) => { const bl = () => mat(blossoms({ twig: "#3a302c", draw: umeFl, per: 7 }));
    const t = ballTree(x, z, { trunk: 0.42, rx: 0.56, ry: 0.46, lean: 0.08, bark: barkMat([72, 64, 60], [50, 46, 44]), mats: [[0.5, bl()], [0.5, bl()]], cpc: 6 });
    return { n: t.n, perches: onTree(t) }; };
  // Charlotte
  // アメリカタニワタリノキ (Cephalanthus occidentalis): glossy leaves, round pincushion flower heads (ルビーノドハチドリ takes the nectar)
  K.buttonbush = (x, z) => { const lv = { shape: "ovate", len: [46, 60], wid: [18, 23], base: [34, 74, 34], tip: [106, 148, 58], gloss: 0.18, n: 22 };
    const ball = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { stalk(g, "#5a6a30", 2.5, [[X, Y + 28], [X, Y + 10]]); const r = rnd(15, 17);
      for (let i = 0; i < 26; i++) { const a = R() * 6.28, d = r * rnd(0.9, 1.22); g.strokeStyle = "rgba(214,214,170,0.95)"; g.lineWidth = 1.4; g.beginPath(); g.moveTo(X, Y); g.lineTo(X + Math.cos(a) * d, Y + Math.sin(a) * d); g.stroke(); ell(g, X + Math.cos(a) * d, Y + Math.sin(a) * d, 1.7, 1.7, [226, 222, 176], 1); }
      const gr = g.createRadialGradient(X - r * 0.3, Y - r * 0.3, 2, X, Y, r); gr.addColorStop(0, rgb([226, 224, 180], 1)); gr.addColorStop(1, rgb([170, 176, 120], 1)); g.fillStyle = gr; g.beginPath(); g.arc(X, Y, r * 0.85, 0, 7); g.fill(); });
    const plain = mat(spray(lv)), fl = mat(spray({ ...lv, n: 18, extras: [ball(0.34, 0.42), ball(0.64, 0.5)] }));
    const t = bush(x, z, { r: 0.46, h: 0.85, y0: 0.1, mats: [[0.5, plain], [0.5, fl]], bark: barkMat([120, 104, 84], [92, 80, 64]), cs: [0.3, 0.42], cr: 0.19 });
    return { n: t.n, perches: onBush(t) }; };
  // テーダマツ (Pinus taeda): a young open cone of long yellow-green needles, brown cones (ナゲキバト)
  K.loblolly = (x, z) => { const a = mat(needles({ base: [52, 88, 44], tip: [124, 150, 70], tufts: 6, n: 24, len: [52, 80], long: 1 })), b = mat(needles({ base: [48, 82, 40], tip: [118, 144, 66], tufts: 5, n: 24, len: [52, 80], long: 1, cones: 1 }));
    const t = coneTree(x, z, { h: 1.5, r: 0.58, trunk: 0.16, bark: barkMat([124, 104, 88], [94, 78, 66]), mats: [[0.7, a], [0.3, b]], cr: 0.2, cs: [0.34, 0.46], dens: 0.75 });
    return { n: t.n, perches: onTree(t) }; };
  // タイサンボク (Magnolia grandiflora): big glossy dark leaves, huge creamy flowers, a cone of red seeds (コマツグミ)
  K.magnolia = (x, z) => { const lv = { shape: "ovate", len: [68, 88], wid: [24, 32], base: [22, 54, 30], tip: [66, 106, 50], gloss: 0.3, n: 14 };
    const big = (fx, fy) => ({ z: 1, draw: (g, S) => cupFl(g, fx * S, fy * S, rnd(32, 36), [246, 240, 222], [204, 196, 120], 8) });
    const cone = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { ell(g, X + 2, Y + 3, 9, 14, [70, 40, 30], 0.5); ell(g, X, Y, 9, 14, [150, 104, 76], 1); for (let i = 0; i < 9; i++) berry(g, X + (R() - 0.5) * 12, Y + (R() - 0.5) * 20, 3.6, [214, 36, 34]); });
    const plain = mat(spray(lv)), fl = mat(spray({ ...lv, n: 10, extras: [big(0.48, 0.46)] })), seeds = mat(spray({ ...lv, n: 12, extras: [cone(0.4, 0.6)] }));
    const t = ballTree(x, z, { trunk: 0.38, rx: 0.52, ry: 0.58, bark: barkMat([118, 112, 104], [92, 88, 82]), mats: [[0.5, plain], [0.36, fl], [0.14, seeds]], cs: [0.34, 0.5] });
    return { n: t.n, perches: onTree(t) }; };
  // エンピツビャクシン (Juniperus virginiana): a dense dark cone of scale leaves with pale blue berries (ヒメレンジャク・コマツグミ)
  K.red_cedar = (x, z) => { const a = mat(scales({ base: [30, 66, 48], tip: [88, 124, 80] })), b = mat(scales({ base: [28, 62, 46], tip: [82, 118, 76], berries: 14 }));
    const t = coneTree(x, z, { h: 1.6, r: 0.4, trunk: 0.12, bark: barkMat([130, 82, 60], [100, 64, 48]), mats: [[0.5, a], [0.5, b]], cr: 0.17, cs: [0.3, 0.4], dens: 1.25 });
    return { n: t.n, perches: onTree(t) }; };
  // アメリカハナノキ (Acer rubrum): known for its scarlet leaves; three- to five-lobed
  K.red_maple = (x, z) => { const p5 = { shape: "palm5", len: [36, 48], wid: [0, 0], n: 28, droop: [0.1, 1.2] };
    const a = mat(spray({ ...p5, base: [150, 30, 28], tip: [226, 84, 50] })), b = mat(spray({ ...p5, base: [176, 70, 30], tip: [236, 136, 52] })), c = mat(spray({ ...p5, base: [120, 40, 34], tip: [204, 64, 52] }));
    const t = ballTree(x, z, { trunk: 0.42, rx: 0.56, ry: 0.48, bark: barkMat([140, 140, 134], [112, 112, 108]), mats: [[0.45, a], [0.3, b], [0.25, c]] });
    return { n: t.n, perches: onTree(t) }; };
  // アメリカハナズオウ (Cercis canadensis): dark twigs crowded with magenta-pink flowers, a few small heart leaves (オウゴンヒワ・ショウジョウコウカンチョウ・ルビーノドハチドリ)
  K.redbud = (x, z) => { const bl = () => mat(blossoms({ twig: "#3e2e2a", draw: peaFl, per: 10, leaves: 3, leafCol: [[70, 110, 44], [140, 170, 70]] }));
    const t = ballTree(x, z, { trunk: 0.4, rx: 0.6, ry: 0.44, bark: barkMat([86, 70, 66], [64, 54, 50]), mats: [[0.5, bl()], [0.5, bl()]], cpc: 6 });
    return { n: t.n, perches: onTree(t) }; };
  // サービスベリー (Amelanchier arborea): small fine-toothed leaves, red to purple berries in loose bunches (チャイロツグミモドキ・ヒメレンジャク・メキシコマシコ)
  K.service_berry = (x, z) => { const lv = { shape: "ovate", len: [34, 44], wid: [16, 20], base: [40, 80, 38], tip: [118, 156, 64], n: 26 };
    const fr = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { for (let i = 0; i < 6; i++) { const bx = X + (R() - 0.5) * 30, by = Y + rnd(0, 26); stalk(g, "#5a4630", 1.6, [[X, Y - 10], [bx, by - 6]]); berry(g, bx, by, rnd(5.5, 6.5), R() < 0.5 ? [150, 28, 68] : [86, 40, 112]); } });
    const plain = mat(spray(lv)), ripe = mat(spray({ ...lv, n: 20, extras: [fr(0.36, 0.44), fr(0.64, 0.5)] }));
    const t = ballTree(x, z, { trunk: 0.4, rx: 0.55, ry: 0.48, bark: barkMat([150, 148, 140], [122, 120, 114]), mats: [[0.5, plain], [0.5, ripe]] });
    return { n: t.n, perches: onTree(t) }; };
  // サワーウッド (Oxydendrum arboreum): glossy leaves, drooping sprays of small creamy bells
  K.sourwood = (x, z) => { const lv = { shape: "lance", len: [54, 70], wid: [17, 22], base: [36, 74, 36], tip: [112, 150, 62], gloss: 0.2, n: 18 };
    const sprays = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { for (let k = 0; k < 4; k++) { const a = Math.PI * (0.15 + 0.7 * k / 3), L = rnd(50, 70), ex = X + Math.cos(a) * L, ey = Y + Math.sin(a) * L * 0.55 + 30;
      stalk(g, "#b8b888", 2, [[X, Y], [(X + ex) / 2, Y - 6], [ex, ey]]);
      for (let i = 0; i < 11; i++) { const t = 0.2 + 0.8 * i / 10, q = 1 - t, bx = q * q * X + 2 * q * t * (X + ex) / 2 + t * t * ex, by = q * q * Y + 2 * q * t * (Y - 6) + t * t * ey;
        ell(g, bx + 0.8, by + 5.5, 2.9, 3.6, [120, 120, 90], 0.5); ell(g, bx, by + 5, 2.9, 3.6, [242, 238, 212], 1); } } });
    const plain = mat(spray(lv)), fl = mat(spray({ ...lv, n: 14, extras: [sprays(0.46, 0.36)] }));
    const t = ballTree(x, z, { trunk: 0.42, rx: 0.52, ry: 0.5, bark: barkMat([110, 98, 86], [84, 74, 64]), mats: [[0.5, plain], [0.5, fl]] });
    return { n: t.n, perches: onTree(t) }; };
  // ヒメタイサンボク (Magnolia virginiana): leaves green above and silver below (some turned over), small creamy flowers
  K.sweetbay = (x, z) => { const lv = { shape: "ovate", len: [46, 60], wid: [17, 22], base: [44, 86, 46], tip: [122, 160, 76], n: 20 };
    const fl = (fx, fy) => ({ z: 0.85, draw: (g, S) => cupFl(g, fx * S, fy * S, rnd(14, 16), [246, 240, 214], [196, 200, 120], 8) });
    const plain = mat(spray(lv)), silver = mat(spray({ ...lv, base: [112, 136, 124], tip: [160, 178, 166], n: 16 })), flowering = mat(spray({ ...lv, n: 16, extras: [fl(0.38, 0.44), fl(0.64, 0.6)] }));
    const t = ballTree(x, z, { trunk: 0.44, rx: 0.5, ry: 0.5, bark: barkMat([150, 148, 140], [122, 120, 114]), mats: [[0.62, plain], [0.15, silver], [0.23, flowering]] });
    return { n: t.n, perches: onTree(t) }; };
  // ユリノキ (Liriodendron tulipifera): tulip-shaped leaves with a notched tip, green-yellow tulip flowers banded orange (ショウジョウコウカンチョウ・ルビーノドハチドリ・エボシガラ)
  K.tulip_tree = (x, z) => { const lv = { shape: "tulip", len: [44, 56], wid: [26, 32], base: [44, 86, 40], tip: [128, 166, 68], n: 18 };
    const tulip = (fx, fy) => ({ z: rnd(0.7, 1), draw: (g, S) => { const X = fx * S, Y = fy * S, r = rnd(19, 22); stalk(g, "#5a6a30", 2.5, [[X, Y + 24], [X, Y + r * 0.6]]);
      for (const [dx, k] of [[-0.55, 0.9], [0.55, 0.9], [0, 1.05]]) { g.fillStyle = rgb([214, 208, 118], k); g.beginPath(); g.ellipse(X + dx * r * 0.7, Y - r * 0.1, r * 0.5, r * 0.85, dx * 0.4, 0, 7); g.fill(); }
      g.fillStyle = rgb([236, 132, 40], 1); g.beginPath(); g.ellipse(X, Y + r * 0.3, r * 0.75, r * 0.28, 0, 0, Math.PI); g.fill(); } });
    const plain = mat(spray(lv)), fl = mat(spray({ ...lv, n: 13, extras: [tulip(0.34, 0.34), tulip(0.66, 0.44), tulip(0.5, 0.66)] }));
    const t = ballTree(x, z, { trunk: 0.46, rx: 0.5, ry: 0.58, bark: barkMat([128, 126, 118], [100, 98, 92]), mats: [[0.45, plain], [0.55, fl]] });
    return { n: t.n, perches: onTree(t) }; };
  // アメリカホワイトオーク (Quercus alba): round-lobed leaves, long acorns in warty caps (ズアカアメリカコゲラ)
  K.white_oak = (x, z) => { const lv = { shape: "oak", len: [54, 68], wid: [24, 30], base: [44, 80, 40], tip: [130, 162, 70], n: 18 };
    const acorn = (fx, fy) => fruitGroup(fx, fy, (g, X, Y) => { for (let i = 0; i < 2; i++) { const bx = X + (i - 0.5) * 18, by = Y + (R() - 0.5) * 8;
      ell(g, bx + 1.5, by + 3, 7, 11, [60, 40, 20], 0.5); ell(g, bx, by + 2, 7, 11, [182, 128, 70], 1); shine(g, bx - 2.4, by, 1.8);
      ell(g, bx, by - 7, 8, 5, [150, 128, 96], 1); for (let j = 0; j < 8; j++) ell(g, bx + (R() - 0.5) * 12, by - 7 + (R() - 0.5) * 6, 1.6, 1.6, [120, 100, 74], 1); } });
    const plain = mat(spray(lv)), ripe = mat(spray({ ...lv, n: 15, extras: [acorn(0.38, 0.56), acorn(0.64, 0.62)] }));
    const t = ballTree(x, z, { trunk: 0.44, rx: 0.6, ry: 0.48, bark: barkMat([160, 156, 146], [128, 124, 116]), mats: [[0.55, plain], [0.45, ripe]] });
    return { n: t.n, perches: onTree(t) }; };

  const plant = (id, [x, z]) => { const f = K[id]; if (!f) { log("plants: no drawing yet for", id); return { perches: [] }; }
    const got = f(x, z); log("plants:", id, "at", x, z, "cards", got.n); return got; };
  return { plant, kinds: Object.keys(K) };
}

// plants=kaki,nanten,... in spot order ("-" = empty spot): draws each on its spot (each plant with its own random numbers, so it
// looks the same whatever else is planted) and adds its places for birds to the app perches, marked with the plant and the spot
export function plantSpots({ THREE, world, camera, P, log, spots, ids, appOut, W, H }) {
  const cw = camera.getWorldPosition(new THREE.Vector3());
  let root = world; while (root.parent) root = root.parent;   // the scene: the painter puts its leaf cards there, the wood goes in the world
  ids.split(",").forEach((id, i) => { if (!id || id === "-" || !spots[i]) return;
    const had = new Set([...world.children, ...root.children]);
    const seed = 101 + 7919 * (i + 1) + [...id].reduce((a, c) => (a * 31 + c.charCodeAt(0)) % 100003, 7), got = makePlants({ THREE, world, camera, P, log, seed }).plant(id, spots[i]);
    // what this plant added, for the mask (plantMask)
    for (const o of [...world.children, ...root.children]) if (!had.has(o)) o.traverse(c => { c.userData.planted = true; });
    if (appOut) for (const pc of got.perches) { const w = world.localToWorld(pc.g.clone()), s = w.clone().project(camera), flat = pc.kind === "ground";   // the ground by a plant: a shadow, like the garden's own ground
      const x = (s.x + 1) / 2 * W, y = (1 - s.y) / 2 * H;
      // not at the picture's edges, as the garden's own places (12/13: the largest bird stuck out of the picture on three of them)
      if (x < 70 || x > W - 70 || y < H * 0.1 || y > H - 24) continue;
      appOut.perches.push({ x: +x.toFixed(1), y: +y.toFixed(1), d: +cw.distanceTo(w).toFixed(2), kind: pc.kind, surface: flat, shadow: flat && window.__shadowOf ? window.__shadowOf(w) : [0, 0],
        g: pc.g.toArray().map(v => +v.toFixed(2)), plant: id, spot: i + 1 }); } });
}

// mask=1: the planted plants white on black, as much of them as the camera sees (whatever stands in front of them stays black).
// cutouts.py takes the plant's own pixels from the drawing only inside this mask, and outside it only the darkening of its shadow,
// so a plant laid in front does not paint the garden over a plant behind it (12/13: the plum on ④ wiped out the maple on ①).
// Call it last: it changes every material.
export function plantMask({ THREE, renderer, scene, camera }) {
  const made = new Map(), kinds = {};
  const conv = (m, on) => { const k = (on ? "w" : "b") + m.uuid; if (made.has(k)) return made.get(k);
    const a = m.alphaMap || null, cut = m.alphaTest > 0 ? m.alphaTest : (a || m.transparent ? 0.5 : 0);
    // white plants: the shape from the alpha map only (the plants' cards keep their alpha there); black rest: its own alpha too
    const b = new THREE.MeshBasicMaterial({ color: on ? 0xffffff : 0x000000, map: on ? null : (m.map || null), alphaMap: a, alphaTest: cut,
      side: m.side ?? THREE.FrontSide, fog: false, toneMapped: false });
    kinds[m.type] = (kinds[m.type] || 0) + 1; made.set(k, b); return b; };
  let planted = 0;
  scene.traverse(o => { if (!o.isMesh) { if (o.isPoints || o.isLine || o.isSprite) o.visible = false; return; }
    const on = !!o.userData.planted; planted += on && o.visible ? 1 : 0;
    o.material = Array.isArray(o.material) ? o.material.map(m => conv(m, on)) : conv(o.material, on); });
  scene.background = new THREE.Color(0); scene.fog = null; scene.overrideMaterial = null;
  renderer.setRenderTarget(null); renderer.toneMapping = THREE.NoToneMapping; renderer.autoClear = true; renderer.setClearColor(0x000000, 1); renderer.clear();
  renderer.render(scene, camera);
  return { png: renderer.domElement.toDataURL("image/png"), planted, kinds };
}
