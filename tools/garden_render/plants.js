// Planted plants drawn in the painted style (trial, CEO 12/13「植える植物わどこだ」). The player's plant stands on one of the four
// planting spots of the garden and is drawn like the rest of the painted garden (paint.js): a slender trunk or stems (tubes with
// painted bark), leaf sprays on camera-facing cards, and the plant's own berries, fruit or flowers painted into some of the sprays,
// so each kind reads at a glance. The picture has no seasons (CEO), so each plant shows the look it is known by (persimmon with
// its fruit, nandina with its berries, yabu-tsubaki with its flowers).
// Drawn so far: kaki, nanten, momiji, camellia (Kyoto); dogwood, pokeweed, beautyberry, sunflower (Charlotte).
// plant(id, [x, z]) returns { perches: [{ g, kind }] }: places on the plant where a bird can sit, in garden metres.
export function makePlants({ THREE, world, camera, P, log, seed = 101 }) {
  let ps = seed; const R = () => (ps = (ps * 16807) % 2147483647) / 2147483647;
  const rnd = (a, b) => a + R() * (b - a), rgb = P.rgb, V = (x, y, z) => new THREE.Vector3(x, y, z), W = v => world.localToWorld(v.clone());

  // ---------- painted parts ----------
  const leafPath = (g, shape, len, wid) => { g.beginPath();
    if (shape === "palm") { const n = 7; g.moveTo(0, 0);   // a maple leaf: seven pointed lobes fanned out from the stalk
      for (let i = 0; i < n; i++) { const t = i / (n - 1) - 0.5, a = t * 2.7, L = len * (1 - Math.pow(Math.abs(t) * 2, 1.6) * 0.42);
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
    g.strokeStyle = "rgba(235,245,200,0.2)"; g.lineWidth = Math.max(1, (shape === "palm" ? len * 0.2 : wid) * 0.08);
    if (shape === "palm") for (let i = 0; i < 7; i++) { const a = (i / 6 - 0.5) * 2.7; g.beginPath(); g.moveTo(0, 0); g.lineTo(Math.cos(a) * len * 0.72, Math.sin(a) * len * 0.72); g.stroke(); }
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
  // a young tree: trunk, a few branches rising outward, clumps at the branch ends and along them, a clump or two on top
  const youngTree = (x, z, o) => { const { h, fork, nb, reach, lean = [0.12, 0.05], bark, mats, cr = 0.3, cpc = 9, cs = [0.36, 0.52], flat = 1, rise = [0.35, 0.7] } = o;
    const top = V(x + lean[0], h * 0.86, z + lean[1]);
    tube([V(x, -0.05, z), V(x + lean[0] * 0.3, fork * 0.6, z + lean[1] * 0.3), V(x + lean[0] * 0.7, fork, z + lean[1] * 0.7), top], o.r0 ?? 0.065, 0.02, bark);
    const crown = V(x + lean[0], (fork + h) / 2 + 0.1, z + lean[1]), cards = [], ends = [];
    for (let i = 0; i < nb; i++) { const a = (i / nb + rnd(-0.08, 0.08)) * Math.PI * 2 + 0.4, y0 = fork + (h * 0.8 - fork) * (i / nb) * 0.9, L = reach * rnd(0.8, 1.1);
      const s = V(x + lean[0] * (y0 / h), y0, z + lean[1] * (y0 / h)), e = V(s.x + Math.cos(a) * L, y0 + rnd(...rise), s.z + Math.sin(a) * L), mid = s.clone().lerp(e, 0.5).add(V(0, 0.08, 0));
      tube([s, mid, e], 0.026, 0.01, bark); ends.push(e);
      clump(cards, e, cr, cpc, cs, crown, { flat, m: pick(mats) }); clump(cards, s.clone().lerp(e, 0.6).add(V(0, 0.1, 0)), cr * 0.9, Math.round(cpc * 0.8), cs, crown, { flat, m: pick(mats) });
      if (o.inner) clump(cards, s.clone().lerp(e, 0.28).add(V(0, 0.12, 0)), cr * 0.8, Math.round(cpc * 0.6), cs, crown, { flat, m: pick(mats) }); }
    clump(cards, top.clone().add(V(0, 0.12, 0)), cr * 1.1, cpc + 2, cs, crown, { flat, m: pick(mats) });
    clump(cards, top.clone().add(V(0.05, -0.32, 0.12)), cr, cpc, cs, crown, { flat, m: pick(mats) });
    return { n: flush(cards), ends, top, crown }; };
  // a rounded shrub or a bushy small tree: clumps on an egg shape over a short stem
  const bush = (x, z, o) => { const { r, h, mats, bark, cpc = 7, cs = [0.3, 0.44], cr = 0.2, y0 = 0.15 } = o, cards = [];
    if (bark) tube([V(x, -0.05, z), V(x + 0.02, y0 + 0.15, z), V(x + 0.03, y0 + h * 0.35, z)], 0.045, 0.025, bark);
    const crown = V(x, y0 + h * 0.5, z), n = Math.max(10, Math.round(2.6 * Math.PI * r * h / (cr * cr * 2.2)));
    for (let i = 0; i < n; i++) { const u = R() * Math.PI * 2, v = Math.acos(1 - 1.9 * R()), sv = Math.sin(v);
      const c = V(x + sv * Math.cos(u) * r * 0.82, y0 + h * 0.5 + Math.cos(v) * h * 0.46, z + sv * Math.sin(u) * r * 0.82);
      clump(cards, c, cr, cpc, cs, crown, { crownW: 1.0, m: pick(mats) }); }
    return { n: flush(cards), crown, top: V(x, y0 + h * 0.95, z) }; };

  // ---------- the kinds ----------
  const K = {};
  // カキ (Diospyros kaki): a young persimmon, broad glossy leaves, orange fruit (ヒヨドリ・メジロ・シロハラ… eat them)
  K.kaki = (x, z) => { const leaves = { shape: "ovate", len: [54, 70], wid: [24, 30], base: [30, 66, 30], tip: [98, 142, 52], gloss: 0.3, n: 22 };
    const fruit = (fx, fy, r) => ({ draw: (g, S) => { stalk(g, "#4a3a22", 3, [[fx * S, fy * S - r * 1.9], [fx * S, fy * S - r * 0.7]]); berry(g, fx * S, fy * S, r, [238, 124, 30]);
      g.fillStyle = "#47561f"; for (let i = 0; i < 4; i++) { g.save(); g.translate(fx * S, fy * S - r * 0.8); g.rotate(-Math.PI / 2 + (i - 1.5) * 0.75); g.beginPath(); g.ellipse(r * 0.3, 0, r * 0.34, r * 0.15, 0, 0, 7); g.fill(); g.restore(); } } });
    const plain = mat(spray(leaves)), withFruit = mat(spray({ ...leaves, extras: [fruit(0.38, 0.6, 20), fruit(0.64, 0.7, 18)] }));
    const t = youngTree(x, z, { h: 2.7, fork: 0.75, nb: 6, reach: 0.9, lean: [0.1, 0.04], bark: barkMat([132, 118, 104], [98, 88, 78]), mats: [[0.52, plain], [0.48, withFruit]], cr: 0.32, cpc: 10, cs: [0.4, 0.56], rise: [0.3, 0.6], inner: true, r0: 0.075 });
    return { n: t.n, perches: [{ g: t.top.clone().add(V(0.05, 0.3, 0.25)), kind: "branch" }, ...t.ends.slice(0, 3).map(e => ({ g: e.clone().add(V(0, 0.14, 0.08)), kind: "branch" }))] }; };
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
  // イロハモミジ (Acer palmatum): a young maple, layered branches, small seven-lobed leaves in fresh green (シメ・ウソ eat the seeds)
  K.momiji = (x, z) => { const palm = { shape: "palm", len: [30, 42], wid: [0, 0], n: 26, droop: [0.1, 1.2] };
    const a = mat(spray({ ...palm, n: 30, base: [66, 110, 40], tip: [164, 198, 76] })), b = mat(spray({ ...palm, n: 30, base: [80, 118, 40], tip: [182, 204, 84] }));
    const t = youngTree(x, z, { h: 2.6, fork: 0.7, nb: 7, reach: 0.95, lean: [-0.1, 0.05], bark: barkMat([128, 132, 118], [98, 104, 92]), mats: [[0.6, a], [0.4, b]], cr: 0.38, cpc: 12, cs: [0.38, 0.52], flat: 0.5, rise: [0.15, 0.4], r0: 0.06, inner: true });
    return { n: t.n, perches: [{ g: t.top.clone().add(V(0, 0.24, 0.2)), kind: "branch" }, ...t.ends.slice(1, 4).map(e => ({ g: e.clone().add(V(0, 0.1, 0.06)), kind: "branch" }))] }; };
  // ヤブツバキ (Camellia japonica): a dense evergreen bush-tree, dark glossy leaves, red cup flowers with yellow stamens (メジロ・ヒヨドリ visit)
  K.camellia = (x, z) => { const glossy = { shape: "ovate", len: [40, 54], wid: [17, 22], base: [18, 46, 28], tip: [58, 98, 46], gloss: 0.14, n: 30 };
    const fl = (fx, fy) => ({ z: rnd(0.6, 1), draw: (g, S) => bloom(g, fx * S, fy * S, rnd(21, 25), [154, 8, 28], [250, 216, 84]) });
    const plain = mat(spray(glossy)), blooming = mat(spray({ ...glossy, extras: [fl(0.36, 0.42), fl(0.64, 0.58), fl(0.5, 0.74)] }));
    const t = bush(x, z, { r: 0.4, h: 1.05, mats: [[0.58, plain], [0.42, blooming]], bark: barkMat([126, 116, 102], [96, 88, 76]), cpc: 7, cs: [0.3, 0.42], cr: 0.19, y0: 0.14 });
    return { n: t.n, perches: [{ g: t.top.clone().add(V(0, 0.05, 0.12)), kind: "shrub" }, { g: V(x + 0.22, 0.95, z + 0.24), kind: "shrub" }] }; };
  // アメリカハナミズキ (Cornus florida, North Carolina's own tree): tiers of level branches, clusters of glossy red fruit (コマツグミ・ルリツグミ・ショウジョウコウカンチョウ…)
  K.dogwood = (x, z) => { const leaves = { shape: "ovate", len: [48, 62], wid: [21, 27], base: [46, 78, 36], tip: [136, 160, 62], n: 26, droop: [0.1, 1.1] };
    const fr = (fx, fy) => ({ z: rnd(0.6, 1), draw: (g, S) => { const X = fx * S, Y = fy * S; stalk(g, "#5a4630", 2.5, [[X, Y + 26], [X, Y + 4]]);
      for (let i = 0; i < 4; i++) { const a = -Math.PI / 2 + (i - 1.5) * 0.5; berry(g, X + Math.cos(a) * 9, Y + Math.sin(a) * 9 + 4, rnd(6.5, 8), [180, 20, 30]); } } });
    const plain = mat(spray(leaves)), ripe = mat(spray({ ...leaves, extras: [fr(0.36, 0.3), fr(0.62, 0.36), fr(0.5, 0.62)] }));
    const t = youngTree(x, z, { h: 2.6, fork: 0.6, nb: 7, reach: 1.0, lean: [0.06, 0.04], bark: barkMat([124, 114, 104], [94, 86, 78]), mats: [[0.55, plain], [0.45, ripe]], cr: 0.38, cpc: 12, cs: [0.38, 0.52], flat: 0.55, rise: [0.12, 0.4], inner: true });
    return { n: t.n, perches: [{ g: t.top.clone().add(V(0, 0.24, 0.2)), kind: "branch" }, ...t.ends.slice(0, 3).map(e => ({ g: e.clone().add(V(0, 0.1, 0.06)), kind: "branch" }))] }; };
  // ヨウシュヤマゴボウ (Phytolacca americana): a tall herb on magenta stems, big leaves, hanging strings of dark purple berries (チャイロツグミモドキ・ルリツグミ・ナゲキバト)
  K.pokeweed = (x, z) => { const big = { shape: "lance", len: [72, 98], wid: [20, 28], base: [50, 94, 42], tip: [132, 170, 70], n: 16, droop: [0.3, 1.4] };
    const raceme = (fx, fy) => ({ z: rnd(0.6, 1), draw: (g, S) => { const X = fx * S, Y = fy * S, bend = rnd(-12, 12); stalk(g, "#9a2f5c", 3, [[X, Y], [X + bend, Y + 50], [X + bend * 0.5, Y + 104]]);
      for (let i = 0; i < 17; i++) { const t = i / 16; berry(g, X + bend * (2 * t * (1 - t) + 0.5 * t * t) + (R() - 0.5) * 10, Y + 6 + t * 98, rnd(6.5, 8) * (1 - t * 0.25), [50, 20, 58]); } } });
    const plain = mat(spray(big)), fruiting = mat(spray({ ...big, n: 12, extras: [raceme(0.34, 0.34), raceme(0.64, 0.4)] }));
    const stem = new THREE.MeshStandardMaterial({ color: 0x84405c, roughness: 0.7 }), cards = [], crown = V(x, 1.0, z), ends = [];
    tube([V(x, -0.05, z), V(x + 0.03, 0.5, z), V(x + 0.05, 1.05, z)], 0.03, 0.018, stem);
    for (const [y, a] of [[0.3, 0.5], [0.48, 2.6], [0.66, 4.4], [0.84, 1.4]]) clump(cards, V(x + 0.04 + Math.cos(a) * 0.16, y, z + Math.sin(a) * 0.16), 0.22, 5, [0.36, 0.5], crown, { m: plain });
    for (let i = 0; i < 5; i++) { const a = i * 1.3 + 0.3, y0 = 0.62 + i * 0.12, s = V(x + 0.04, y0, z), e = V(s.x + Math.cos(a) * rnd(0.35, 0.5), y0 + rnd(0.35, 0.6), s.z + Math.sin(a) * rnd(0.35, 0.5));
      tube([s, s.clone().lerp(e, 0.5).add(V(0, 0.06, 0)), e], 0.018, 0.01, stem); ends.push(e);
      clump(cards, e, 0.24, 6, [0.36, 0.5], crown, { m: pick([[0.35, plain], [0.65, fruiting]]) }); clump(cards, s.clone().lerp(e, 0.5), 0.2, 4, [0.34, 0.46], crown, { m: plain }); }
    clump(cards, V(x + 0.05, 1.3, z), 0.26, 7, [0.36, 0.5], crown, { m: pick([[0.5, plain], [0.5, fruiting]]) });
    return { n: flush(cards), perches: ends.slice().sort((a, b) => b.z - a.z).slice(0, 3).map(e => ({ g: e.clone().add(V(0, 0.08, 0.05)), kind: "branch" })) }; };
  // アメリカムラサキシキブ (Callicarpa americana): an arching shrub, soft light-green leaves, tight balls of violet berries along the stems
  K.beautyberry = (x, z) => { const soft = { shape: "ovate", len: [46, 62], wid: [19, 25], base: [46, 86, 38], tip: [118, 156, 64], n: 24 };
    const balls = { z: 0.55, draw: (g, S) => { stalk(g, "#7a6a4a", 3, [[S * 0.2, S * 0.2], [S * 0.5, S * 0.42], [S * 0.78, S * 0.86]]);
      for (const [bx, by] of [[0.32, 0.31], [0.52, 0.47], [0.68, 0.68]]) for (let i = 0; i < 16; i++) { const a = R() * 6.28, d = Math.sqrt(R()) * 17; berry(g, bx * S + Math.cos(a) * d, by * S + Math.sin(a) * d * 0.8, rnd(5, 6.5), [156, 62, 184]); } } };
    const plain = mat(spray(soft)), ripe = mat(spray({ ...soft, n: 18, extras: [balls] }));
    const bark = barkMat([116, 104, 80], [88, 78, 60]), cards = [], crown = V(x, 0.6, z), tops = [];
    for (let i = 0; i < 7; i++) { const a = i * 0.9 + 0.2, L = rnd(0.32, 0.48), h = rnd(0.7, 0.95), e = V(x + Math.cos(a) * L, h * 0.62, z + Math.sin(a) * L * 0.8), m = V(x + Math.cos(a) * L * 0.4, h, z + Math.sin(a) * L * 0.32);
      tube([V(x, -0.05, z), m, e], 0.016, 0.009, bark); tops.push(m);
      for (const t of [0.35, 0.68, 1.0]) clump(cards, new THREE.CatmullRomCurve3([V(x, 0, z), m, e]).getPointAt(t), 0.2, 6, [0.3, 0.42], crown, { crownW: 0.9, m: pick([[0.45, plain], [0.55, ripe]]) }); }
    return { n: flush(cards), perches: tops.slice().sort((a, b) => (b.z + b.y) - (a.z + a.y)).slice(0, 3).map(p => ({ g: p.clone().add(V(0, 0.12, 0.05)), kind: "shrub" })) }; };
  // ヒマワリ (Helianthus annuus): a few stalks with big heart leaves and heads of yellow petals round a dark seed disc (オウゴンヒワ・アオカケス・カロライナコガラ…)
  K.sunflower = (x, z) => { const hearts = mat(spray({ shape: "heart", len: [78, 98], wid: [40, 50], base: [40, 80, 34], tip: [108, 146, 56], n: 9, twigs: [[0.5, 0.3], [0.38, 0.42], [0.62, 0.44]], droop: [0.5, 1.3] }));
    const headT = P.paintedTex(256, (g, S) => { const c = S / 2; g.translate(c, c);
      for (const [n, r0, k] of [[22, 0.47, 0.86], [21, 0.44, 1.0]]) for (let i = 0; i < n; i++) { g.save(); g.rotate((i + (k < 1 ? 0.5 : 0)) / n * Math.PI * 2); const gr = g.createLinearGradient(0, 0, 0, -c * r0);
        gr.addColorStop(0.4, rgb([226, 140, 14], k)); gr.addColorStop(1, rgb([252, 204, 40], k)); g.fillStyle = gr; g.beginPath(); g.ellipse(0, -c * r0 * 0.62, c * 0.075, c * r0 * 0.42, 0, 0, 7); g.fill(); g.restore(); }
      const dg = g.createRadialGradient(-c * 0.06, -c * 0.06, 2, 0, 0, c * 0.36); dg.addColorStop(0, "#5c3a18"); dg.addColorStop(1, "#2a170a"); g.fillStyle = dg; g.beginPath(); g.arc(0, 0, c * 0.36, 0, 7); g.fill();
      for (let i = 0; i < 160; i++) { const r = Math.sqrt(i / 160) * c * 0.33, a = i * 2.39996; g.fillStyle = i % 3 ? "rgba(120,80,30,0.55)" : "rgba(20,10,4,0.5)"; g.beginPath(); g.arc(Math.cos(a) * r, Math.sin(a) * r, 2.2, 0, 7); g.fill(); } });
    const headMat = P.keepNormals(new THREE.MeshStandardMaterial({ map: headT.map, alphaMap: headT.alphaMap, alphaTest: 0.5, side: THREE.DoubleSide, roughness: 0.75 }));
    const stem = new THREE.MeshStandardMaterial({ color: 0x5f8436, roughness: 0.8 }), cards = [], perches = [];
    const cw = camera.getWorldPosition(new THREE.Vector3());
    for (const [dx, dz, h] of [[-0.18, 0.02, 1.55], [0.12, -0.1, 1.9], [0.24, 0.16, 1.7]]) { const bx = x + dx, bz = z + dz, top = V(bx + 0.06, h, bz + 0.04);
      tube([V(bx, -0.05, bz), V(bx + 0.02, h * 0.5, bz), V(bx + 0.05, h * 0.92, bz + 0.02), top], 0.024, 0.016, stem);
      for (let y = 0.35; y < h - 0.25; y += 0.32) clump(cards, V(bx + 0.02, y, bz), 0.16, 2, [0.34, 0.44], V(bx, h * 0.5, bz), { crownW: 0.5, m: hearts });
      // the head: a disc turned toward you (and a little down), its normal kept facing out
      const head = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), headMat), k = 0.44 + R() * 0.08; head.scale.setScalar(k); head.position.copy(top).add(V(0, 0.04, 0.05));
      world.add(head); head.lookAt(cw.x, cw.y - 0.6, cw.z); head.castShadow = head.receiveShadow = true;
      perches.push({ g: top.clone().add(V(0, 0.04 + k * 0.48, 0.05)), kind: "branch" }); }
    return { n: flush(cards), perches }; };

  const plant = (id, [x, z]) => { const f = K[id]; if (!f) { log("plants: no drawing yet for", id); return { perches: [] }; }
    const got = f(x, z); log("plants:", id, "at", x, z, "cards", got.n); return got; };
  return { plant, kinds: Object.keys(K) };
}

// plants=kaki,nanten,... in spot order ("-" = empty spot): draws each on its spot (each plant with its own random numbers, so it
// looks the same whatever else is planted) and adds its places for birds to the app perches, marked with the plant and the spot
export function plantSpots({ THREE, world, camera, P, log, spots, ids, appOut, W, H }) {
  const cw = camera.getWorldPosition(new THREE.Vector3());
  ids.split(",").forEach((id, i) => { if (!id || id === "-" || !spots[i]) return;
    const seed = 101 + 7919 * (i + 1) + [...id].reduce((a, c) => (a * 31 + c.charCodeAt(0)) % 100003, 7), got = makePlants({ THREE, world, camera, P, log, seed }).plant(id, spots[i]);
    if (appOut) for (const pc of got.perches) { const w = world.localToWorld(pc.g.clone()), s = w.clone().project(camera);
      appOut.perches.push({ x: +((s.x + 1) / 2 * W).toFixed(1), y: +((1 - s.y) / 2 * H).toFixed(1), d: +cw.distanceTo(w).toFixed(2), kind: pc.kind, surface: false, shadow: [0, 0],
        g: pc.g.toArray().map(v => +v.toFixed(2)), plant: id, spot: i + 1 }); } });
}
