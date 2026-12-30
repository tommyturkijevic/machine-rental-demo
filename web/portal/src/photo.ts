// Draws the example condition photos: the same machines, outdoors, seen the way a technician photographs them. Only for tools/render_photos.mjs.
import * as THREE from "three";
import { studio } from "./three/scenes";
import { MAT, type State } from "./three/machines";
const VIEW: Record<string, [number, number, number]> = { front: [1.25, 0.16, 1.02], left: [0.12, 0.1, 1.02], right: [Math.PI - 0.12, 0.1, 1.02], back: [-1.3, 0.18, 1.02], attachment: [0, 0, 1] };
const canvas = document.getElementById("c") as HTMLCanvasElement, r = new THREE.WebGLRenderer({ canvas, antialias: true, preserveDrawingBuffer: true }); r.toneMapping = THREE.ACESFilmicToneMapping; r.toneMappingExposure = 0.95; r.shadowMap.enabled = true; r.shadowMap.type = THREE.PCFSoftShadowMap;
(window as any).shoot = (kind: string, side: string, state: State) => {
  const g = studio(r, kind, 1, state), s = g.scene; s.background = new THREE.Color(0xa9bac6); s.fog = new THREE.Fog(0xa9bac6, g.R * 5, g.R * 15); s.environmentIntensity = 0.75; const ground = new THREE.Mesh(new THREE.PlaneGeometry(200, 200), new THREE.MeshStandardMaterial({ color: state === "clean" ? 0x7e858b : 0x75695c, roughness: 1 })); ground.rotation.x = -Math.PI / 2; ground.receiveShadow = true; s.add(ground);
  let q = 5; const rnd = () => ((q = (q * 16807) % 2147483647) / 2147483647); for (let i = 0; i < 260; i++) { const p = new THREE.Mesh(new THREE.DodecahedronGeometry(0.02 + rnd() * 0.05), state === "clean" ? MAT.steel : MAT.mud); p.position.set((rnd() - 0.5) * g.R * 7, 0.01, (rnd() - 0.5) * g.R * 7); p.castShadow = true; s.add(p); }
  const fence = new THREE.Mesh(new THREE.BoxGeometry(80, g.R * 1.1, 0.1), new THREE.MeshStandardMaterial({ color: 0x5f7383, roughness: 0.9 })); const [az, el, z] = VIEW[side]; fence.position.set(g.c.x - Math.sin(az) * g.R * 3.6, g.R * 0.5, g.c.z - Math.cos(az) * g.R * 3.6); fence.rotation.y = az; s.add(fence); g.cam.aspect = 4 / 3; g.cam.updateProjectionMatrix(); g.look(az, el, z);
  if (side === "attachment") { const h = new THREE.Vector3(); s.updateMatrixWorld(true); g.m.hotspot?.getWorldPosition(h); g.cam.position.set(h.x + 0.75, h.y + 0.72, h.z + 1.75); g.cam.lookAt(h.x + 0.08, h.y + 0.12, h.z); }
  r.render(s, g.cam); return canvas.toDataURL("image/jpeg", 0.84);
};
