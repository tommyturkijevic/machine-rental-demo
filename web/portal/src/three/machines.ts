// Nordvik's machines, built from simple shapes in code: no downloaded models. Each kind has joints that `move` animates.
import * as THREE from "three";
import { RoundedBoxGeometry } from "three/addons/geometries/RoundedBoxGeometry.js";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";

export type Kind = "excavator" | "dumper" | "scissor" | "boom" | "plate" | "roller" | "generator" | "lighttower" | "scaffold" | "breaker" | "coredrill" | "saw" | "heater";
export type State = "clean" | "dirty" | "damaged";
export type Machine = { group: THREE.Group; move: (t: number) => void; hotspot?: THREE.Object3D };
type V = [number, number, number];

const std = (color: number, roughness = 0.45, metalness = 0.15, extra: Partial<THREE.MeshStandardMaterialParameters> = {}) => new THREE.MeshStandardMaterial({ color, roughness, metalness, ...extra });
export const MAT = {
  amber: std(0xf2a900, 0.34, 0.12), amberDark: std(0xc98700, 0.5, 0.15), navy: std(0x14385a, 0.4, 0.3), steel: std(0x9aa7b3, 0.32, 0.85), dark: std(0x20262d, 0.6, 0.4), rubber: std(0x15181c, 0.92, 0),
  chrome: std(0xe9eef2, 0.12, 1), glass: std(0x9fd3e6, 0.06, 0.4, { transparent: true, opacity: 0.42 }), white: std(0xf3f6f8, 0.5, 0.05), teal: std(0x0e7c86, 0.4, 0.2), red: std(0xc0392b, 0.5, 0.1), mud: std(0x5a4128, 1, 0), wood: std(0xb98a55, 0.85, 0),
  lamp: std(0xfff3cf, 0.3, 0, { emissive: 0xffe2a0, emissiveIntensity: 2.2 }), beacon: std(0xff9d00, 0.3, 0, { emissive: 0xff8a00, emissiveIntensity: 1.6 }),
};
type M = keyof typeof MAT;

let decal: THREE.MeshStandardMaterial | undefined;
function nameplate() {
  if (decal) return decal;
  const c = document.createElement("canvas"); c.width = 512; c.height = 128; const g = c.getContext("2d")!;
  g.fillStyle = "#0F2A43"; g.fillRect(0, 0, 512, 128); g.fillStyle = "#fff"; g.font = "800 84px 'Barlow Condensed', 'Arial Narrow', sans-serif"; g.textBaseline = "middle"; g.fillText("NORDVIK", 34, 68, 370); g.fillStyle = "#F2A900"; g.beginPath(); g.arc(448, 66, 24, 0, 7); g.fill();
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4;
  return (decal = new THREE.MeshStandardMaterial({ map: t, roughness: 0.5 }));
}

const mesh = (g: THREE.BufferGeometry, m: M | THREE.Material, p: V = [0, 0, 0], r: V = [0, 0, 0]) => { const o = new THREE.Mesh(g, typeof m === "string" ? MAT[m] : m); o.position.set(...p); o.rotation.set(...r); o.castShadow = o.receiveShadow = true; return o; };
const box = (w: number, h: number, d: number, m: M, p: V, r: V = [0, 0, 0], bevel = 0.04) => mesh(new RoundedBoxGeometry(w, h, d, 2, Math.min(bevel, w / 2.01, h / 2.01, d / 2.01)), m, p, r);
const cyl = (r: number, h: number, m: M, p: V, rot: V = [0, 0, 0], r2 = r, n = 24) => mesh(new THREE.CylinderGeometry(r2, r, h, n), m, p, rot);
const plate = (w: number, h: number, p: V, r: V = [0, 0, 0]) => mesh(new THREE.PlaneGeometry(w, h), nameplate(), p, r);
const joint = (p: V, ...kids: THREE.Object3D[]) => { const g = new THREE.Group(); g.position.set(...p); if (kids.length) g.add(...kids); return g; };
/** A round or square bar from a to b. */
const bar = (a: V, b: V, r: number, m: M, square = false) => {
  const A = new THREE.Vector3(...a), B = new THREE.Vector3(...b), len = A.distanceTo(B); const o = mesh(square ? new THREE.BoxGeometry(r * 2, len, r * 2) : new THREE.CylinderGeometry(r, r, len, 12), m);
  o.position.copy(A).add(B).multiplyScalar(0.5); o.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), B.sub(A).normalize()); return o;
};
const extrude = (pts: [number, number][], depth: number, m: M, p: V = [0, 0, 0], bevel = 0.025) => {
  const s = new THREE.Shape(pts.map(([x, y]) => new THREE.Vector2(x, y))); const g = new THREE.ExtrudeGeometry(s, { depth, bevelEnabled: bevel > 0, bevelSize: bevel, bevelThickness: bevel, bevelSegments: 2, curveSegments: 10 }); g.translate(0, 0, -depth / 2); return mesh(g, m, p);
};
const wheel = (r: number, w: number, p: V) => { const g = joint(p, cyl(r, w, "rubber", [0, 0, 0], [Math.PI / 2, 0, 0], r, 28), cyl(r * 0.56, w + 0.02, "amber", [0, 0, 0], [Math.PI / 2, 0, 0]), cyl(r * 0.2, w + 0.06, "dark", [0, 0, 0], [Math.PI / 2, 0, 0])); for (let i = 0; i < 14; i++) { const a = (i / 14) * Math.PI * 2; g.add(box(0.05, r * 0.3, w + 0.02, "rubber", [Math.cos(a) * r * 0.93, Math.sin(a) * r * 0.93, 0], [0, 0, a + Math.PI / 2], 0.01)); } return g; };
/** A crawler track, seen from the side a stadium shape, with plates and rollers. */
const track = (len: number, h: number, w: number, p: V) => {
  const g = joint(p), r = h / 2, s = new THREE.Shape(); s.absarc(len / 2 - r, r, r, -Math.PI / 2, Math.PI / 2, false); s.absarc(-len / 2 + r, r, r, Math.PI / 2, (Math.PI * 3) / 2, false);
  const e = new THREE.ExtrudeGeometry(s, { depth: w, bevelEnabled: true, bevelSize: 0.02, bevelThickness: 0.02, bevelSegments: 1, curveSegments: 14 }); e.translate(0, 0, -w / 2); g.add(mesh(e, "rubber"));
  const flat = len - h, n = Math.round(len * 7), total = 2 * flat + Math.PI * h;
  for (let i = 0; i < n * 2; i++) { let d = (i / (n * 2)) * total, x, y, a; if (d < flat) [x, y, a] = [-flat / 2 + d, h, 0]; else if ((d -= flat) < Math.PI * r) { const q = Math.PI / 2 - d / r; [x, y, a] = [flat / 2 + Math.cos(q) * r, r + Math.sin(q) * r, q - Math.PI / 2]; } else if ((d -= Math.PI * r) < flat) [x, y, a] = [flat / 2 - d, 0, 0]; else { d -= flat; const q = -Math.PI / 2 - d / r; [x, y, a] = [-flat / 2 + Math.cos(q) * r, r + Math.sin(q) * r, q - Math.PI / 2]; } g.add(box(0.07, 0.05, w + 0.03, "dark", [x, y, 0], [0, 0, a], 0.01)); }
  for (const x of [-flat / 2, flat / 2]) g.add(cyl(r * 0.66, w + 0.08, "amberDark", [x, r, 0], [Math.PI / 2, 0, 0]), cyl(r * 0.24, w + 0.12, "steel", [x, r, 0], [Math.PI / 2, 0, 0])); for (let i = 0; i < 3; i++) g.add(cyl(r * 0.3, w + 0.08, "steel", [-flat / 3 + (i * flat) / 3, r * 0.42, 0], [Math.PI / 2, 0, 0]));
  return g;
};
const rail = (w: number, d: number, y: number, h: number, m: M, r = 0.022) => { const g = new THREE.Group(), x = w / 2, z = d / 2; for (const [a, b] of [[-x, -z], [x, -z], [x, z], [-x, z], [0, -z], [0, z]]) g.add(bar([a, y, b], [a, y + h, b], r, m)); for (const k of [h, h * 0.52]) g.add(bar([-x, y + k, -z], [x, y + k, -z], r, m), bar([x, y + k, -z], [x, y + k, z], r, m), bar([x, y + k, z], [-x, y + k, z], r, m), bar([-x, y + k, z], [-x, y + k, -z], r, m)); return g; };
const beaconAt = (p: V) => joint(p, cyl(0.06, 0.05, "dark", [0, 0, 0]), cyl(0.05, 0.09, "beacon", [0, 0.07, 0], [0, 0, 0], 0.035));
const still = () => {};
const wave = (t: number, speed: number, a: number, b: number, off = 0) => a + (b - a) * (0.5 - 0.5 * Math.cos(t * speed + off));

const BUILD: Record<Kind, (s: State) => Machine> = {
  excavator(state) {
    const g = new THREE.Group(); g.add(track(2.5, 0.62, 0.42, [0, 0, 0.72]), track(2.5, 0.62, 0.42, [0, 0, -0.72]), box(1.3, 0.22, 1.1, "dark", [0, 0.45, 0]));
    g.add(box(0.5, 0.1, 1.86, "amber", [-1.46, 0.3, 0], [0, 0, 0.12]), box(0.07, 0.42, 1.86, "steel", [-1.72, 0.26, 0], [0, 0, -0.16])); for (const z of [-0.4, 0.4]) g.add(bar([-0.7, 0.42, z], [-1.62, 0.3, z], 0.05, "amber", true));
    const house = joint([0, 0.66, 0], cyl(0.5, 0.12, "dark", [0, 0, 0]));
    house.add(box(1.5, 0.62, 1.56, "amber", [-0.32, 0.4, 0], [0, 0, 0], 0.14), box(0.46, 0.74, 1.6, "navy", [-1.02, 0.44, 0], [0, 0, 0], 0.18), box(1.0, 0.05, 0.62, "dark", [-0.5, 0.74, -0.42]), cyl(0.05, 0.34, "steel", [-0.72, 0.9, -0.52]));
    for (let i = 0; i < 5; i++) house.add(box(0.05, 0.3, 0.02, "dark", [-0.74 + i * 0.1, 0.44, -0.79], [0, 0, 0], 0.005)); house.add(plate(0.78, 0.2, [-0.34, 0.5, 0.786]), plate(0.78, 0.2, [-0.22, 0.24, -0.786], [0, Math.PI, 0]));
    const cz = 0.36; house.add(box(0.98, 0.1, 0.8, "navy", [0.02, 1.78, cz], [0, 0, 0], 0.05), box(0.9, 0.95, 0.7, "glass", [0.02, 1.25, cz], [0, 0, 0], 0.05)); for (const [x, z] of [[-0.44, 0.02], [0.48, 0.02], [-0.44, 0.7], [0.48, 0.7]]) house.add(bar([x, 0.72, z], [x, 1.76, z], 0.034, "navy", true)); house.add(box(0.34, 0.5, 0.36, "dark", [-0.14, 0.98, cz], [0, 0, 0], 0.08), box(0.06, 0.05, 0.2, "lamp", [0.52, 1.7, cz]), beaconAt([-0.2, 1.84, cz]));
    const boom = joint([0.42, 0.46, -0.2]), stick = joint([2.02, 0.98, 0]), bucket = joint([1.42, 0, 0]);
    boom.add(extrude([[-0.12, -0.12], [0.2, -0.16], [0.95, 0.72], [2.06, 0.86], [2.1, 1.06], [0.86, 1.08], [-0.1, 0.16]], 0.2, "amber"), cyl(0.09, 0.3, "steel", [2.02, 0.98, 0], [Math.PI / 2, 0, 0]), bar([0.24, -0.26, 0.17], [0.88, 0.5, 0.17], 0.05, "dark"), bar([0.7, 0.3, 0.17], [1.02, 0.76, 0.17], 0.028, "chrome"), bar([0.24, -0.26, -0.17], [0.88, 0.5, -0.17], 0.05, "dark"), bar([0.7, 0.3, -0.17], [1.02, 0.76, -0.17], 0.028, "chrome"), bar([0.9, 1.2, 0], [1.6, 1.36, 0], 0.055, "dark"), bar([1.55, 1.35, 0], [2.0, 1.3, 0], 0.03, "chrome"));
    boom.add(plate(0.6, 0.15, [1.45, 0.91, 0.128], [0, 0, 0.12]));
    stick.add(extrude([[-0.34, 0.12], [-0.3, 0.32], [0.1, 0.16], [1.44, 0.07], [1.44, -0.07], [0.1, -0.14]], 0.17, "amber"), bar([0.1, 0.24, 0], [0.75, 0.2, 0], 0.045, "dark"), bar([0.7, 0.2, 0], [1.18, 0.16, 0], 0.024, "chrome"), bar([1.18, 0.16, 0], [1.36, 0.14, 0], 0.03, "steel"));
    bucket.add(extrude([[-0.1, 0.12], [0.1, 0.12], [0.2, -0.12], [0.12, -0.46], [-0.16, -0.6], [-0.44, -0.52], [-0.5, -0.4], [-0.2, -0.44], [0, -0.32], [0.04, -0.12]], 0.56, "dark")); for (const z of [-0.33, 0.33]) bucket.add(extrude([[-0.08, 0.02], [0.14, 0.02], [0.17, -0.2], [0.1, -0.46], [-0.16, -0.56], [-0.46, -0.48]], 0.03, "steel", [0, 0, z], 0));
    const edge = joint([-0.5, -0.46, 0], box(0.09, 0.045, 0.62, "steel", [0, 0, 0], [0, 0, 0.2], 0.01)); for (let i = 0; i < 5; i++) if (!(state === "damaged" && i === 3)) edge.add(box(0.16, 0.05, 0.06, "steel", [-0.09, 0.01, -0.24 + i * 0.12], [0, 0, 0.16], 0.012)); if (state === "damaged") edge.add(box(0.12, 0.07, 0.15, "dark", [-0.015, 0.05, 0.12], [0.5, 0.35, 0.7], 0.02), box(0.1, 0.03, 0.09, "steel", [-0.06, 0.09, 0.15], [0.9, 0.2, 1.1], 0.01), box(0.02, 0.012, 0.2, "red", [0.04, 0.045, 0.12], [0, 0.5, 0.2], 0.003)); bucket.add(edge);
    stick.add(bucket); boom.add(stick); house.add(boom); g.add(house);
    const move = (t: number) => { house.rotation.y = wave(t, 0.35, -0.28, 0.5); boom.rotation.z = wave(t, 0.7, -0.08, -0.36); stick.rotation.z = wave(t, 0.7, -1.02, -1.5, 0.6); bucket.rotation.z = wave(t, 0.7, 0.25, -0.75, 1.1); };
    house.rotation.y = 0.12; boom.rotation.z = -0.16; stick.rotation.z = -1.26; bucket.rotation.z = -0.2; return { group: g, move, hotspot: edge };
  },
  dumper() {
    const g = new THREE.Group(), tub = joint([0.55, 0.78, 0], extrude([[-0.75, 0], [0.55, 0], [0.98, 0.62], [-0.9, 0.62]], 1.16, "amber"), box(1.75, 0.05, 1.2, "dark", [0.03, 0.635, 0]), plate(0.8, 0.2, [-0.05, 0.32, 0.612]), plate(0.8, 0.2, [-0.05, 0.32, -0.612], [0, Math.PI, 0]));
    for (const [x, z] of [[0.75, 0.62], [0.75, -0.62], [-0.8, 0.62], [-0.8, -0.62]]) g.add(wheel(0.4, 0.3, [x, 0.4, z])); g.add(box(2.1, 0.22, 0.7, "dark", [0, 0.55, 0]), box(0.95, 0.5, 0.95, "navy", [-0.95, 0.88, 0], [0, 0, 0], 0.12), box(0.4, 0.12, 0.42, "dark", [-0.72, 1.2, 0]), box(0.1, 0.42, 0.42, "dark", [-0.93, 1.42, 0]), bar([-0.36, 0.9, 0], [-0.46, 1.38, 0], 0.03, "steel"), mesh(new THREE.TorusGeometry(0.15, 0.022, 10, 24), "dark", [-0.47, 1.4, 0], [0, Math.PI / 2, 0]));
    for (const z of [-0.44, 0.44]) g.add(bar([-1.25, 1.1, z], [-1.25, 2.1, z], 0.04, "navy")); g.add(bar([-1.25, 2.1, -0.44], [-1.25, 2.1, 0.44], 0.04, "navy"), beaconAt([-1.25, 2.13, 0]), box(0.05, 0.1, 0.16, "lamp", [-1.44, 0.95, 0.3]), tub);
    return { group: g, move: (t) => { tub.rotation.z = -Math.max(0, wave(t, 0.8, -0.5, 0.75)); } };
  },
  scissor() {
    const g = new THREE.Group(); for (const [x, z] of [[0.8, 0.46], [0.8, -0.46], [-0.8, 0.46], [-0.8, -0.46]]) g.add(wheel(0.2, 0.14, [x, 0.2, z])); g.add(box(2.2, 0.36, 0.86, "amber", [0, 0.42, 0], [0, 0, 0], 0.06), box(1.0, 0.22, 0.9, "navy", [0.05, 0.4, 0]), plate(0.8, 0.18, [0.02, 0.41, 0.455]), plate(0.8, 0.18, [0.02, 0.41, -0.455], [0, Math.PI, 0]), beaconAt([1.0, 0.62, 0.3]));
    const N = 5, L = 1.9, arms: THREE.Object3D[] = [], pins: THREE.Object3D[] = []; for (let i = 0; i < N; i++) for (const z of [-0.32, 0.32]) for (const s of [1, -1]) { const a = joint([0, 0, z + s * 0.035], box(L, 0.1, 0.05, i % 2 ? "amber" : "steel", [0, 0, 0], [0, 0, 0], 0.015)); a.userData = { i, s }; arms.push(a); g.add(a); } for (let i = 0; i < N; i++) { const p = cyl(0.035, 0.8, "dark", [0, 0, 0], [Math.PI / 2, 0, 0]); p.userData = { i }; pins.push(p); g.add(p); }
    const top = joint([0, 0, 0], box(2.25, 0.09, 0.9, "steel", [0, 0, 0]), rail(2.2, 0.86, 0.04, 0.95, "amber"), box(0.24, 0.3, 0.12, "navy", [0.98, 0.72, 0.4]), plate(1.0, 0.24, [0, 0.3, 0.45]), plate(1.0, 0.24, [0, 0.3, -0.45], [0, Math.PI, 0])); g.add(top);
    const lift = (a: number) => { const step = L * Math.sin(a); arms.forEach((o) => { o.position.y = 0.66 + step * (o.userData.i + 0.5); o.rotation.z = a * o.userData.s; }); pins.forEach((o) => { o.position.y = 0.66 + step * (o.userData.i + 0.5); }); top.position.y = 0.72 + step * N; }; lift(0.24);
    return { group: g, move: (t) => lift(wave(t, 0.5, 0.1, 0.4)) };
  },
  boom() {
    const g = new THREE.Group(); for (const [x, z] of [[0.95, 0.78], [0.95, -0.78], [-0.95, 0.78], [-0.95, -0.78]]) g.add(wheel(0.42, 0.32, [x, 0.42, z])); g.add(box(2.5, 0.3, 0.95, "dark", [0, 0.56, 0]));
    const turret = joint([0, 0.78, 0], cyl(0.45, 0.12, "dark", [0, 0, 0]), box(1.9, 0.62, 0.42, "amber", [-0.25, 0.4, 0.46], [0, 0, 0], 0.12), box(1.9, 0.62, 0.42, "amber", [-0.25, 0.4, -0.46], [0, 0, 0], 0.12), box(0.5, 0.72, 1.36, "navy", [-1.3, 0.42, 0], [0, 0, 0], 0.16), plate(0.95, 0.24, [-0.2, 0.42, 0.675]), plate(0.95, 0.24, [-0.2, 0.42, -0.675], [0, Math.PI, 0]), beaconAt([-1.3, 0.8, 0.4]));
    const arm = joint([-0.95, 0.72, 0], box(2.9, 0.26, 0.24, "amber", [1.4, 0, 0]), plate(0.8, 0.18, [1.3, 0, 0.128])), tele = joint([1.2, 0, 0], box(2.9, 0.18, 0.17, "steel", [1.5, 0, 0])), jib = joint([2.95, 0, 0], box(0.95, 0.12, 0.12, "amber", [0.45, 0, 0])), basket = joint([0.92, 0, 0], box(0.75, 0.07, 1.5, "steel", [0.4, -0.35, 0]), box(0.2, 0.28, 0.34, "navy", [0.12, 0.42, 0])); const r = rail(0.75, 1.5, -0.32, 0.95, "amber"); r.position.x = 0.4; basket.add(r);
    jib.add(basket); tele.add(jib); arm.add(tele); turret.add(arm); g.add(turret); const pose = (a: number, e: number, y: number) => { arm.rotation.z = a; tele.position.x = e; jib.rotation.z = -a * 0.7; basket.rotation.z = -a * 0.3; turret.rotation.y = y; }; pose(0.72, 0.9, 0.25);
    return { group: g, move: (t) => pose(wave(t, 0.4, 0.3, 0.95), wave(t, 0.4, 0.4, 1.6), wave(t, 0.23, -0.2, 0.5)) };
  },
  plate() {
    const g = new THREE.Group(), body = joint([0, 0, 0], extrude([[-0.62, 0.16], [-0.5, 0.04], [0.5, 0.04], [0.66, 0.2], [0.6, 0.24], [0.46, 0.13], [-0.46, 0.13], [-0.58, 0.22]], 0.74, "steel"), box(0.7, 0.16, 0.6, "amber", [0, 0.26, 0]), box(0.44, 0.38, 0.42, "navy", [-0.04, 0.52, 0], [0, 0, 0], 0.08), cyl(0.12, 0.34, "dark", [0.26, 0.52, 0], [Math.PI / 2, 0, 0]), cyl(0.07, 0.12, "chrome", [-0.18, 0.76, 0.1]), plate(0.38, 0.1, [-0.04, 0.52, 0.215]), plate(0.38, 0.1, [-0.04, 0.52, -0.215], [0, Math.PI, 0]));
    for (const z of [-0.32, 0.32]) body.add(bar([0.36, 0.3, z], [0.36, 0.86, z], 0.026, "amber"), bar([-0.36, 0.3, z], [-0.36, 0.86, z], 0.026, "amber"), bar([0.36, 0.86, z], [-0.36, 0.86, z], 0.026, "amber")); body.add(bar([0.36, 0.86, -0.32], [0.36, 0.86, 0.32], 0.026, "amber"), bar([-0.36, 0.86, -0.32], [-0.36, 0.86, 0.32], 0.026, "amber"));
    const handle = joint([-0.42, 0.42, 0]); for (const z of [-0.2, 0.2]) handle.add(bar([0, 0, z], [-1.0, 0.86, z], 0.024, "dark")); handle.add(bar([-1.0, 0.86, -0.28], [-1.0, 0.86, 0.28], 0.034, "rubber")); g.add(body, handle); return { group: g, move: (t) => { body.position.y = Math.abs(Math.sin(t * 26)) * 0.018; handle.rotation.z = Math.sin(t * 21) * 0.008; } };
  },
  roller() {
    const g = new THREE.Group(), drum = (x: number) => { const d = joint([x, 0.42, 0], cyl(0.42, 1.0, "steel", [0, 0, 0], [Math.PI / 2, 0, 0], 0.42, 48), cyl(0.3, 1.02, "dark", [0, 0, 0], [Math.PI / 2, 0, 0])); for (let i = 0; i < 5; i++) { const a = (i / 5) * 6.283; d.add(cyl(0.05, 1.03, "steel", [Math.cos(a) * 0.2, Math.sin(a) * 0.2, 0], [Math.PI / 2, 0, 0])); } return d; }, a = drum(0.82), b = drum(-0.82);
    g.add(a, b); for (const x of [0.82, -0.82]) g.add(box(1.0, 0.18, 1.24, "amber", [x, 0.96, 0], [0, 0, 0], 0.07), box(0.16, 0.6, 0.06, "amber", [x, 0.68, 0.58]), box(0.16, 0.6, 0.06, "amber", [x, 0.68, -0.58])); g.add(box(1.2, 0.42, 0.9, "amber", [0.62, 1.2, 0], [0, 0, 0], 0.12), box(0.9, 0.3, 0.9, "navy", [-0.75, 1.1, 0], [0, 0, 0], 0.08), plate(0.8, 0.2, [0.62, 1.2, 0.456]), plate(0.8, 0.2, [0.62, 1.2, -0.456], [0, Math.PI, 0]), box(0.42, 0.12, 0.46, "dark", [-0.55, 1.34, 0]), box(0.1, 0.44, 0.46, "dark", [-0.8, 1.56, 0]), bar([-0.02, 1.2, 0], [-0.16, 1.62, 0], 0.03, "steel"), mesh(new THREE.TorusGeometry(0.17, 0.022, 10, 24), "dark", [-0.18, 1.64, 0], [0, 1.3, 0]));
    for (const z of [-0.48, 0.48]) g.add(bar([-1.0, 1.1, z], [-1.0, 2.3, z], 0.04, "navy")); g.add(bar([-1.0, 2.3, -0.48], [-1.0, 2.3, 0.48], 0.04, "navy"), beaconAt([-1.0, 2.33, 0])); return { group: g, move: (t) => { const x = Math.sin(t * 0.6) * 0.5; g.children[0].rotation.z = a.rotation.z = b.rotation.z = -x / 0.42; g.position.x = x; } };
  },
  generator() {
    const g = new THREE.Group(), fan = joint([1.215, 0.92, 0]); g.add(box(2.5, 0.16, 1.1, "dark", [0, 0.12, 0]), box(2.4, 1.2, 1.04, "amber", [0, 0.82, 0], [0, 0, 0], 0.1), box(2.42, 0.14, 1.06, "navy", [0, 0.3, 0]), box(2.2, 0.06, 0.9, "navy", [0, 1.44, 0]), cyl(0.06, 0.3, "steel", [0.8, 1.6, 0.25]), mesh(new THREE.TorusGeometry(0.13, 0.03, 10, 24), "steel", [0, 1.56, 0]));
    g.add(box(0.72, 0.62, 0.03, "navy", [-0.72, 0.9, 0.52]), box(0.4, 0.2, 0.03, "teal", [-0.72, 1.06, 0.54]), box(0.1, 0.05, 0.04, "lamp", [-0.86, 0.82, 0.54]), cyl(0.05, 0.06, "red", [-0.56, 0.8, 0.55], [Math.PI / 2, 0, 0]), plate(1.0, 0.25, [0.45, 1.12, 0.526]), plate(1.4, 0.34, [0, 1.0, -0.526], [0, Math.PI, 0])); for (let i = 0; i < 7; i++) g.add(box(0.9, 0.03, 0.02, "dark", [0.45, 0.5 + i * 0.06, 0.525], [0.4, 0, 0], 0.004)); g.add(cyl(0.4, 0.03, "dark", [1.2, 0.92, 0], [0, 0, Math.PI / 2])); for (let i = 0; i < 5; i++) { const q = joint([0, 0, 0], box(0.015, 0.32, 0.12, "steel", [0, 0.18, 0], [0, 0.5, 0], 0.005)); q.rotation.x = (i / 5) * 6.283; fan.add(q); } g.add(fan); for (const y of [0.7, 0.92, 1.14]) g.add(bar([1.24, y, -0.4], [1.24, y, 0.4], 0.01, "steel"));
    return { group: g, move: (t) => { fan.rotation.x = t * 14; } };
  },
  lighttower() {
    const g = new THREE.Group(), mast = joint([0.1, 0.9, 0]), head = joint([0, 0, 0]); g.add(box(1.5, 0.7, 0.95, "amber", [-0.05, 0.68, 0], [0, 0, 0], 0.1), box(1.52, 0.12, 0.97, "navy", [-0.05, 0.38, 0]), plate(0.9, 0.22, [-0.05, 0.75, 0.482]), plate(0.9, 0.22, [-0.05, 0.75, -0.482], [0, Math.PI, 0]), wheel(0.27, 0.18, [-0.05, 0.27, 0.58]), wheel(0.27, 0.18, [-0.05, 0.27, -0.58]), bar([0.7, 0.4, 0], [1.5, 0.36, 0], 0.04, "dark", true)); for (const [x, z] of [[-0.75, 0.9], [-0.75, -0.9], [0.65, 0.9], [0.65, -0.9]]) g.add(bar([x, 0.42, 0], [x, 0.42, z], 0.03, "dark", true), bar([x, 0.42, z], [x, 0.04, z], 0.025, "steel"), cyl(0.1, 0.04, "dark", [x, 0.03, z]));
    const s = [0.075, 0.06, 0.045].map((r, i) => { const b = box(r * 2, 1.7, r * 2, i ? "steel" : "navy", [0, 0.85, 0], [0, 0, 0], 0.01); mast.add(b); return b; }); for (const [x, y] of [[-0.42, 0.22], [0.42, 0.22], [-0.42, -0.14], [0.42, -0.14]]) head.add(box(0.62, 0.3, 0.1, "dark", [x, y, 0], [0.3, 0, 0], 0.03), box(0.55, 0.23, 0.02, "lamp", [x, y - 0.015, 0.056], [0.3, 0, 0], 0.005)); head.add(bar([-0.75, 0.04, -0.06], [0.75, 0.04, -0.06], 0.03, "steel")); mast.add(head); g.add(mast);
    const up = (e: number) => { s[1].position.y = 0.85 + e; s[2].position.y = 0.85 + 2 * e; head.position.y = 1.72 + 2 * e; }; up(0.75); return { group: g, move: (t) => up(wave(t, 0.4, 0.35, 1.3)) };
  },
  scaffold() {
    const g = new THREE.Group(); for (const z of [-0.5, 0.5]) for (const x of [-1.8, 0, 1.8]) { g.add(bar([x, 0.05, z], [x, 4.6, z], 0.03, "steel"), box(0.16, 0.03, 0.16, "dark", [x, 0.02, z])); }
    for (let f = 1; f <= 2; f++) { const y = f * 1.85; for (const z of [-0.5, 0.5]) g.add(bar([-1.8, y, z], [1.8, y, z], 0.025, "steel")); for (const x of [-1.8, 0, 1.8]) g.add(bar([x, y, -0.5], [x, y, 0.5], 0.025, "steel")); for (let i = 0; i < 4; i++) g.add(box(3.6, 0.045, 0.22, "wood", [0, y + 0.045, -0.36 + i * 0.24], [0, 0, 0], 0.01)); for (const k of [0.5, 0.95]) g.add(bar([-1.8, y + k, 0.5], [1.8, y + k, 0.5], 0.022, "amber")); g.add(box(3.6, 0.16, 0.03, "amber", [0, y + 0.14, 0.5], [0, 0, 0], 0.005)); }
    g.add(bar([-1.8, 0.1, -0.5], [0, 1.85, -0.5], 0.022, "amber"), bar([1.8, 1.85, -0.5], [0, 3.7, -0.5], 0.022, "amber"), bar([0.3, 0.05, 0.1], [1.4, 1.9, 0.1], 0.03, "steel"), bar([0.3, 0.05, -0.25], [1.4, 1.9, -0.25], 0.03, "steel"), plate(1.5, 0.36, [-0.9, 2.42, 0.53])); for (let i = 1; i < 7; i++) g.add(bar([0.3 + i * 0.157, 0.05 + i * 0.264, 0.1], [0.3 + i * 0.157, 0.05 + i * 0.264, -0.25], 0.016, "steel")); return { group: g, move: still };
  },
  breaker() {
    const g = new THREE.Group(), b = joint([0, 0, 0], cyl(0.045, 0.62, "steel", [0, 0.42, 0], [0, 0, 0], 0.045), cyl(0.012, 0.16, "steel", [0, 0.05, 0], [0, 0, 0], 0.045), cyl(0.1, 0.24, "dark", [0, 0.78, 0], [0, 0, 0], 0.13), box(0.3, 0.72, 0.3, "amber", [0, 1.22, 0], [0, 0, 0], 0.09), box(0.34, 0.24, 0.34, "navy", [0, 1.55, 0], [0, 0, 0], 0.08), bar([-0.42, 1.66, 0], [0.42, 1.66, 0], 0.034, "dark"), cyl(0.045, 0.2, "rubber", [-0.42, 1.66, 0], [0, 0, Math.PI / 2]), cyl(0.045, 0.2, "rubber", [0.42, 1.66, 0], [0, 0, Math.PI / 2]));
    const p = plate(0.5, 0.125, [0, 1.2, 0.156], [0, 0, Math.PI / 2]), q = plate(0.5, 0.125, [0, 1.2, -0.156], [0, Math.PI, Math.PI / 2]); b.add(p, q); for (let i = 0; i < 6; i++) { const a = (i / 6) * 6.283 + 0.4; g.add(mesh(new THREE.DodecahedronGeometry(0.09 + (i % 3) * 0.03), "steel", [Math.cos(a) * 0.34, 0.05, Math.sin(a) * 0.34], [a, a, 0])); } b.rotation.z = 0.12; g.add(b); return { group: g, move: (t) => { b.position.y = Math.abs(Math.sin(t * 24)) * 0.03; } };
  },
  coredrill() {
    const g = new THREE.Group(), motor = joint([0.02, 0.9, 0], box(0.4, 0.5, 0.36, "amber", [0.12, 0, 0], [0, 0, 0], 0.08), box(0.2, 0.3, 0.38, "navy", [0.32, 0, 0]), plate(0.34, 0.085, [0.14, 0.04, 0.184])), bit = cyl(0.17, 0.62, "steel", [0.12, -0.56, 0], [0, 0, 0], 0.17, 40); motor.add(bit, cyl(0.05, 0.2, "dark", [0.12, -0.2, 0])); g.add(box(0.75, 0.08, 0.55, "dark", [0.05, 0.05, 0]), box(0.11, 1.75, 0.11, "steel", [-0.24, 0.92, 0]), bar([-0.24, 1.3, 0], [-0.02, 0.1, 0.22], 0.02, "steel"), motor); for (let i = 0; i < 16; i++) g.add(box(0.02, 0.05, 0.05, "dark", [-0.175, 0.3 + i * 0.09, 0], [0, 0, 0], 0.004));
    const w = joint([-0.24, 0, 0.12], bar([0, -0.24, 0], [0, 0.24, 0], 0.018, "dark"), bar([-0.24, 0, 0], [0.24, 0, 0], 0.018, "dark")); motor.add(w); w.position.set(-0.26, 0, 0.24); return { group: g, move: (t) => { motor.position.y = wave(t, 0.6, 0.72, 1.12); w.rotation.z = Math.sin(t * 0.6) * 4; bit.rotation.y = t * 12; } };
  },
  saw() {
    const g = new THREE.Group(), blade = joint([0.62, 0.3, 0.06], cyl(0.34, 0.02, "steel", [0, 0, 0], [Math.PI / 2, 0, 0], 0.34, 48), cyl(0.08, 0.05, "dark", [0, 0, 0], [Math.PI / 2, 0, 0])); for (let i = 0; i < 18; i++) { const a = (i / 18) * 6.283; blade.add(box(0.06, 0.035, 0.026, "amber", [Math.cos(a) * 0.335, Math.sin(a) * 0.335, 0], [0, 0, a + 1.57], 0.004)); }
    g.add(box(0.72, 0.42, 0.34, "amber", [-0.06, 0.42, 0], [0, 0, 0], 0.1), box(0.4, 0.26, 0.36, "navy", [-0.12, 0.62, 0], [0, 0, 0], 0.08), blade, mesh(new THREE.TorusGeometry(0.37, 0.045, 8, 24, Math.PI * 0.95), "navy", [0.62, 0.3, 0.06], [0, 0, 0.35]), box(0.42, 0.1, 0.07, "steel", [0.32, 0.32, 0.06]), bar([0.12, 0.6, -0.17], [0.12, 0.92, -0.17], 0.028, "dark"), bar([0.12, 0.92, -0.17], [0.12, 0.92, 0.17], 0.03, "rubber"), bar([0.12, 0.6, 0.17], [0.12, 0.92, 0.17], 0.028, "dark"), box(0.36, 0.09, 0.1, "dark", [-0.52, 0.5, 0], [0, 0, 0.35]), box(0.4, 0.05, 0.3, "dark", [-0.1, 0.17, 0]), plate(0.5, 0.125, [-0.1, 0.4, 0.176]), plate(0.5, 0.125, [-0.1, 0.4, -0.176], [0, Math.PI, 0])); return { group: g, move: (t) => { blade.rotation.z = -t * 16; } };
  },
  heater() {
    const g = new THREE.Group(), fan = joint([0.52, 0.62, 0]); g.add(cyl(0.38, 1.0, "amber", [0, 0.62, 0], [0, 0, Math.PI / 2], 0.38, 40), mesh(new THREE.TorusGeometry(0.38, 0.035, 10, 40), "navy", [0.5, 0.62, 0], [0, Math.PI / 2, 0]), mesh(new THREE.TorusGeometry(0.38, 0.035, 10, 40), "navy", [-0.5, 0.62, 0], [0, Math.PI / 2, 0]), box(0.5, 0.18, 0.4, "navy", [0, 1.02, 0], [0, 0, 0], 0.05), bar([-0.3, 1.12, 0], [-0.3, 1.24, 0], 0.02, "dark"), bar([0.3, 1.12, 0], [0.3, 1.24, 0], 0.02, "dark"), bar([-0.3, 1.24, 0], [0.3, 1.24, 0], 0.026, "rubber")); for (const z of [-0.3, 0.3]) g.add(bar([-0.45, 0.04, z], [0.45, 0.04, z], 0.03, "dark"), bar([-0.3, 0.04, z], [-0.2, 0.36, z * 0.8], 0.024, "dark"), bar([0.3, 0.04, z], [0.2, 0.36, z * 0.8], 0.024, "dark")); const p = plate(0.6, 0.15, [0, 0.66, 0.385]); g.add(p);
    g.add(cyl(0.33, 0.02, "dark", [0.44, 0.62, 0], [0, 0, Math.PI / 2])); for (let i = 0; i < 4; i++) g.add(mesh(new THREE.TorusGeometry(0.08 + i * 0.075, 0.008, 6, 32), i % 2 ? "beacon" : "steel", [0.53, 0.62, 0], [0, Math.PI / 2, 0])); for (let i = 0; i < 4; i++) { const q = joint([0, 0, 0], box(0.02, 0.26, 0.12, "steel", [-0.04, 0.15, 0], [0, 0.5, 0], 0.005)); q.rotation.x = (i / 4) * 6.283; fan.add(q); } g.add(fan); return { group: g, move: (t) => { fan.rotation.x = t * 12; } };
  },
};

function dirty(g: THREE.Group) {      // mud, thrown at the lower half from outside
  g.updateMatrixWorld(true); const b = new THREE.Box3().setFromObject(g), ray = new THREE.Raycaster(), c = b.getCenter(new THREE.Vector3()), s = b.getSize(new THREE.Vector3()); let seed = 7; const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647); const splats: THREE.Mesh[] = [];
  for (let i = 0; i < 170; i++) { const a = rnd() * 6.283, y = b.min.y + s.y * 0.62 * rnd() ** 1.7, from = new THREE.Vector3(c.x + Math.cos(a) * s.x * 2, y, c.z + Math.sin(a) * s.z * 2); ray.set(from, new THREE.Vector3(c.x + (rnd() - 0.5) * s.x * 0.8, y, c.z).sub(from).normalize()); const h = ray.intersectObject(g, true)[0]; if (!h?.face) continue; const r = 0.02 + rnd() ** 2 * 0.075 * Math.max(1, s.y / 2.2), m = mesh(new THREE.SphereGeometry(r, 8, 6), "mud"); m.position.copy(h.point); m.quaternion.setFromUnitVectors(new THREE.Vector3(0, 0, 1), h.face.normal.clone().transformDirection(h.object.matrixWorld)); m.scale.set(1, 0.6 + rnd() * 0.9, 0.16); splats.push(m); }
  g.add(...splats);
}

export function build(kind: string, scale = 1, state: State = "clean"): Machine { const m = (BUILD[kind as Kind] ?? BUILD.generator)(state); if (state !== "clean") dirty(m.group); m.group.scale.setScalar(scale); return m; }

/** One machine as a few meshes, one per material, so that a whole yard costs few draw calls. */
const baked = new Map<string, { geometry: THREE.BufferGeometry; material: THREE.Material }[]>();
export function bake(kind: string) {
  const have = baked.get(kind); if (have) return have; const { group } = build(kind); group.updateMatrixWorld(true); const by = new Map<THREE.Material, THREE.BufferGeometry[]>();
  group.traverse((o) => { if (!(o instanceof THREE.Mesh)) return; const g = (o.geometry.index ? o.geometry.toNonIndexed() : o.geometry.clone()) as THREE.BufferGeometry; g.applyMatrix4(o.matrixWorld); for (const k of Object.keys(g.attributes)) if (!["position", "normal", "uv"].includes(k)) g.deleteAttribute(k); const l = by.get(o.material as THREE.Material) ?? []; l.push(g); by.set(o.material as THREE.Material, l); });
  const out = [...by].map(([material, gs]) => ({ geometry: mergeGeometries(gs)!, material })); baked.set(kind, out); return out;
}
