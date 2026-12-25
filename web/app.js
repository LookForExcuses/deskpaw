import * as THREE from './vendor/three.module.js';

const COATS = [
  { id: 'black', name: 'Уголёк', fur: '#1e2129', accent: '#2c303b', belly: '#232630', paw: '#1e2129', eye: '#9FE848', earInner: '#F48FB1', pattern: 'solid' },
  { id: 'paws', name: 'Носочки', fur: '#20232c', accent: '#2f3440', belly: '#252933', paw: '#F6F5F0', eye: '#F5BD38', earInner: '#F48FB1', pattern: 'solid' },
  { id: 'tuxedo', name: 'Смокинг', fur: '#16181e', accent: '#252831', belly: '#F5F4EE', paw: '#F5F4EE', eye: '#6CE06E', earInner: '#F48FB1', pattern: 'tuxedo' },
  { id: 'siamese', name: 'Сиамский', fur: '#EFE5D2', accent: '#4C372B', belly: '#F7F0E2', paw: '#473328', eye: '#58B9FF', earInner: '#E59CA4', pattern: 'pointed' },
  { id: 'flame', name: 'Огненный', fur: '#FAF3E8', accent: '#E8843C', belly: '#FFFBF4', paw: '#EE944E', eye: '#63C5FF', earInner: '#F7AF9D', pattern: 'pointed' },
  { id: 'silver', name: 'Серебро', fur: '#D7DCE3', accent: '#848D9B', belly: '#F2F4F7', paw: '#B5BDC9', eye: '#5AD39A', earInner: '#F2A2B4', pattern: 'shaded' },
  { id: 'ginger', name: 'Рыжик', fur: '#EE9446', accent: '#C86724', belly: '#FBF8F2', paw: '#FBF8F2', eye: '#67CC73', earInner: '#F7A4A4', pattern: 'tabby' },
  { id: 'pink', name: 'Розовый', fur: '#F9D6DE', accent: '#EC9DB0', belly: '#FFF2F5', paw: '#FFF2F5', eye: '#F6C453', earInner: '#F07594', pattern: 'solid' },
];

const state = {
  coat: COATS[0],
  desk: 'keyboardMouse',
  headphones: false,
  walkman: false,
  santa: false,
  lights: false,
  chroma: false,
  passwordMode: false,
  sound: true,
  eyeX: 0,
  eyeY: 0,
  targetEyeX: 0,
  targetEyeY: 0,
  orbitYaw: 0.16,
  orbitPitch: 0.08,
  leftPaw: 0,
  rightPaw: 0,
  leftPawNorm: 0.42,
  purrUntil: 0,
  lastActivity: performance.now(),
  activeKeys: [],
  trail: [],
};

// Audio click
let audioCtx = null;
function playClick() {
  if (!state.sound || state.passwordMode) return;
  try {
    if (!audioCtx) audioCtx = new (window.AudioContext || window.webkitAudioContext)();
    const osc = audioCtx.createOscillator();
    const gain = audioCtx.createGain();
    osc.type = 'triangle';
    osc.frequency.setValueAtTime(260, audioCtx.currentTime);
    osc.frequency.exponentialRampToValueAtTime(95, audioCtx.currentTime + 0.032);
    gain.gain.setValueAtTime(0.09, audioCtx.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, audioCtx.currentTime + 0.035);
    osc.connect(gain);
    gain.connect(audioCtx.destination);
    osc.start();
    osc.stop(audioCtx.currentTime + 0.04);
  } catch (_) {}
}

// Theme & CLI copy
const themeBtn = document.getElementById('themeToggle');
if (themeBtn) {
  themeBtn.addEventListener('click', () => {
    const root = document.documentElement;
    const next = root.getAttribute('data-theme') === 'night' ? 'day' : 'night';
    root.setAttribute('data-theme', next);
    themeBtn.textContent = next === 'night' ? 'Тема: Ночь' : 'Тема: День';
  });
}

const copyBtn = document.getElementById('copyCliBtn');
if (copyBtn) {
  copyBtn.addEventListener('click', async () => {
    const cmd = document.getElementById('installCmd').textContent;
    try {
      await navigator.clipboard.writeText(cmd);
      copyBtn.textContent = 'Скопировано!';
      setTimeout(() => { copyBtn.textContent = 'Копировать'; }, 1800);
    } catch (_) {}
  });
}

// Coat Swatches
const coatGrid = document.getElementById('coatGrid');
COATS.forEach((c, idx) => {
  const btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'chip-btn' + (idx === 0 ? ' active' : '');
  btn.innerHTML = `<span class="swatch-dot" style="background:${c.fur}"></span><span>${c.name}</span>`;
  btn.addEventListener('click', () => {
    coatGrid.querySelectorAll('.chip-btn').forEach((el) => el.classList.remove('active'));
    btn.classList.add('active');
    state.coat = c;
    applyCoatTo3DCat(c);
  });
  coatGrid.appendChild(btn);
});

// Controls
document.querySelectorAll('[data-desk]').forEach((btn) => {
  btn.addEventListener('click', () => {
    document.querySelectorAll('[data-desk]').forEach((el) => el.classList.remove('active'));
    btn.classList.add('active');
    state.desk = btn.getAttribute('data-desk');
    if (state.desk === 'tablet' && state.trail.length === 0) {
      state.trail = [
        { x: 0.5, y: 0.16, brk: true },
        { x: 0.25, y: 0.52, brk: false },
        { x: 0.40, y: 0.52, brk: false },
        { x: 0.20, y: 0.80, brk: false },
        { x: 0.80, y: 0.80, brk: false },
        { x: 0.60, y: 0.52, brk: false },
        { x: 0.75, y: 0.52, brk: false },
        { x: 0.5, y: 0.16, brk: false },
      ];
      redrawTabletCanvas();
    }
    syncDeskVisibility();
  });
});

document.querySelectorAll('[data-acc]').forEach((btn) => {
  btn.addEventListener('click', () => {
    const kind = btn.getAttribute('data-acc');
    if (kind === 'headphones') {
      state.headphones = !state.headphones;
      if (state.headphones) state.walkman = false;
    } else if (kind === 'walkman') {
      state.walkman = !state.walkman;
      if (state.walkman) state.headphones = false;
    } else if (kind === 'santa') {
      state.santa = !state.santa;
    } else if (kind === 'lights') {
      state.lights = !state.lights;
    }
    document.querySelector('[data-acc="headphones"]').classList.toggle('active', state.headphones);
    document.querySelector('[data-acc="walkman"]').classList.toggle('active', state.walkman);
    document.querySelector('[data-acc="santa"]').classList.toggle('active', state.santa);
    document.querySelector('[data-acc="lights"]').classList.toggle('active', state.lights);
    syncAccessoryVisibility();
  });
});

// ======================== THREE.JS 3D SCENE ========================
const canvas = document.getElementById('catCanvas');
const moodLabel = document.getElementById('simMoodLabel');

const renderer = new THREE.WebGLRenderer({ canvas, alpha: true, antialias: true });
renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
renderer.setSize(480, 360, false);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;

const scene = new THREE.Scene();

const orbitPivot = new THREE.Group();
scene.add(orbitPivot);

const camera = new THREE.PerspectiveCamera(33, 480 / 360, 0.2, 40);
camera.position.set(0, 0.45, 5.8);
camera.lookAt(0, -0.05, 0.05);
orbitPivot.add(camera);

// Studio Lights
const keyLight = new THREE.DirectionalLight(0xfff7ec, 2.2);
keyLight.position.set(-2.5, 4.2, 4.5);
keyLight.castShadow = true;
keyLight.shadow.mapSize.set(1024, 1024);
scene.add(keyLight);

const fillLight = new THREE.DirectionalLight(0xc2dcff, 1.25);
fillLight.position.set(3.2, 1.4, 3.6);
scene.add(fillLight);

const rimLight = new THREE.DirectionalLight(0xe4eeff, 2.2);
rimLight.position.set(0.2, 2.8, -4.2);
scene.add(rimLight);

const backBottomRim = new THREE.DirectionalLight(0x9fb8e8, 1.1);
backBottomRim.position.set(-2.5, -0.5, -3.5);
scene.add(backBottomRim);

scene.add(new THREE.AmbientLight(0xffffff, 0.92));

// Materials
function makeCoatTextures(coat) {
  const headCv = document.createElement('canvas');
  headCv.width = 256;
  headCv.height = 128;
  const hctx = headCv.getContext('2d');
  hctx.fillStyle = coat.fur;
  hctx.fillRect(0, 0, 256, 128);

  const fx = 128;
  if (coat.pattern === 'pointed') {
    const g = hctx.createRadialGradient(fx, 72, 0, fx, 72, 46);
    g.addColorStop(0, coat.accent);
    g.addColorStop(1, coat.fur);
    hctx.fillStyle = g;
    hctx.fillRect(0, 0, 256, 128);
  } else if (coat.pattern === 'tuxedo') {
    hctx.fillStyle = coat.belly;
    hctx.beginPath();
    hctx.moveTo(fx, 48);
    hctx.quadraticCurveTo(fx - 20, 74, fx - 38, 114);
    hctx.lineTo(fx + 38, 114);
    hctx.quadraticCurveTo(fx + 20, 74, fx, 48);
    hctx.fill();
  } else if (coat.pattern === 'tabby') {
    hctx.strokeStyle = coat.accent;
    hctx.lineWidth = 4.5;
    hctx.lineCap = 'round';
    [-14, 0, 14].forEach((dx) => {
      hctx.beginPath();
      hctx.moveTo(fx + dx, 36);
      hctx.lineTo(fx + dx * 0.7, 18);
      hctx.stroke();
    });
  } else if (coat.pattern === 'shaded') {
    const g = hctx.createLinearGradient(0, 0, 0, 128);
    g.addColorStop(0, coat.accent);
    g.addColorStop(1, coat.fur);
    hctx.fillStyle = g;
    hctx.fillRect(0, 0, 256, 128);
  }

  hctx.fillStyle = coat.earInner;
  hctx.globalAlpha = 0.36;
  hctx.beginPath();
  hctx.ellipse(fx - 24, 82, 9, 5.5, 0, 0, Math.PI * 2);
  hctx.ellipse(fx + 24, 82, 9, 5.5, 0, 0, Math.PI * 2);
  hctx.fill();
  hctx.strokeStyle = coat.earInner;
  hctx.globalAlpha = 0.45;
  hctx.lineWidth = 1.6;
  [fx - 28, fx + 20].forEach((sx) => {
    [-3, 2, 7].forEach((dx) => {
      hctx.beginPath();
      hctx.moveTo(sx + dx, 80);
      hctx.lineTo(sx + dx + 2, 85);
      hctx.stroke();
    });
  });

  const headTex = new THREE.CanvasTexture(headCv);
  headTex.colorSpace = THREE.SRGBColorSpace;
  return headTex;
}

const irisTexCache = new Map();
function makeIrisTexture(hexColor) {
  if (irisTexCache.has(hexColor)) return irisTexCache.get(hexColor);
  const cv = document.createElement('canvas');
  cv.width = 128; cv.height = 128;
  const ctx = cv.getContext('2d');
  const col = new THREE.Color(hexColor);
  const topCol = col.clone().multiplyScalar(0.55).getStyle();
  const midCol = col.getStyle();
  const botCol = col.clone().lerp(new THREE.Color(0xffffff), 0.32).getStyle();
  const g = ctx.createLinearGradient(0, 0, 0, 128);
  g.addColorStop(0, topCol);
  g.addColorStop(0.52, midCol);
  g.addColorStop(1, botCol);
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, 128, 128);
  const tex = new THREE.CanvasTexture(cv);
  tex.colorSpace = THREE.SRGBColorSpace;
  irisTexCache.set(hexColor, tex);
  return tex;
}

// Parametric Sculpted BufferGeometry Helper
function buildSculptedGeo(uSteps, vSteps, pointAt) {
  const cols = uSteps + 1;
  const positions = [];
  const uvs = [];
  const indices = [];
  for (let iv = 0; iv <= vSteps; iv++) {
    const v = iv / vSteps;
    for (let iu = 0; iu <= uSteps; iu++) {
      const u = iu / uSteps;
      const p = pointAt(u, v);
      positions.push(p[0], p[1], p[2]);
      uvs.push(u, 1 - v);
    }
  }
  for (let iv = 0; iv < vSteps; iv++) {
    for (let iu = 0; iu < uSteps; iu++) {
      const a = iv * cols + iu;
      const b = iv * cols + iu + 1;
      const c = (iv + 1) * cols + iu;
      const d = (iv + 1) * cols + iu + 1;
      indices.push(a, c, b, b, c, d);
    }
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geo.setAttribute('uv', new THREE.Float32BufferAttribute(uvs, 2));
  geo.setIndex(indices);
  geo.computeVertexNormals();
  return geo;
}

function makeSculptedHeadGeo() {
  return buildSculptedGeo(44, 28, (u, v) => {
    const theta = (u - 0.5) * Math.PI * 2;
    const phi = v * Math.PI;
    const nx = Math.sin(phi) * Math.sin(theta);
    const ny = Math.cos(phi);
    const nz = Math.sin(phi) * Math.cos(theta);
    const cheekBand = Math.exp(-Math.pow((ny + 0.18) / 0.45, 2));
    const crownTaper = ny > 0.25 ? 1 - 0.045 * Math.pow((ny - 0.25) / 0.75, 1.5) : 1;
    const rx = 0.65 * crownTaper * (1 + 0.045 * cheekBand);
    const ry = 0.51;
    const rz = 0.53 * (1 + 0.025 * cheekBand);
    let pz = nz * rz;
    if (nz > 0.20) pz -= Math.pow((nz - 0.20) / 0.80, 1.6) * 0.022;
    let py = ny * ry;
    if (ny < -0.58) py += (-0.58 - ny) * 0.05;
    return [nx * rx, py, pz];
  });
}

function makeSculptedBodyGeo() {
  return buildSculptedGeo(36, 24, (u, v) => {
    const theta = (u - 0.5) * Math.PI * 2;
    const phi = v * Math.PI;
    const nx = Math.sin(phi) * Math.sin(theta);
    const ny = Math.cos(phi);
    const nz = Math.sin(phi) * Math.cos(theta);
    const tDown = (1 - ny) * 0.5;
    const pear = 0.72 + 0.38 * Math.sin(Math.min(tDown * 1.15, 1) * Math.PI * 0.75);
    const rx = 0.52 * pear;
    const ry = 0.48;
    const rz = 0.46 * pear;
    let py = ny * ry;
    let pz = nz * rz;
    if (nz > 0.1) pz += Math.exp(-Math.pow((ny + 0.18) / 0.42, 2)) * Math.pow(nz, 1.2) * 0.055;
    if (ny < -0.62) py = -0.62 * ry + (ny + 0.62) * ry * 0.28;
    return [nx * rx, py, pz];
  });
}

function makeSculptedEarGeo(inner) {
  return buildSculptedGeo(20, 14, (u, v) => {
    const ang = u * Math.PI * 2;
    const height = inner ? 0.28 : 0.44;
    const prof = Math.pow(Math.sin(v * Math.PI * 0.5), 0.78);
    const rx = (inner ? 0.125 : 0.225) * prof * (1 + 0.05 * (1 - v));
    const rz = (inner ? 0.055 : 0.125) * (0.45 + 0.55 * prof);
    const x = Math.cos(ang) * rx;
    let z = Math.sin(ang) * rz;
    if (!inner && Math.sin(ang) > 0) z *= 0.62;
    const y = (1 - v) * height;
    return [x, y, z - (1 - v) * 0.025];
  });
}

function makeSculptedPawGeo() {
  return buildSculptedGeo(24, 18, (u, v) => {
    const theta = (u - 0.5) * Math.PI * 2;
    const phi = v * Math.PI;
    const nx = Math.sin(phi) * Math.sin(theta);
    const ny = Math.cos(phi);
    const nz = Math.sin(phi) * Math.cos(theta);
    const rx = 0.162 * (nz > 0 ? 1 + 0.10 * nz : 1);
    const ry = 0.105;
    const rz = 0.182;
    let py = ny * ry;
    let pz = nz * rz;
    if (nz > 0.35 && Math.abs(ny) < 0.75) {
      const scallop = Math.cos(nx * Math.PI * 3) * 0.5 + 0.5;
      pz += scallop * Math.pow((nz - 0.35) / 0.65, 1.3) * 0.026;
    }
    if (ny < -0.4) py = -0.4 * ry + (ny + 0.4) * ry * 0.45;
    return [nx * rx, py, pz];
  });
}

// Indie Toy 4-Step Toon Gradient
const toonGrad = new THREE.DataTexture(new Uint8Array([115, 168, 218, 255]), 4, 1, THREE.RedFormat);
toonGrad.minFilter = THREE.NearestFilter;
toonGrad.magFilter = THREE.NearestFilter;
toonGrad.needsUpdate = true;

const matHead = new THREE.MeshToonMaterial({ gradientMap: toonGrad });
const matFur = new THREE.MeshToonMaterial({ gradientMap: toonGrad });
const matEarAccent = new THREE.MeshToonMaterial({ gradientMap: toonGrad });
const matEarInner = new THREE.MeshToonMaterial({ gradientMap: toonGrad });
const matPaw = new THREE.MeshToonMaterial({ gradientMap: toonGrad });
const matBelly = new THREE.MeshToonMaterial({ gradientMap: toonGrad });
const matMuzzle = new THREE.MeshToonMaterial({ gradientMap: toonGrad });
const matMouth = new THREE.MeshToonMaterial({ gradientMap: toonGrad });
const matLid = new THREE.MeshToonMaterial({ gradientMap: toonGrad });
const matIris = new THREE.MeshStandardMaterial({ roughness: 0.14, metalness: 0.04 });
const matHappyArc = new THREE.MeshStandardMaterial({ roughness: 0.25 });

// Cat Rig (Sculpted Indie Designer Toy Proportions)
const catRoot = new THREE.Group();
catRoot.position.set(0, 0, -0.15);
scene.add(catRoot);

const torsoPivot = new THREE.Group();
torsoPivot.position.set(0, -0.45, -0.14);
catRoot.add(torsoPivot);

const torsoMesh = new THREE.Mesh(makeSculptedBodyGeo(), matFur);
torsoMesh.position.set(0, -0.02, 0);
torsoMesh.castShadow = true;
torsoPivot.add(torsoMesh);

const bellyMesh = new THREE.Mesh(new THREE.SphereGeometry(0.30, 24, 20), matBelly);
bellyMesh.scale.set(0.92, 1.06, 0.44);
bellyMesh.position.set(0, 0.06, 0.25);
torsoPivot.add(bellyMesh);

// Plump tucked haunches & feet
[-1, 1].forEach((side) => {
  const haunch = new THREE.Mesh(new THREE.SphereGeometry(0.20, 18, 16), matFur);
  haunch.scale.set(0.92, 0.96, 1.12);
  haunch.position.set(side * 0.34, -0.24, 0.08);
  torsoPivot.add(haunch);

  const foot = new THREE.Mesh(new THREE.SphereGeometry(0.12, 16, 14), matPaw);
  foot.scale.set(1.02, 0.62, 1.28);
  foot.position.set(side * 0.35, -0.35, 0.24);
  torsoPivot.add(foot);
});

// Velvety Seamless Sculpted S-Curve Plush Tail
const tailSegments = [];
const tailGeos = [];
const tailRootPivot = new THREE.Group();
tailRootPivot.position.set(0.32, -0.25, -0.24);
torsoPivot.add(tailRootPivot);
tailSegments.push(tailRootPivot);

const tailCurvePts = [];
for (let i = 0; i <= 16; i++) {
  const t = i / 16;
  tailCurvePts.push(new THREE.Vector3(
    0.08 + 0.54 * Math.sin(t * Math.PI * 0.72),
    0.06 * Math.sin(t * Math.PI) + 0.52 * Math.pow(t, 1.65),
    -0.10 * Math.sin(t * Math.PI * 1.1)
  ));
}
const smoothTailCurve = new THREE.CatmullRomCurve3(tailCurvePts);
const tailTube = new THREE.Mesh(new THREE.TubeGeometry(smoothTailCurve, 28, 0.072, 14, false), matFur);
tailRootPivot.add(tailTube);
const tailTip = new THREE.Mesh(new THREE.SphereGeometry(0.072, 14, 12), matFur);
tailTip.position.copy(tailCurvePts[tailCurvePts.length - 1]);
tailRootPivot.add(tailTip);
tailGeos.push(tailTube, tailTip);

// Neck & Sculpted Mochi/Bao Chibi Head
const neckPivot = new THREE.Group();
neckPivot.position.set(0, 0.36, 0.03);
torsoPivot.add(neckPivot);

const headMesh = new THREE.Mesh(makeSculptedHeadGeo(), matHead);
headMesh.position.set(0, 0.18, 0.02);
headMesh.castShadow = true;
neckPivot.add(headMesh);

const faceAnchor = new THREE.Group();
faceAnchor.position.set(0, 0.18, 0.02);
neckPivot.add(faceAnchor);

// Organic Lofted Indie Toy Ears
function makeEar(x, rotZ) {
  const p = new THREE.Group();
  p.position.set(x, 0.30, -0.03);
  p.rotation.set(0.08, x < 0 ? 0.16 : -0.16, rotZ);
  const outer = new THREE.Mesh(makeSculptedEarGeo(false), matEarAccent);
  outer.position.y = -0.02;
  p.add(outer);

  const inner = new THREE.Mesh(makeSculptedEarGeo(true), matEarInner);
  inner.position.set(0, 0.038, 0.050);
  p.add(inner);

  faceAnchor.add(p);
  return p;
}
const earL = makeEar(-0.34, 0.32);
const earR = makeEar(0.34, -0.32);

// Cheek puffs, embossed blush ovals, candy nose, ":3" mouth, fine whiskers
[-0.052, 0.052].forEach((mx) => {
  const mz = new THREE.Mesh(new THREE.SphereGeometry(0.060, 16, 12), matMuzzle);
  mz.scale.set(1.12, 0.72, 0.35);
  mz.position.set(mx, -0.112, 0.495);
  faceAnchor.add(mz);
});

const blushMat = new THREE.MeshBasicMaterial({ color: 0xfc8ea6, transparent: true, opacity: 0.56 });
[-1, 1].forEach((side) => {
  const bl = new THREE.Mesh(new THREE.SphereGeometry(0.085, 16, 12), blushMat);
  bl.scale.set(1.20, 0.58, 0.16);
  bl.position.set(side * 0.32, -0.135, 0.415);
  bl.rotation.set(0.08, side * 0.45, -side * 0.10);
  faceAnchor.add(bl);
});

const noseMesh = new THREE.Mesh(new THREE.ConeGeometry(0.046, 0.048, 3), matEarInner);
noseMesh.rotation.set(Math.PI, Math.PI, 0);
noseMesh.scale.set(1.15, 0.85, 0.65);
noseMesh.position.set(0, -0.072, 0.515);
faceAnchor.add(noseMesh);

[-1, 1].forEach((side) => {
  const sm = new THREE.Mesh(new THREE.TorusGeometry(0.042, 0.010, 8, 16, Math.PI), matMouth);
  sm.rotation.z = Math.PI;
  sm.position.set(side * 0.041, -0.108, 0.506);
  faceAnchor.add(sm);
});

const whiskerMat = new THREE.MeshToonMaterial({ color: 0xebedf2, gradientMap: toonGrad });
[-1, 1].forEach((side) => {
  [-1, 0, 1].forEach((row) => {
    const w = new THREE.Mesh(new THREE.CapsuleGeometry(0.007, row === 0 ? 0.28 : 0.23, 4, 8), whiskerMat);
    w.position.set(side * 0.54, -0.095 + row * 0.048, 0.28);
    w.rotation.set(0.06, side * -0.25, Math.PI * 0.5 + side * row * 0.17);
    faceAnchor.add(w);
  });
});

// Expressive Indie-Toy Eyes (tapered upper lash arc + gradient jewel iris + crisp double catchlight)
const eyeRimMat = new THREE.MeshBasicMaterial({ color: 0x16141d });
function makeEye(xPos) {
  const side = xPos < 0 ? -1 : 1;
  const pivot = new THREE.Group();
  pivot.position.set(xPos, -0.012, 0.456);
  pivot.rotation.set(0.02, side * 0.14, 0);
  faceAnchor.add(pivot);

  const rim = new THREE.Mesh(new THREE.TorusGeometry(0.146, 0.012, 10, 22, Math.PI * 0.78), eyeRimMat);
  rim.rotation.z = Math.PI * 0.11;
  rim.scale.set(1.02, 1.06, 1.0);
  rim.position.set(0, 0.006, 0.036);
  pivot.add(rim);

  const iris = new THREE.Mesh(new THREE.SphereGeometry(0.142, 24, 20), matIris);
  iris.scale.set(1.02, 1.08, 0.42);
  pivot.add(iris);

  const pupilGroup = new THREE.Group();
  pivot.add(pupilGroup);

  const pupil = new THREE.Mesh(
    new THREE.SphereGeometry(0.072, 18, 16),
    new THREE.MeshBasicMaterial({ color: 0x050608 })
  );
  pupil.scale.set(0.88, 1.06, 0.30);
  pupil.position.set(0, 0, 0.044);
  pupilGroup.add(pupil);

  const g1 = new THREE.Mesh(new THREE.SphereGeometry(0.032, 10, 10), new THREE.MeshBasicMaterial({ color: 0xffffff }));
  g1.scale.set(1.15, 0.92, 0.45);
  g1.position.set(-0.038, 0.040, 0.068);
  pupilGroup.add(g1);

  const g2 = new THREE.Mesh(new THREE.SphereGeometry(0.015, 8, 8), new THREE.MeshBasicMaterial({ color: 0xffffff }));
  g2.position.set(0.036, -0.032, 0.090);
  pupilGroup.add(g2);

  const lid = new THREE.Mesh(new THREE.SphereGeometry(0.150, 20, 16), matLid);
  lid.scale.set(1.04, 1.05, 0.68);
  lid.position.z = 0.012;
  lid.visible = false;
  pivot.add(lid);

  const happyArc = new THREE.Group();
  for (let i = 0; i < 5; i++) {
    const t = i / 4;
    const ang = 0.25 * Math.PI + t * 0.5 * Math.PI;
    const r = 0.092;
    const seg = new THREE.Mesh(new THREE.CapsuleGeometry(0.015, 0.050, 6, 10), matHappyArc);
    seg.position.set(-Math.cos(ang) * r, Math.sin(ang) * r - 0.056, 0.118);
    seg.rotation.z = ang - Math.PI * 0.5;
    happyArc.add(seg);
  }
  happyArc.visible = false;
  pivot.add(happyArc);

  return { pivot, rim, pupilGroup, lid, happyArc };
}
const eyeL = makeEye(-0.238);
const eyeR = makeEye(0.238);

// Arms & Marshmallow Mitten Paws
function makeArm(xPos, hasStylus) {
  const shoulder = new THREE.Group();
  shoulder.position.set(xPos, 0.07, 0.14);
  torsoPivot.add(shoulder);

  const forearm = new THREE.Mesh(new THREE.CapsuleGeometry(0.096, 0.24, 10, 18), matFur);
  forearm.position.set(0, -0.17, 0.10);
  forearm.rotation.x = -0.35;
  shoulder.add(forearm);

  const paw = new THREE.Mesh(makeSculptedPawGeo(), matPaw);
  paw.position.set(0, -0.19, 0.05);
  paw.rotation.x = 1.08;
  forearm.add(paw);

  let stylus = null;
  if (hasStylus) {
    stylus = new THREE.Mesh(
      new THREE.CylinderGeometry(0.018, 0.014, 0.42, 10),
      new THREE.MeshStandardMaterial({ color: 0x262b36, roughness: 0.4 })
    );
    stylus.position.set(-0.04, 0.02, 0.04);
    stylus.rotation.set(-0.35, 0.12, -0.25);
    stylus.visible = false;
    paw.add(stylus);
  }

  return { shoulder, forearm, paw, stylus };
}
const armL = makeArm(-0.39, false);
const armR = makeArm(0.39, true);

// Accessories
const santaGroup = new THREE.Group();
santaGroup.position.set(0, 0.44, 0.02);
santaGroup.rotation.set(0.10, 0, -0.06);
const hatWhiteMat = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.9 });
const hatRedMat = new THREE.MeshStandardMaterial({ color: 0xd9212e, roughness: 0.75 });
const hatBrim = new THREE.Mesh(new THREE.TorusGeometry(0.24, 0.065, 14, 28), hatWhiteMat);
hatBrim.rotation.x = Math.PI * 0.5;
santaGroup.add(hatBrim);
const hatCone = new THREE.Mesh(new THREE.ConeGeometry(0.22, 0.44, 24), hatRedMat);
hatCone.position.set(-0.04, 0.21, -0.02);
hatCone.rotation.z = 0.24;
santaGroup.add(hatCone);
const hatPom = new THREE.Mesh(new THREE.SphereGeometry(0.072, 16, 14), hatWhiteMat);
hatPom.position.set(-0.14, 0.43, -0.04);
santaGroup.add(hatPom);

const scarfGroup = new THREE.Group();
const scarfRing = new THREE.Mesh(new THREE.TorusGeometry(0.38, 0.09, 14, 28), hatRedMat);
scarfRing.rotation.x = Math.PI * 0.5;
scarfRing.position.set(0, -0.06, 0.02);
scarfGroup.add(scarfRing);
const scarfDrop = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.36, 0.06), hatRedMat);
scarfDrop.position.set(0.22, -0.22, 0.34);
scarfDrop.rotation.set(-0.24, 0, 0.16);
scarfGroup.add(scarfDrop);
neckPivot.add(scarfGroup);
faceAnchor.add(santaGroup);

// Headphones
const hpGroup = new THREE.Group();
const hpBandMat = new THREE.MeshStandardMaterial({ color: 0x262932, roughness: 0.4, metalness: 0.5 });
const hpCupMat = new THREE.MeshStandardMaterial({ color: 0x2e323d, roughness: 0.5 });
const hpRgbMat = new THREE.MeshStandardMaterial({ color: 0x4ad9ff, emissive: 0x4ad9ff, emissiveIntensity: 0.8 });

const archPts = [];
for (let i = 0; i <= 20; i++) {
  const a = (i / 20) * Math.PI;
  archPts.push(new THREE.Vector3(-Math.cos(a) * 0.70, 0.02 + Math.sin(a) * 0.53, 0));
}
const hpArchCurve = new THREE.CatmullRomCurve3(archPts);
const hpBand = new THREE.Mesh(new THREE.TubeGeometry(hpArchCurve, 24, 0.036, 10, false), hpBandMat);
hpGroup.add(hpBand);

const cupGeo = new THREE.CylinderGeometry(0.155, 0.155, 0.105, 24);
const cupL = new THREE.Mesh(cupGeo, hpCupMat);
cupL.rotation.z = Math.PI * 0.5;
cupL.position.set(-0.69, 0.01, 0.02);
hpGroup.add(cupL);
const cupR = new THREE.Mesh(cupGeo, hpCupMat);
cupR.rotation.z = Math.PI * 0.5;
cupR.position.set(0.69, 0.01, 0.02);
hpGroup.add(cupR);

const ringGeo = new THREE.TorusGeometry(0.122, 0.017, 10, 24);
const rgbL = new THREE.Mesh(ringGeo, hpRgbMat);
rgbL.rotation.y = Math.PI * 0.5;
rgbL.position.set(-0.745, 0.01, 0.02);
hpGroup.add(rgbL);
const rgbR = new THREE.Mesh(ringGeo, hpRgbMat);
rgbR.rotation.y = Math.PI * 0.5;
rgbR.position.set(0.745, 0.01, 0.02);
hpGroup.add(rgbR);
faceAnchor.add(hpGroup);

// Desk & Peripherals
const deskGroup = new THREE.Group();
deskGroup.position.set(0, -0.68, 0.48);
deskGroup.rotation.x = 0.28;
scene.add(deskGroup);

const kbGroup = new THREE.Group();
kbGroup.position.set(-0.20, 0, 0);
deskGroup.add(kbGroup);

const kbChassis = new THREE.Mesh(
  new THREE.BoxGeometry(2.02, 0.11, 0.76),
  new THREE.MeshStandardMaterial({ color: 0x1e2129, roughness: 0.55 })
);
kbChassis.receiveShadow = true;
kbGroup.add(kbChassis);

const keyMeshes = [];
for (let r = 0; r < 5; r++) {
  const row = [];
  const cols = r === 4 ? 8 : 13;
  for (let c = 0; c < cols; c++) {
    const isSpace = r === 4 && c === 3;
    const isAcc = (r === 0 && c === 0) || (r === 2 && c === cols - 1) || isSpace;
    const w = isSpace ? 0.56 : 0.125;
    const mat = new THREE.MeshStandardMaterial({
      color: isAcc ? 0xf5a623 : 0x2d323e,
      roughness: 0.45,
    });
    const m = new THREE.Mesh(new THREE.BoxGeometry(w, 0.055, 0.115), mat);
    let x = -0.88 + c * 0.148;
    if (r === 4) {
      x = c < 3 ? -0.88 + c * 0.148 : c === 3 ? -0.18 : 0.26 + (c - 4) * 0.148;
    }
    m.position.set(x, 0.072, -0.25 + r * 0.125);
    m.userData = { isAcc, baseColor: isAcc ? 0xf5a623 : 0x2d323e };
    kbGroup.add(m);
    row.push(m);
  }
  keyMeshes.push(row);
}

// Fairy lights
const lightsGroup = new THREE.Group();
const lightCols = [0xff595e, 0xffca3a, 0x8ac926, 0x1982c4];
const bulbs = [];
for (let i = 0; i < 9; i++) {
  const col = lightCols[i % lightCols.length];
  const mat = new THREE.MeshStandardMaterial({ color: col, emissive: col, emissiveIntensity: 0.8 });
  const b = new THREE.Mesh(new THREE.SphereGeometry(0.032, 10, 10), mat);
  b.position.set(-0.84 + i * 0.21, 0.02 + (i % 2) * 0.02, 0.40);
  lightsGroup.add(b);
  bulbs.push(b);
}
kbGroup.add(lightsGroup);

// 3D Mouse
const mouseGroup = new THREE.Group();
mouseGroup.position.set(1.12, 0, 0.04);
const mBody = new THREE.Mesh(
  new THREE.SphereGeometry(0.21, 20, 16),
  new THREE.MeshStandardMaterial({ color: 0xf4f5f8, roughness: 0.35 })
);
mBody.scale.set(0.95, 0.52, 1.35);
mBody.position.y = 0.05;
mouseGroup.add(mBody);
const mWheel = new THREE.Mesh(
  new THREE.CylinderGeometry(0.04, 0.04, 0.035, 14),
  new THREE.MeshStandardMaterial({ color: 0x1c2028 })
);
mWheel.rotation.z = Math.PI * 0.5;
mWheel.position.set(0, 0.135, -0.09);
mouseGroup.add(mWheel);
deskGroup.add(mouseGroup);

// 3D Tablet + Preview frame
const tabletGroup = new THREE.Group();
const tabMesh = new THREE.Mesh(
  new THREE.BoxGeometry(1.48, 0.07, 0.90),
  new THREE.MeshStandardMaterial({ color: 0x181a22, roughness: 0.5 })
);
tabletGroup.add(tabMesh);
const tabPad = new THREE.Mesh(
  new THREE.BoxGeometry(1.14, 0.015, 0.70),
  new THREE.MeshStandardMaterial({ color: 0x0d0f14, roughness: 0.4 })
);
tabPad.position.set(0.10, 0.04, 0);
tabletGroup.add(tabPad);
deskGroup.add(tabletGroup);

const previewCanvas = document.createElement('canvas');
previewCanvas.width = 240;
previewCanvas.height = 150;
const previewTex = new THREE.CanvasTexture(previewCanvas);
const previewFrame = new THREE.Group();
previewFrame.position.set(-1.05, 0.72, -0.15);
previewFrame.rotation.y = 0.16;
previewFrame.add(new THREE.Mesh(
  new THREE.BoxGeometry(1.06, 0.66, 0.035),
  new THREE.MeshStandardMaterial({ color: 0x20242d })
));
const previewPlane = new THREE.Mesh(
  new THREE.PlaneGeometry(0.96, 0.56),
  new THREE.MeshBasicMaterial({ map: previewTex })
);
previewPlane.position.z = 0.02;
previewFrame.add(previewPlane);
scene.add(previewFrame);

function redrawTabletCanvas() {
  const ctx = previewCanvas.getContext('2d');
  ctx.fillStyle = '#14171f';
  ctx.fillRect(0, 0, 240, 150);
  ctx.strokeStyle = 'rgba(255,255,255,0.08)';
  ctx.lineWidth = 1;
  for (let x = 24; x < 240; x += 24) {
    ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, 150); ctx.stroke();
  }
  for (let y = 25; y < 150; y += 25) {
    ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(240, y); ctx.stroke();
  }
  if (state.trail.length > 1) {
    ctx.strokeStyle = '#ffbf47';
    ctx.lineWidth = 4;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.beginPath();
    state.trail.forEach((p, idx) => {
      const px = 14 + p.x * 212;
      const py = 14 + p.y * 122;
      if (idx === 0 || p.brk) ctx.moveTo(px, py);
      else ctx.lineTo(px, py);
    });
    ctx.stroke();
  }
  previewTex.needsUpdate = true;
}

// 3D Gamepad
const gamepadGroup = new THREE.Group();
gamepadGroup.position.set(0, 0.05, 0.14);
gamepadGroup.add(new THREE.Mesh(
  new THREE.BoxGeometry(0.96, 0.15, 0.48),
  new THREE.MeshStandardMaterial({ color: 0x222630, roughness: 0.45 })
));
[-1, 1].forEach((side) => {
  const grip = new THREE.Mesh(
    new THREE.CapsuleGeometry(0.12, 0.24, 8, 14),
    new THREE.MeshStandardMaterial({ color: 0x222630, roughness: 0.45 })
  );
  grip.position.set(side * 0.44, -0.02, 0.16);
  grip.rotation.set(Math.PI * 0.36, 0, side * 0.26);
  gamepadGroup.add(grip);
});
deskGroup.add(gamepadGroup);

// Floating 3D Keycaps & Hearts & Snow
const floatingKeys = [];
const keyTexCache = new Map();
function makeKeycapTexture(label) {
  if (keyTexCache.has(label)) return keyTexCache.get(label);
  const cv = document.createElement('canvas');
  cv.width = 96; cv.height = 96;
  const kctx = cv.getContext('2d');
  kctx.fillStyle = '#ffffff';
  kctx.fillRect(0, 0, 96, 96);
  kctx.fillStyle = '#15171c';
  kctx.font = 'bold 42px -apple-system, sans-serif';
  kctx.textAlign = 'center';
  kctx.textBaseline = 'middle';
  kctx.fillText(label, 48, 50);
  const t = new THREE.CanvasTexture(cv);
  t.colorSpace = THREE.SRGBColorSpace;
  keyTexCache.set(label, t);
  return t;
}

const heartsGroup = new THREE.Group();
scene.add(heartsGroup);
const activeHearts = [];

const snowGroup = new THREE.Group();
scene.add(snowGroup);
const snowFlakes = [];
for (let i = 0; i < 20; i++) {
  const f = new THREE.Mesh(
    new THREE.SphereGeometry(0.028, 8, 8),
    new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.85 })
  );
  f.position.set(((i * 53) % 100) / 22 - 2.2, ((i * 37) % 100) / 35 - 0.5, ((i * 19) % 10) / 5 - 1);
  snowGroup.add(f);
  snowFlakes.push(f);
}

// State Sync Functions
function applyCoatTo3DCat(coat) {
  const tex = makeCoatTextures(coat);
  matHead.map = tex;
  matHead.color.set('#ffffff');
  matHead.needsUpdate = true;
  matFur.color.set(coat.fur);
  matEarAccent.color.set(coat.pattern === 'pointed' ? coat.accent : coat.fur);
  matEarInner.color.set(coat.earInner);
  matPaw.color.set(coat.paw);
  matBelly.color.set(coat.belly);
  bellyMesh.visible = (coat.pattern === 'tuxedo');
  matMuzzle.color.set(coat.pattern === 'pointed' ? coat.accent : coat.pattern === 'tuxedo' ? coat.belly : coat.fur);
  matLid.color.set(coat.pattern === 'pointed' ? coat.accent : coat.fur);
  matIris.map = makeIrisTexture(coat.eye);
  matIris.color.set('#ffffff');
  matIris.emissive.set(coat.eye);
  matIris.emissiveIntensity = 0.18;
  matIris.needsUpdate = true;
  const darkCat = coat.id === 'black' || coat.id === 'paws' || coat.id === 'tuxedo' || coat.pattern === 'pointed';
  matMouth.color.set(darkCat ? '#f08fa4' : '#32262c');
  matHappyArc.color.set(darkCat ? '#ffe885' : '#241e22');
  matHappyArc.emissive.set(darkCat ? '#ffe885' : '#000000');
  matHappyArc.emissiveIntensity = darkCat ? 0.35 : 0;
  tailGeos.forEach((g) => {
    g.material = coat.pattern === 'pointed' ? matEarAccent : matFur;
  });
}

function syncDeskVisibility() {
  const kb = state.desk === 'keyboardMouse';
  kbGroup.visible = kb;
  mouseGroup.visible = kb;
  tabletGroup.visible = state.desk === 'tablet';
  previewFrame.visible = state.desk === 'tablet' && state.trail.length > 0;
  gamepadGroup.visible = state.desk === 'gamepad';
  if (armR.stylus) armR.stylus.visible = state.desk === 'tablet';
}

function syncAccessoryVisibility() {
  santaGroup.visible = state.santa;
  scarfGroup.visible = state.santa;
  lightsGroup.visible = state.lights;
  snowGroup.visible = state.lights;

  const showHp = state.headphones || state.walkman;
  hpGroup.visible = showHp;
  if (showHp) {
    hpBandMat.color.set(state.walkman ? 0xb8bec8 : 0x22252e);
    hpCupMat.color.set(state.walkman ? 0xf87224 : 0x2b2f3a);
    rgbL.visible = state.headphones;
    rgbR.visible = state.headphones;
  }
}

// Spawn key / pat
function spawnKey(label) {
  state.lastActivity = performance.now();
  state.leftPaw = 1.0;
  const norm = Math.min(Math.max(((label.charCodeAt(0) % 12) + 1) / 14, 0.1), 0.9);
  state.leftPawNorm = norm;
  playClick();
  if (state.passwordMode) return;

  const r = label.charCodeAt(0) % 4;
  const c = Math.min(12, Math.floor(norm * 13));
  state.activeKeys.push({ r, c, age: 0 });

  const mat = new THREE.MeshStandardMaterial({
    map: makeKeycapTexture(label),
    roughness: 0.35,
    transparent: true,
    opacity: 1,
  });
  const cube = new THREE.Mesh(new THREE.BoxGeometry(0.20, 0.075, 0.20), mat);
  cube.position.set(-0.92 + norm * 1.48, -0.38, 0.56);
  scene.add(cube);
  floatingKeys.push({ mesh: cube, age: 0, tilt: (Math.random() - 0.5) * 0.6 });
  if (floatingKeys.length > 10) {
    const old = floatingKeys.shift();
    scene.remove(old.mesh);
  }
}

function triggerPat() {
  state.lastActivity = performance.now();
  state.purrUntil = performance.now() + 2000;
  for (let i = 0; i < 3; i++) {
    const h = new THREE.Mesh(
      new THREE.OctahedronGeometry(0.08, 1),
      new THREE.MeshStandardMaterial({ color: 0xff5988, emissive: 0xd9265a, emissiveIntensity: 0.5, transparent: true })
    );
    h.scale.set(1.1, 1.2, 0.6);
    h.position.set((Math.random() - 0.5) * 0.8, 0.65 + Math.random() * 0.2, 0.45);
    heartsGroup.add(h);
    activeHearts.push({ mesh: h, age: 0 });
  }
}

// Orbit + Pat mouse interactions on 3D Canvas
let isDragging = false;
let movedDrag = false;
let dragLastX = 0;
let dragLastY = 0;

canvas.addEventListener('mousedown', (e) => {
  isDragging = true;
  movedDrag = false;
  dragLastX = e.clientX;
  dragLastY = e.clientY;
});

window.addEventListener('mouseup', () => {
  if (isDragging && !movedDrag) {
    triggerPat();
  }
  isDragging = false;
});

window.addEventListener('mousemove', (e) => {
  const rect = canvas.getBoundingClientRect();
  if (isDragging) {
    const dx = e.clientX - dragLastX;
    const dy = e.clientY - dragLastY;
    if (Math.abs(dx) > 2 || Math.abs(dy) > 2) movedDrag = true;
    dragLastX = e.clientX;
    dragLastY = e.clientY;
    state.orbitYaw += dx * 0.011;
    state.orbitPitch = Math.max(-0.45, Math.min(0.65, state.orbitPitch + dy * 0.008));
    return;
  }

  const cx = rect.left + rect.width * 0.5;
  const cy = rect.top + rect.height * 0.38;
  state.targetEyeX = Math.max(-1, Math.min(1, (e.clientX - cx) / 260));
  state.targetEyeY = Math.max(-1, Math.min(1, (e.clientY - cy) / 200));

  if (state.desk === 'tablet' && e.target === canvas) {
    const lx = Math.max(0.08, Math.min(0.92, (e.clientX - rect.left) / rect.width));
    const ly = Math.max(0.08, Math.min(0.92, (e.clientY - rect.top) / rect.height));
    state.trail.push({ x: lx, y: ly, brk: state.trail.length === 0 });
    if (state.trail.length > 70) state.trail.shift();
    previewFrame.visible = true;
    redrawTabletCanvas();
  }
});

window.addEventListener('mousedown', () => {
  state.lastActivity = performance.now();
  state.rightPaw = 1.0;
});

window.addEventListener('keydown', (e) => {
  if (e.metaKey || e.ctrlKey || e.altKey) return;
  const key = e.key === ' ' ? '␣' : e.key.length === 1 ? e.key.toUpperCase() : '⇧';
  spawnKey(key);
});

// UI Buttons
document.getElementById('btnTypeBurst').addEventListener('click', () => {
  ['D', 'E', 'S', 'K', 'P', 'A', 'W'].forEach((ch, i) => {
    setTimeout(() => spawnKey(ch), i * 85);
  });
});

document.getElementById('btnPat').addEventListener('click', triggerPat);

const btnResetView = document.getElementById('btnResetView');
if (btnResetView) {
  btnResetView.addEventListener('click', () => {
    state.orbitYaw = 0.16;
    state.orbitPitch = 0.08;
  });
}

const btnPass = document.getElementById('btnPassword');
btnPass.addEventListener('click', () => {
  state.passwordMode = !state.passwordMode;
  btnPass.classList.toggle('active', state.passwordMode);
});

const btnChroma = document.getElementById('btnChroma');
btnChroma.addEventListener('click', () => {
  state.chroma = !state.chroma;
  btnChroma.classList.toggle('active', state.chroma);
  document.getElementById('simStage').classList.toggle('chroma', state.chroma);
});

const btnSound = document.getElementById('btnSound');
btnSound.classList.add('active');
btnSound.addEventListener('click', () => {
  state.sound = !state.sound;
  btnSound.classList.toggle('active', state.sound);
  btnSound.textContent = state.sound ? '🔊 Звук: Вкл' : '🔇 Звук: Выкл';
});

// Initialize default visual state
applyCoatTo3DCat(state.coat);
syncDeskVisibility();
syncAccessoryVisibility();

// 60fps 3D Animation Loop
let lastT = performance.now();
function animate(now) {
  const dt = Math.min(0.05, (now - lastT) / 1000);
  lastT = now;

  state.eyeX += (state.targetEyeX - state.eyeX) * Math.min(1, dt * 12);
  state.eyeY += (state.targetEyeY - state.eyeY) * Math.min(1, dt * 12);
  state.leftPaw = Math.max(0, state.leftPaw - dt * 6);
  state.rightPaw = Math.max(0, state.rightPaw - dt * 5.5);

  const idleSec = (now - state.lastActivity) / 1000;
  const purring = now < state.purrUntil;
  const napping = !purring && !state.passwordMode && idleSec > 18;

  if (moodLabel) {
    moodLabel.textContent = state.passwordMode
      ? '🔒 Защита паролей (глаза закрыты)'
      : purring
        ? '♥ Мурлычет (3D)'
        : state.leftPaw > 0.1
          ? '⌨️ Печатает в 3D'
          : napping
            ? '💤 Дремлет'
            : 'Режим: Ожидание (3D)';
  }

  // Camera orbit + gentle cursor parallax
  orbitPivot.rotation.y = -(state.orbitYaw + state.eyeX * 0.08);
  orbitPivot.rotation.x = -(state.orbitPitch - state.eyeY * 0.04);

  // Breathing, Squash & Stretch & Head Motion
  const breathe = Math.sin(now / 450);
  const tapImp = Math.max(state.leftPaw, state.rightPaw);
  const squash = tapImp * 0.045 + (purring ? Math.sin(now / 120) * 0.025 : 0);
  catRoot.scale.set(1 + squash, 1 - squash, 1 + squash);
  torsoMesh.scale.set(1 + breathe * 0.018, 1 - breathe * 0.018, 1 + breathe * 0.018);
  torsoPivot.rotation.z = state.leftPaw > 0.05 ? (state.leftPawNorm - 0.5) * 0.09 : 0;
  neckPivot.rotation.set(
    (napping ? 0.18 : 0.04) + state.eyeY * 0.10,
    state.eyeX * 0.16,
    (purring ? 0.08 : state.eyeX * 0.04) + tapImp * -0.04
  );

  // Ear twitch
  const twitch = purring ? Math.sin(now / 90) * 0.10 : Math.sin(now / 900) * 0.025 + tapImp * 0.04;
  earL.rotation.z = 0.32 + twitch;
  earR.rotation.z = -0.32 - twitch;

  // Tail S-wave
  const tailAmp = purring ? 0.22 : 0.11;
  tailSegments.forEach((seg) => {
    const phase = now / 380;
    const yaw = 0.16 + Math.sin(phase) * tailAmp * 0.85;
    const pitch = 0.08 + Math.cos(phase * 0.8) * tailAmp * 0.45;
    seg.rotation.set(pitch, yaw, Math.sin(phase * 0.9) * tailAmp);
  });

  // Eyes & eyelids
  const ex = state.passwordMode ? 0 : state.eyeX * 0.040;
  const ey = state.passwordMode ? 0 : -state.eyeY * 0.030;
  const closed = state.passwordMode || napping || purring;
  [eyeL, eyeR].forEach((eye) => {
    eye.pupilGroup.position.set(ex, ey, 0);
    eye.lid.visible = closed;
    eye.rim.visible = !closed;
    eye.happyArc.visible = purring && !state.passwordMode;
  });

  // Arms IK
  if (state.desk === 'gamepad') {
    armL.shoulder.rotation.set(-0.78 + state.leftPaw * 0.12, 0.18, 0.08);
    armR.shoulder.rotation.set(-0.78 + state.rightPaw * 0.12, -0.18, -0.08);
  } else if (state.desk === 'tablet') {
    armL.shoulder.rotation.set(-0.82 + state.leftPaw * 0.16, 0.14, 0.05);
    armR.shoulder.rotation.set(-0.84 + state.eyeY * 0.14 + state.rightPaw * 0.14, state.eyeX * 0.34, -0.05);
  } else {
    armL.shoulder.rotation.set(-0.86 + state.leftPaw * 0.22, (state.leftPawNorm - 0.5) * 0.70, 0.05);
    armR.shoulder.rotation.set(-0.84 + state.rightPaw * 0.20, 0.60, -0.06);
  }

  // Keyboard active keys & RGB headphones
  state.activeKeys.forEach((k) => { k.age += dt; });
  state.activeKeys = state.activeKeys.filter((k) => k.age < 0.24);
  keyMeshes.forEach((row, rIdx) => {
    row.forEach((m, cIdx) => {
      const lit = state.activeKeys.some((k) => k.r === rIdx && Math.abs(k.c - cIdx) < 1.2);
      m.position.y = lit ? 0.044 : 0.072;
      m.material.color.setHex(lit ? 0xf5a623 : m.userData.baseColor);
      m.material.emissive.setHex(lit ? 0xf5a623 : 0x000000);
      m.material.emissiveIntensity = lit ? 0.55 : 0;
    });
  });

  if (state.headphones) {
    const hue = (now / 2600) % 1;
    hpRgbMat.color.setHSL(hue, 0.95, 0.6);
    hpRgbMat.emissive.setHSL(hue, 0.95, 0.55);
  }

  if (state.lights) {
    bulbs.forEach((b, i) => {
      b.material.emissiveIntensity = 0.45 + 0.55 * Math.sin(now / 220 + i);
    });
    snowFlakes.forEach((f, i) => {
      f.position.y -= dt * (0.45 + (i % 3) * 0.15);
      f.position.x += Math.sin(now / 450 + i) * 0.002;
      if (f.position.y < -1.1) f.position.y = 1.6;
    });
  }

  // Floating 3D Keycaps
  for (let i = floatingKeys.length - 1; i >= 0; i--) {
    const fk = floatingKeys[i];
    fk.age += dt;
    const p = fk.age / 0.78;
    fk.mesh.position.y += dt * 1.35;
    fk.mesh.rotation.x += dt * 1.2;
    fk.mesh.rotation.z = fk.tilt;
    fk.mesh.material.opacity = Math.max(0, 1 - p);
    if (p >= 1) {
      scene.remove(fk.mesh);
      floatingKeys.splice(i, 1);
    }
  }

  // Hearts
  for (let i = activeHearts.length - 1; i >= 0; i--) {
    const h = activeHearts[i];
    h.age += dt;
    h.mesh.position.y += dt * 0.75;
    h.mesh.rotation.y += dt * 3.0;
    h.mesh.material.opacity = Math.max(0, 1 - h.age / 1.2);
    if (h.age >= 1.2) {
      heartsGroup.remove(h.mesh);
      activeHearts.splice(i, 1);
    }
  }

  renderer.render(scene, camera);
  requestAnimationFrame(animate);
}

requestAnimationFrame(animate);
