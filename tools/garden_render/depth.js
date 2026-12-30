// depth=1 (satoyama.html): how far the garden is from the camera at every pixel, for plants drawn somewhere else (tools/garden_real):
// a plant's pixel is seen only where the garden is not nearer. The distance along the view axis over 60 m, packed into 24 bits (R high).
// Drawn last, at the working size (w*ss), without smoothing. It changes every material.
export const DEPTH_FAR = 60;
export function gardenDepth({ THREE, renderer, scene, camera }) {
  const made = new Map();
  const conv = m => { if (made.has(m.uuid)) return made.get(m.uuid);
    const a = m.alphaMap || null, cut = m.alphaTest > 0 ? m.alphaTest : (a || m.transparent ? 0.5 : 0);
    const b = new THREE.MeshBasicMaterial({ map: m.map || null, alphaMap: a, alphaTest: cut, side: m.side ?? THREE.FrontSide, fog: false, toneMapped: false });
    b.onBeforeCompile = s => {
      s.vertexShader = s.vertexShader.replace("#include <common>", "#include <common>\nvarying float vDist;").replace("#include <project_vertex>", "#include <project_vertex>\nvDist = -mvPosition.z;");
      s.fragmentShader = s.fragmentShader.replace("#include <common>", "#include <common>\nvarying float vDist;")
        .replace("#include <dithering_fragment>", `float q = floor(clamp(vDist / ${DEPTH_FAR.toFixed(1)}, 0., .9999999) * 16777215.);
          gl_FragColor = vec4(floor(q / 65536.), floor(mod(q, 65536.) / 256.), mod(q, 256.), 255.) / 255.;`); };
    made.set(m.uuid, b); return b; };
  scene.traverse(o => { if (!o.isMesh) { if (o.isPoints || o.isLine || o.isSprite) o.visible = false; return; }
    o.material = Array.isArray(o.material) ? o.material.map(conv) : conv(o.material); });
  scene.background = null; scene.fog = null; scene.overrideMaterial = null;
  renderer.setRenderTarget(null); renderer.toneMapping = THREE.NoToneMapping; renderer.autoClear = true; renderer.setClearColor(0xffffff, 1); renderer.clear();
  renderer.render(scene, camera);
  return renderer.domElement.toDataURL("image/png");
}
