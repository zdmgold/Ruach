// Chariot, war chariot and cart models, in metres. +Y up, nose toward +Z, the
// axle height equals the wheel radius, so the vehicle sits on y = 0.
import * as THREE from 'three';

const C = {
  woodDark: '#5b3a1c', wood: '#8e6335', plank: '#b98a52', gold: '#d4a017',
  iron: '#4a4c52', steel: '#b9bcc4', rope: '#c9b27c', sack: '#d9c7a0',
};
const mats = new Map();
function mat(hex, extra) {
  const k = hex + (extra ? JSON.stringify(extra) : '');
  if (!mats.has(k)) mats.set(k, new THREE.MeshStandardMaterial({ color: hex, roughness: 0.8, metalness: 0, ...extra }));
  return mats.get(k);
}
const M = (g, m, p = [0, 0, 0], r = [0, 0, 0], s = [1, 1, 1]) => {
  const o = new THREE.Mesh(g, m); o.position.set(...p); o.rotation.set(...r); o.scale.set(...s); return o;
};
const box = (x, y, z) => new THREE.BoxGeometry(x, y, z);
const cyl = (r, h, n = 16, r2 = r) => new THREE.CylinderGeometry(r2, r, h, n);

// A bar between two points.
function beam(a, b, r, m, n = 10) {
  const A = new THREE.Vector3(...a), B = new THREE.Vector3(...b);
  const len = A.distanceTo(B), o = M(cyl(r, len, n), m);
  o.position.copy(A).add(B).multiplyScalar(0.5);
  o.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), B.clone().sub(A).normalize());
  return o;
}

// Wheel with its axle along X, centre at the origin.
function wheel(R, w, spokes, spokeT, tyreHex) {
  const g = new THREE.Group(), tyre = mat(tyreHex), wood = mat(C.wood);
  const ring = new THREE.Shape(); ring.absarc(0, 0, R, 0, Math.PI * 2);
  const hole = new THREE.Path(); hole.absarc(0, 0, R - 0.07, 0, Math.PI * 2, true); ring.holes.push(hole);
  const rim = new THREE.Mesh(new THREE.ExtrudeGeometry(ring, { depth: w, bevelEnabled: false, curveSegments: 24 }), tyre);
  rim.position.z = -w / 2; g.add(rim);
  for (let i = 0; i < spokes; i++) {
    const a = (i / spokes) * Math.PI;
    g.add(M(box(spokeT, R * 2 - 0.1, spokeT * 1.1), wood, [0, 0, 0], [0, 0, a]));
  }
  g.add(M(cyl(R * 0.2, w + 0.1, 14), mat(C.woodDark), [0, 0, 0], [Math.PI / 2, 0, 0]));
  g.add(M(cyl(R * 0.1, w + 0.16, 10), mat(C.gold), [0, 0, 0], [Math.PI / 2, 0, 0]));
  const holder = new THREE.Group(); holder.add(g); holder.rotation.y = Math.PI / 2; return holder;
}
function wheelsAt(root, R, w, spokes, spokeT, x, z, tyreHex) {
  for (const s of [-1, 1]) { const q = wheel(R, w, spokes, spokeT, tyreHex); q.position.set(s * x, R, z); root.add(q); }
}
function yoke(root, z, y, half, balls = true) {
  root.add(M(cyl(0.032, half * 2, 8), mat(C.woodDark), [0, y, z], [0, 0, Math.PI / 2]));
  if (balls) for (const s of [-1, 1]) root.add(M(new THREE.SphereGeometry(0.06, 10, 8), mat(C.gold), [s * half, y, z]));
}

// Light chariot: small, low and pointed, with big thin wheels. One horse.
export function light(body) {
  const g = new THREE.Group(), B = mat(body, { side: THREE.DoubleSide });
  wheelsAt(g, 0.52, 0.06, 10, 0.03, 0.56, -0.4, C.woodDark);
  g.add(M(cyl(0.03, 1.12, 8), mat(C.iron), [0, 0.52, -0.4], [0, 0, Math.PI / 2]));
  g.add(M(box(0.84, 0.05, 1.1), mat(C.plank), [0, 0.46, -0.4]));
  // front guard: a half-round shell
  g.add(M(new THREE.CylinderGeometry(0.42, 0.42, 0.4, 20, 1, true, -Math.PI / 2, Math.PI), B, [0, 0.69, -0.55]));
  g.add(M(new THREE.TorusGeometry(0.42, 0.022, 6, 20, Math.PI), mat(C.gold), [0, 0.89, -0.55], [Math.PI / 2, 0, -Math.PI / 2]));
  // a pointed prow ahead of the guard, pole to the yoke
  g.add(M(new THREE.ConeGeometry(0.17, 0.62, 4), B, [0, 0.5, 0.05], [Math.PI / 2, Math.PI / 4, 0], [1, 1, 0.6]));
  g.add(beam([0, 0.52, 0.2], [0, 1.0, 0.82], 0.03, mat(C.woodDark)));
  yoke(g, 0.82, 1.03, 0.36);
  // swept tail fins
  for (const s of [-1, 1]) g.add(M(box(0.03, 0.26, 0.5), B, [s * 0.4, 0.68, -0.95], [0.5, 0, 0]));
  g.scale.setScalar(1.3);
  return g;
}

// War chariot: wide, armoured, scythes on the hubs. Two horses.
export function heavy(body) {
  const g = new THREE.Group(), B = mat(body, { side: THREE.DoubleSide });
  wheelsAt(g, 0.58, 0.15, 8, 0.07, 0.92, -0.45, C.iron);
  g.add(M(cyl(0.05, 1.9, 8), mat(C.iron), [0, 0.58, -0.45], [0, 0, Math.PI / 2]));
  for (const s of [-1, 1]) {
    g.add(M(new THREE.ConeGeometry(0.1, 0.78, 4), mat(C.steel, { metalness: 0.5, roughness: 0.4 }), [s * 1.42, 0.58, -0.45], [0, 0, -s * Math.PI / 2], [1, 1, 0.35]));
  }
  g.add(M(box(1.5, 0.09, 1.7), mat(C.plank), [0, 0.52, -0.4]));
  // armoured side walls, tall at the front, lower at the back
  const sh = new THREE.Shape(); sh.moveTo(-1.25, 0); sh.lineTo(0.45, 0); sh.lineTo(0.45, 0.85); sh.lineTo(-0.1, 0.85); sh.lineTo(-1.25, 0.38); sh.closePath();
  for (const s of [-1, 1]) {
    const w = new THREE.Mesh(new THREE.ExtrudeGeometry(sh, { depth: 0.08, bevelEnabled: false }), B);
    w.rotation.y = -Math.PI / 2; w.position.set(s * 0.75 + (s < 0 ? 0.04 : 0.04), 0.56, 0); g.add(w);
    // dark wood rail and gold studs along the top
    g.add(beam([s * 0.75, 1.41, -0.1], [s * 0.75, 1.41, 0.45], 0.035, mat(C.woodDark)));
    for (let i = 0; i < 4; i++) g.add(M(new THREE.SphereGeometry(0.04, 8, 6), mat(C.gold), [s * 0.79, 1.3, 0.38 - i * 0.16]));
  }
  g.add(M(box(1.58, 0.85, 0.09), B, [0, 0.99, 0.42]));
  g.add(M(box(1.62, 0.07, 0.12), mat(C.woodDark), [0, 1.44, 0.42]));
  g.add(M(cyl(0.26, 0.05, 20), mat(C.gold), [0, 1.0, 0.5], [Math.PI / 2, 0, 0]));
  g.add(M(new THREE.SphereGeometry(0.09, 10, 8), mat(C.steel, { metalness: 0.5 }), [0, 1.0, 0.54]));
  // spears leaning at the back
  for (const s of [-1, 1]) {
    g.add(beam([s * 0.5, 0.7, -1.2], [s * 0.42, 2.05, -0.95], 0.02, mat(C.woodDark)));
    g.add(M(new THREE.ConeGeometry(0.045, 0.22, 6), mat(C.steel, { metalness: 0.5 }), [s * 0.42, 2.14, -0.93], [0.2, 0, 0]));
  }
  g.add(beam([0, 0.56, 0.45], [0, 0.95, 1.1], 0.06, mat(C.woodDark)));
  yoke(g, 1.1, 1.0, 0.95);
  return g;
}

// Cart: four wheels, a plank bed with a load of barrels and sacks, a driver's
// bench. One horse (drawn smaller).
export function cart(body) {
  const g = new THREE.Group(), B = mat(body);
  wheelsAt(g, 0.44, 0.09, 8, 0.045, 0.76, -0.8, C.iron);
  wheelsAt(g, 0.34, 0.08, 8, 0.04, 0.72, 0.4, C.iron);
  g.add(M(cyl(0.035, 1.5, 8), mat(C.iron), [0, 0.44, -0.8], [0, 0, Math.PI / 2]));
  g.add(M(cyl(0.035, 1.44, 8), mat(C.iron), [0, 0.34, 0.4], [0, 0, Math.PI / 2]));
  for (const s of [-1, 1]) g.add(M(box(0.09, 0.1, 2.3), mat(C.woodDark), [s * 0.55, 0.66, -0.3]));
  g.add(M(box(1.4, 0.07, 2.0), mat(C.plank), [0, 0.74, -0.4]));
  for (const s of [-1, 1]) g.add(M(box(0.06, 0.3, 1.9), B, [s * 0.7, 0.93, -0.4]));
  g.add(M(box(1.46, 0.3, 0.06), B, [0, 0.93, -1.4]));
  for (const [x, z] of [[-0.7, -1.4], [0.7, -1.4], [-0.7, 0.55], [0.7, 0.55], [-0.7, -0.4], [0.7, -0.4]]) g.add(M(box(0.08, 0.5, 0.08), mat(C.woodDark), [x, 1.0, z]));
  // the load: barrels with bands, sacks, a crate
  const bar = new THREE.Group();
  bar.add(M(cyl(0.22, 0.46, 14), mat(C.wood), [0, 0, 0], [0, 0, 0], [1.1, 1, 1.1]));
  for (const y of [-0.14, 0.14]) bar.add(M(cyl(0.245, 0.04, 14), mat(C.iron), [0, y, 0]));
  for (const [x, z] of [[-0.34, -1.05], [0.34, -1.05], [0, -0.62]]) { const b = bar.clone(); b.position.set(x, 1.2, z); g.add(b); }
  g.add(M(new THREE.SphereGeometry(0.3, 12, 8), mat(C.sack), [-0.32, 1.0, -0.2], [0, 0.4, 0], [1, 0.7, 0.8]));
  g.add(M(new THREE.SphereGeometry(0.27, 12, 8), mat(C.rope), [0.34, 0.98, -0.18], [0, -0.5, 0], [1, 0.7, 0.8]));
  g.add(M(box(0.46, 0.34, 0.46), mat(C.plank), [0, 1.18, 0.0]));
  // driver's bench
  g.add(M(box(1.0, 0.06, 0.3), mat(C.plank), [0, 1.2, 0.5]));
  g.add(M(box(1.0, 0.3, 0.05), mat(C.plank), [0, 1.38, 0.35]));
  for (const s of [-1, 1]) g.add(M(box(0.06, 0.46, 0.06), mat(C.woodDark), [s * 0.45, 0.96, 0.5]));
  g.add(beam([0, 0.42, 0.5], [0, 0.95, 1.1], 0.045, mat(C.woodDark)));
  yoke(g, 1.1, 0.98, 0.34);
  return g;
}

export const BUILD = { light, heavy, cart };
