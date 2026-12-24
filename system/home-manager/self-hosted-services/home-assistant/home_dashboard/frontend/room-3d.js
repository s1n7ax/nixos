// The office drawn in 3D for the Frequent card's plan, seen from above like a doll's house: from
// behind my desk, looking at the AC's wall, with the walls cut away toward the camera. The card
// lays its spots, labels and air on top through `at` and `floor`, which turn plan units (1 unit =
// 5 cm, the room 3 wide by 4 tall, roughly to scale: 67.1 × 89.5) into the picture's and back. The
// furniture models are ported from NeonPlan 3D's built-in, procedural low-poly furniture
// (Mastershort, MIT, vendor/neonplan3d.LICENSE): boxes, lofts and cylinders in local metres (x
// across, z depth with the front at +z, y up), turned and moved into place.

import * as THREE from "./vendor/three.module.min.js";

export const UNIT = 0.05;
export const PLAN = [67.1, 89.5];
const ROOM = PLAN.map((v) => v * UNIT);
const WALL = 0.1;
const WALL_H = 2.6;
// The wall between the camera and the room is cut to this so the room shows over it; the side walls
// slope up from it to full height at the far wall.
const CUT_H = 0.3;

// Catppuccin Mocha, like the rest of the card: pale text-blue walls with a lavender one behind the
// AC, a slate floor, rosewater desks, a blue duvet, a mauve rug and a green plant.
const M = {
  rosewater: 0xf5e0dc, flamingo: 0xf2cdcd, pink: 0xf5c2e7, mauve: 0xcba6f7, peach: 0xfab387,
  green: 0xa6e3a1, sapphire: 0x74c7ec, sky: 0x89dceb, blue: 0x89b4fa, lavender: 0xb4befe,
  text: 0xcdd6f4, overlay2: 0x9399b2, overlay1: 0x7f849c, overlay0: 0x6c7086, surface2: 0x585b70,
  surface1: 0x45475a, surface0: 0x313244, base: 0x1e1e2e, mantle: 0x181825, crust: 0x11111b,
};
const C = {
  frame: M.surface2, frameTop: M.overlay0, white: M.rosewater, whiteTop: M.rosewater, metal: M.overlay2,
  dark: M.mantle, screen: M.base, duvet: M.blue, duvetTop: M.lavender, paint: M.text, accent: M.lavender,
  cap: M.crust, rug: M.mauve, rugEdge: M.rosewater, pot: M.peach, leaf: M.green, sheet: M.text,
};
// A chair's fabric and its desk's drawers, one colour per chair.
const CHAIRS = { sapphire: [M.sapphire, M.sky], pink: [M.pink, M.flamingo] };
const EDGE = M.crust;
const AC_Y = 2.05;
// The air's colour, for the AC's strip and the pool under an active spot.
const COOL = M.sapphire;

// The camera, tilted down toward the room's middle from the side `yaw` turns to: 0 is from the AC's
// wall, 180 from my desk's. Steep, so the chairs don't stand in front of the bed.
const VIEW = { yaw: 180, elevation: 74, fov: 30, distance: 10 };

const materials = new Map();
const material = (color, glow = 0) => {
  const key = `${color}|${glow}`;
  if (!materials.has(key)) {
    materials.set(key, new THREE.MeshStandardMaterial({ color, roughness: 0.8, metalness: 0.05, emissive: glow ? color : 0, emissiveIntensity: glow }));
  }
  return materials.get(key);
};
// An idle spot's furniture: its colour drained to Mocha's greys, surface1 for dark parts up to
// overlay1 for light ones, so only an active spot is in colour.
const greys = new Map();
const [greyLow, greyHigh] = [new THREE.Color(M.surface1), new THREE.Color(M.overlay1)];
const greyMaterial = (m) => {
  if (!greys.has(m)) {
    const g = m.clone();
    const l = g.color.r * 0.3 + g.color.g * 0.59 + g.color.b * 0.11;
    g.color.copy(greyLow).lerp(greyHigh, Math.min(1, l * 1.4));
    greys.set(m, g);
  }
  return greys.get(m);
};
const lines = new Map();
const lineMaterial = (color) => {
  if (!lines.has(color)) lines.set(color, new THREE.LineBasicMaterial({ color, transparent: true, opacity: 0.35 }));
  return lines.get(color);
};

/** Builds one item's parts into a group, in the item's local metres. */
class Builder {
  constructor(group) {
    this.group = group;
  }

  add(geometry, side, top, edges) {
    // BoxGeometry's faces: +x, -x, +y (top), -y, +z, -z.
    const mats = top === side ? material(side) : [side, side, top, side, side, side].map((c) => material(c));
    const mesh = new THREE.Mesh(geometry, mats);
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    this.group.add(mesh);
    if (edges) this.group.add(new THREE.LineSegments(new THREE.EdgesGeometry(geometry, 30), lineMaterial(edges)));
    return mesh;
  }

  box(x0, x1, y0, y1, z0, z1, side, top = side, edges = null) {
    if (x1 - x0 < 1e-4 || y1 - y0 < 1e-4 || z1 - z0 < 1e-4) return;
    const g = new THREE.BoxGeometry(x1 - x0, y1 - y0, z1 - z0).translate((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2);
    this.add(g, side, top, edges);
  }

  /** A box whose top slopes along z, from height t0 at z0 to t1 at z1. */
  wedge(x0, x1, y0, t0, t1, z0, z1, side, top = side, edges = null) {
    if (Math.max(t0, t1) - y0 < 1e-4) return;
    const g = new THREE.BoxGeometry(x1 - x0, 1, z1 - z0).translate((x0 + x1) / 2, 0.5, (z0 + z1) / 2);
    const pos = g.attributes.position;
    for (let i = 0; i < pos.count; i++) {
      pos.setY(i, pos.getY(i) > 0.5 ? Math.max(y0, t0 + ((t1 - t0) * (pos.getZ(i) - z0)) / (z1 - z0)) : y0);
    }
    g.computeVertexNormals();
    this.add(g, side, top, edges);
  }

  // NeonPlan rounds a pad's corners; at this size a box reads the same.
  pad(x0, x1, y0, y1, z0, z1, side, top = side, _r = 0, edges = null) {
    this.box(x0, x1, y0, y1, z0, z1, side, top, edges);
  }

  /** A solid from rectangle `b` = [x0, x1, z0, z1] at y0 to rectangle `t` at y1. */
  loft(b, t, y0, y1, side, top = side, edges = null) {
    const corners = (r, y) => [[r[0], y, r[2]], [r[1], y, r[2]], [r[1], y, r[3]], [r[0], y, r[3]]];
    const v = [...corners(b, y0), ...corners(t, y1)];
    const quads = [[4, 7, 6, 5], [0, 1, 2, 3], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]];
    const pos = [];
    for (const [a, b2, c, d] of quads) for (const i of [a, b2, c, a, c, d]) pos.push(...v[i]);
    const g = new THREE.BufferGeometry();
    g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
    g.computeVertexNormals();
    const mesh = this.add(g, top, top, edges);
    mesh.material = material(top);
    mesh.material.side = THREE.DoubleSide;
  }

  cyl(cx, cz, r, y0, y1, side, top = side, n = 10) {
    this.add(new THREE.CylinderGeometry(r, r, y1 - y0, n).translate(cx, (y0 + y1) / 2, cz), side, side);
  }

  lyingCyl(axis, cx, cz, y0, y1, len, dia, side, _cap = side, n = 12) {
    const g = new THREE.CylinderGeometry(dia / 2, dia / 2, len, n).rotateZ(Math.PI / 2);
    if (axis === "z") g.rotateY(Math.PI / 2);
    this.add(g.translate(cx, (y0 + y1) / 2, cz), side, side);
  }
}

function legs(b, w, d, h, t, inset, color = C.metal, taper = false) {
  const x = w / 2 - inset - t;
  const z = d / 2 - inset - t;
  for (const sx of [-1, 1]) {
    for (const sz of [-1, 1]) {
      const cx = sx * x;
      const cz = sz * z;
      if (taper) b.loft([cx - t * 0.3, cx + t * 0.3, cz - t * 0.3, cz + t * 0.3], [cx - t / 2, cx + t / 2, cz - t / 2, cz + t / 2], 0, h, color);
      else b.box(cx - t / 2, cx + t / 2, 0, h, cz - t / 2, cz + t / 2, color);
    }
  }
}

// The models, as NeonPlan builds them.
const MODELS = {
  bed(b, w, d, h) {
    const z0 = -d / 2;
    const z1 = d / 2;
    const x0 = -w / 2;
    const x1 = w / 2;
    const frame = Math.min(0.32, h * 0.36);
    legs(b, w, d, 0.08, 0.06, 0.03, C.frame, true);
    b.box(x0, x1, 0.08, frame, z0 + 0.06, z1, C.frame, C.frameTop, EDGE);
    b.pad(x0 + 0.03, x1 - 0.03, frame, frame + 0.2, z0 + 0.08, z1 - 0.03, C.sheet, C.sheet, 0.03);
    b.box(x0, x1, 0.08, h - 0.05, z0, z0 + 0.07, C.frame, C.frameTop, EDGE);
    b.box(x0, x1, h - 0.05, h, z0, z0 + 0.09, C.frame, C.frameTop, EDGE);
    // duvet over the lower two thirds with a folded-back edge, puffy pillows at the head
    const top = frame + 0.2;
    const fold = z0 + (d - 0.1) * 0.36;
    b.pad(x0 + 0.01, x1 - 0.01, top - 0.1, top + 0.05, fold, z1 - 0.01, C.duvet, C.duvetTop, 0.025, EDGE);
    b.lyingCyl("x", 0, fold + 0.05, top - 0.02, top + 0.09, w - 0.02, 0.1, C.sheet, C.sheet, 8);
    const pillows = w >= 1.2 ? 2 : 1;
    const pw = (w - 0.2) / pillows;
    for (let i = 0; i < pillows; i++) {
      const px = x0 + 0.1 + pw * i;
      const pz = z0 + 0.12;
      const pd = Math.min(0.42, d * 0.2);
      const k = 0.1;
      b.loft([px + 0.03 + k, px + pw - 0.03 - k, pz + k * 0.5, pz + pd - k * 0.5], [px + 0.03, px + pw - 0.03, pz, pz + pd], top, top + 0.06, C.sheet);
      b.loft([px + 0.03, px + pw - 0.03, pz, pz + pd], [px + 0.03 + k, px + pw - 0.03 - k, pz + k * 0.5, pz + pd - k * 0.5], top + 0.06, top + 0.12, C.sheet, C.sheet, EDGE);
    }
  },

  desk(b, w, d, h, drawer = "sapphire") {
    const x0 = -w / 2;
    const x1 = w / 2;
    const [front, frontTop] = CHAIRS[drawer];
    b.box(x0, x1, h - 0.035, h, -d / 2, d / 2, C.white, C.whiteTop, EDGE);
    b.box(x0, x0 + 0.03, 0, h - 0.035, -d / 2 + 0.03, d / 2 - 0.03, C.metal);
    const dw = Math.min(0.42, w * 0.32);
    b.box(x1 - dw, x1, 0, h - 0.035, -d / 2 + 0.03, d / 2 - 0.02, front, frontTop, EDGE);
    // screen, its face faintly lit
    b.box(-0.3, 0.3, h + 0.08, h + 0.42, -d / 2 + 0.08, -d / 2 + 0.11, C.dark, C.dark, EDGE);
    b.box(-0.28, 0.28, h + 0.1, h + 0.4, -d / 2 + 0.11, -d / 2 + 0.112, C.screen);
    b.box(-0.03, 0.03, h, h + 0.1, -d / 2 + 0.09, -d / 2 + 0.13, C.metal);
  },

  office_chair(b, w, d, h, fabric = "sapphire") {
    const [cloth, clothTop] = CHAIRS[fabric];
    const r = Math.min(w, d) / 2;
    // five-star base as two crossed bars and a hub, gas lift, seat and back
    b.box(-r, r, 0.04, 0.08, -0.03, 0.03, C.dark);
    b.box(-0.03, 0.03, 0.04, 0.08, -r, r, C.dark);
    b.cyl(0, 0, 0.06, 0.02, 0.1, C.dark, C.dark, 8);
    b.cyl(0, 0, 0.025, 0.1, 0.44, C.metal, C.metal, 6);
    b.box(-r * 0.75, r * 0.75, 0.44, 0.52, -r * 0.7, r * 0.75, cloth, clothTop, EDGE);
    b.box(-r * 0.7, r * 0.7, 0.58, h, -r * 0.78, -r * 0.62, cloth, clothTop, EDGE);
    b.box(-0.03, 0.03, 0.5, 0.62, -r * 0.72, -r * 0.62, C.metal);
  },

  // A potted plant: a tapered pot and a low-poly crown of leaves.
  plant(b, w, d, h) {
    const r = Math.min(w, d) / 2;
    b.loft([-r * 0.7, r * 0.7, -r * 0.7, r * 0.7], [-r, r, -r, r], 0, h * 0.35, C.pot);
    for (const [x, y, z, s] of [[0, 0.62, 0, 1], [-0.35, 0.5, 0.2, 0.75], [0.35, 0.52, -0.15, 0.8], [0.1, 0.85, 0.1, 0.7]]) {
      b.add(new THREE.IcosahedronGeometry(r * 1.1 * s, 0).translate(x * r * 2, h * y, z * r * 2), C.leaf, C.leaf);
    }
  },

  // A flat rug with a pale border.
  rug(b, w, d) {
    b.box(-w / 2, w / 2, 0.002, 0.012, -d / 2, d / 2, C.rugEdge);
    b.box(-w / 2 + 0.08, w / 2 - 0.08, 0.012, 0.016, -d / 2 + 0.08, d / 2 - 0.08, C.rug);
  },

  ac_unit(b, w, d, h) {
    const y0 = AC_Y;
    b.box(-w / 2, w / 2, y0 + 0.07, y0 + h, -d / 2, d / 2, M.text, M.text, EDGE);
    b.box(-w / 2, w / 2, y0, y0 + 0.07, -d / 2, d / 2 - 0.05, M.text, M.text, EDGE);
    b.box(-w / 2 + 0.04, w / 2 - 0.04, y0 + 0.012, y0 + 0.06, d / 2 - 0.05, d / 2 - 0.02, C.dark);
  },
};

// The room's furniture: type, centre (plan units), size in metres [w, d, h], turn in degrees, the
// spot it belongs to and, for a chair, its fabric. Desks stand against the top and bottom walls with
// their chairs pushed in, the bed against the right. Everything is drawn a little smaller than life
// (the bed 1.9 m, not 2.2) so the floor shows between the pieces. The bed's head is at its -z, so 90° puts the pillows at the right end.
export const FURNITURE = [
  { type: "rug", at: [13, 45], size: [1, 1.4, 0.02], rotation: 0 },
  { type: "plant", at: [61, 82], size: [0.4, 0.4, 0.9], rotation: 0 },
  { type: "desk", at: [16, 8], size: [1.4, 0.6, 0.75], rotation: 0, spot: "my_desk", fabric: "sapphire" },
  { type: "office_chair", at: [16, 17.5], size: [0.55, 0.55, 1.05], rotation: 180, spot: "my_desk", fabric: "sapphire" },
  { type: "desk", at: [12, 82], size: [1, 0.55, 0.75], rotation: 180, spot: "wife_desk", fabric: "pink" },
  { type: "office_chair", at: [12, 73], size: [0.55, 0.55, 1.05], rotation: 0, spot: "wife_desk", fabric: "pink" },
  { type: "bed", at: [46.1, 44.7], size: [1.2, 1.9, 0.85], rotation: 90, spot: "bed" },
  { type: "ac_unit", at: [33.5, 86.8], size: [0.9, 0.22, 0.3], rotation: 180, ac: true },
];

// A soft round glow, drawn once and shared by every halo.
let haloTexture;
const halo = () => {
  if (!haloTexture) {
    const c = document.createElement("canvas");
    c.width = c.height = 128;
    const g = c.getContext("2d");
    const grad = g.createRadialGradient(64, 64, 0, 64, 64, 64);
    grad.addColorStop(0, "rgba(255,255,255,1)");
    grad.addColorStop(0.4, "rgba(255,255,255,.35)");
    grad.addColorStop(1, "rgba(255,255,255,0)");
    g.fillStyle = grad;
    g.fillRect(0, 0, 128, 128);
    haloTexture = new THREE.CanvasTexture(c);
  }
  return haloTexture;
};
// A halo is light, not a thing: it takes no part in framing the room.
const haloMesh = (w, d, y) => {
  const mesh = new THREE.Mesh(new THREE.PlaneGeometry(w, d).rotateX(-Math.PI / 2).translate(0, y, 0),
    new THREE.MeshBasicMaterial({ map: halo(), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending }));
  mesh.userData.loose = true;
  return mesh;
};

// Slate planks running across the room, each a slightly different shade, drawn once; the rows wrap
// around so the boards tile without a seam.
const PLANKS_M = 1.6;
const planks = () => {
  const size = 512;
  const rows = 8;
  const c = document.createElement("canvas");
  c.width = c.height = size;
  const g = c.getContext("2d");
  let seed = 11;
  const rand = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  for (let r = 0; r < rows; r++) {
    const y = (r * size) / rows;
    const h = size / rows;
    const start = rand() * size;
    for (let x = start; x < start + size;) {
      const len = Math.min(170 + rand() * 230, start + size - x);
      const shade = `#${new THREE.Color(M.surface2).lerp(new THREE.Color(M.overlay0), rand()).getHexString()}`;
      for (const at of [x, x - size]) {
        g.fillStyle = shade;
        g.fillRect(at, y, len, h);
        g.fillStyle = "rgba(17,17,27,.35)";
        g.fillRect(at, y, 1.5, h);
      }
      x += len;
    }
    g.fillStyle = "rgba(17,17,27,.4)";
    g.fillRect(0, y, size, 1.5);
  }
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.anisotropy = 8;
  t.repeat.set(ROOM[0] / PLANKS_M, ROOM[1] / PLANKS_M);
  return t;
};

/**
 * The room on a canvas: build once, then `draw(width, look)` whenever the size or what it shows
 * changes. `look` = { acOn, spots: the spots being cooled }.
 * The picture is `aspect` wide to 1 tall; `at` and `floor` place plan points on it.
 */
export class Room3D {
  constructor() {
    this.renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.renderer.outputColorSpace = THREE.SRGBColorSpace;
    this.renderer.toneMapping = THREE.NeutralToneMapping;
    this.renderer.toneMappingExposure = 1;
    this.canvas = this.renderer.domElement;
    this.scene = new THREE.Scene();
    const [w, d] = ROOM;
    const target = new THREE.Vector3(w / 2, 0.6, d / 2);
    const [yaw, el] = [VIEW.yaw, VIEW.elevation].map((deg) => (deg * Math.PI) / 180);
    this.camera = new THREE.PerspectiveCamera(VIEW.fov, 1, 0.5, 40);
    this.camera.position.copy(target).add(new THREE.Vector3(Math.sin(yaw) * Math.cos(el), Math.sin(el), Math.cos(yaw) * Math.cos(el)).multiplyScalar(VIEW.distance));
    this.camera.lookAt(target);
    this.scene.add(new THREE.HemisphereLight(0xffffff, M.surface0, 1.7));
    // High over the camera's left shoulder, so every piece throws a soft shadow away and to the right.
    const sun = new THREE.DirectionalLight(0xffffff, 2.4);
    sun.position.copy(this.camera.position).setY(7).add(new THREE.Vector3(-2.5, 0, 0).applyAxisAngle(new THREE.Vector3(0, 1, 0), yaw));
    sun.target.position.set(w / 2, 0, d / 2);
    sun.castShadow = true;
    sun.shadow.mapSize.set(2048, 2048);
    Object.assign(sun.shadow.camera, { left: -4, right: 4, top: 4, bottom: -4, near: 1, far: 20 });
    sun.shadow.radius = 4;
    sun.shadow.bias = -0.0005;
    this.scene.add(sun, sun.target);
    this.build();
    this.fit();
  }

  build() {
    const [w, d] = ROOM;
    const floor = new THREE.Mesh(new THREE.PlaneGeometry(w, d).rotateX(-Math.PI / 2).translate(w / 2, 0, d / 2),
      new THREE.MeshStandardMaterial({ map: planks(), roughness: 0.75, metalness: 0 }));
    floor.receiveShadow = true;
    this.scene.add(floor);
    // Walls in paint with dark cut tops, the door's gap on the right wall from 6 to 18 units under
    // a lintel. The wall nearest the camera stays low and the side walls slope up from it, so the
    // room shows over them.
    const b = new Builder(this.scene);
    const near = this.camera.position.z > d / 2 ? d : 0;
    const top = (z) => CUT_H + ((WALL_H - CUT_H) * Math.abs(z - near)) / d;
    const wall = (x0, x1, z0, z1, y0 = 0) => b.wedge(x0, x1, y0, top(z0), top(z1), z0, z1, C.paint, C.cap, EDGE);
    const door = [6 * UNIT, 18 * UNIT];
    const doorH = 2.05;
    const [front, back] = near === 0 ? [[0, WALL], [d - WALL, d]] : [[d - WALL, d], [0, WALL]];
    b.box(WALL, w - WALL, 0, CUT_H, ...front, C.paint, C.cap, EDGE);
    b.box(WALL, w - WALL, 0, WALL_H, ...back, C.accent, C.cap, EDGE);
    wall(0, WALL, 0, d);
    wall(w - WALL, w, 0, door[0]);
    wall(w - WALL, w, door[0], door[1], doorH);
    wall(w - WALL, w, door[1], d);
    this.acGlow = [];
    // Each spot's meshes and edges with their own materials, to swap for the glowing ones, and the
    // pool of light under it.
    this.spots = {};
    for (const f of FURNITURE) {
      const group = new THREE.Group();
      MODELS[f.type](new Builder(group), ...f.size, f.fabric);
      if (f.spot) {
        const spot = (this.spots[f.spot] ??= { parts: [], halos: [] });
        group.traverse((o) => o.material && spot.parts.push([o, o.material]));
        const pool = haloMesh(f.size[0] + 0.9, f.size[1] + 0.9, 0.01);
        pool.material.color.set(COOL);
        pool.material.opacity = 0.55;
        group.add(pool);
        spot.halos.push(pool);
      }
      group.rotation.y = (-f.rotation * Math.PI) / 180;
      group.position.set(f.at[0] * UNIT, 0, f.at[1] * UNIT);
      if (f.ac) {
        // its front strip glows while the AC runs
        const strip = new THREE.Mesh(new THREE.BoxGeometry(f.size[0] - 0.08, 0.02, 0.03).translate(0, AC_Y + f.size[2] + 0.01, f.size[1] / 2 - 0.03), material(COOL, 1));
        group.add(strip);
        this.acGlow.push(strip);
      }
      this.scene.add(group);
    }
  }

  // Frames the room tightly: every solid part's vertices are measured on a square view (a cut wall's
  // bounding box would reach full height), and the picture is the part of it they cover.
  fit() {
    const cam = this.camera;
    this.scene.updateMatrixWorld(true);
    // Not in the scene, so nothing else updates it before the first render.
    cam.updateMatrixWorld();
    cam.updateProjectionMatrix();
    const p = new THREE.Vector3();
    let [x0, x1, y0, y1] = [Infinity, -Infinity, Infinity, -Infinity];
    this.scene.traverse((o) => {
      if (!o.isMesh || o.userData.loose) return;
      const pos = o.geometry.attributes.position;
      for (let i = 0; i < pos.count; i++) {
        p.fromBufferAttribute(pos, i).applyMatrix4(o.matrixWorld).project(cam);
        [x0, x1, y0, y1] = [Math.min(x0, p.x), Math.max(x1, p.x), Math.min(y0, p.y), Math.max(y1, p.y)];
      }
    });
    const pad = 0.03 * (x1 - x0);
    [x0, x1, y0, y1] = [x0 - pad, x1 + pad, y0 - pad, y1 + pad];
    const full = 1000;
    cam.setViewOffset(full, full, ((x0 + 1) / 2) * full, ((1 - y1) / 2) * full, ((x1 - x0) / 2) * full, ((y1 - y0) / 2) * full);
    this.aspect = (x1 - x0) / (y1 - y0);
  }

  /** Where plan point [x, y] at `height` metres falls on the picture, as [x, y] with its width 67.1. */
  at([x, y], height = 0) {
    const p = new THREE.Vector3(x * UNIT, height, y * UNIT).project(this.camera);
    return [((p.x + 1) / 2) * PLAN[0], ((1 - p.y) / 2) * (PLAN[0] / this.aspect)];
  }

  /** The plan point at `height` metres that shows at picture point [x, y]: `at`, undone. */
  floor([x, y], height = 0) {
    const cam = this.camera;
    const ray = new THREE.Vector3((x / PLAN[0]) * 2 - 1, 1 - (y / (PLAN[0] / this.aspect)) * 2, 0.5).unproject(cam).sub(cam.position);
    const p = cam.position.clone().addScaledVector(ray, (height - cam.position.y) / ray.y);
    return [p.x / UNIT, p.z / UNIT];
  }

  draw(width, { acOn, spots = [] }) {
    const height = Math.round(width / this.aspect);
    this.renderer.setPixelRatio(window.devicePixelRatio || 1);
    this.renderer.setSize(width, height, false);
    for (const g of this.acGlow) g.visible = acOn;
    for (const [key, spot] of Object.entries(this.spots)) {
      const on = spots.includes(key);
      for (const [o, m] of spot.parts) {
        if (!o.isLineSegments) o.material = on ? m : Array.isArray(m) ? m.map(greyMaterial) : greyMaterial(m);
      }
      for (const h of spot.halos) h.visible = on;
    }
    this.renderer.render(this.scene, this.camera);
  }
}
