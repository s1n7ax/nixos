// The Frequent tab: the office drawn in 3D (room-3d.js) with everything for the AC on it, the
// way a car shows its climate: the air streams from the AC to where it lands and is dragged to
// aim it, the spots light up and are tapped on and off, and the fan, swing and automation sit in
// the room's bar under the AC, with how cold the room is kept (cold, cool or normal). Beside it, the office lights (off, dim or bright) and who is away.
// Look: Catppuccin Mocha — peach light and sapphire air on dark surfaces.

const AC = "climate.panasonic_ac_panasonic_ac";
const STATUS = "sensor.air_zones_status";
const AUTOMATION = "switch.air_zones_automation";
// How cold air_zones keeps the room; late in sleep it goes a degree lower.
const COMFORT = "select.air_zones_comfort";
const COMFORTS = [
  { key: "cold", name: "Cold", degrees: 27 },
  { key: "cool", name: "Cool", degrees: 28 },
  { key: "normal", name: "Normal", degrees: 29 },
];
const ROOM_TEMP = "sensor.t_office_tempeture_sensor_temperature";
// Fills the tank in about 30 minutes; an HA automation turns it off after 30.
const PUMP = "switch.p_water_pump";
const PUMP_MINUTES = 30;
const LIGHTS = [
  { entity: "light.b_office_srinesh", name: "Srinesh" },
  { entity: "light.b_office_nidu", name: "Nidu" },
];
// A light's steps, as brightness %; a light on at up to DIM_UPTO % shows as dim.
const LEVELS = { dim: 25, bright: 100 };
const DIM_UPTO = 60;
// Away modes, one at a time: picking one turns the others off, Home turns them all off. When the
// automations leave more than one on, the widest shows.
const AWAY = [
  { key: "home", name: "Home", entity: null },
  { key: "me", name: "I'm away", entity: "input_boolean.i_m_away_from_home" },
  { key: "we", name: "We are away", entity: "input_boolean.we_are_away_from_home" },
  { key: "none", name: "No one home", entity: "input_boolean.no_one_s_home" },
];
// The room in plan units (5 cm), as room-3d.js draws it, and the spots' tap areas around their
// furniture, which stands up to SPOT_H metres.
const PLAN = [67.1, 89.5];
const SPOT_H = 1.1;
const SPOTS = {
  my_desk: { name: "My desk", rect: [2, 2, 28, 21.5] },
  bed: { name: "Bed", rect: [27, 32.5, 38.5, 24.5] },
  wife_desk: { name: "Wife's desk", rect: [2, 67, 21, 20.5] },
};
const AC_AT = [33.5, 84.9];
const AC_RECT = [24.5, 84, 18, 5];
// Heights in metres, as room-3d.js builds them: the AC's outlet and box, and where the air lands,
// about as high as someone sitting or lying.
const AC_Y = 2.1;
const AC_TOP = 2.35;
const LAND_Y = 0.6;
// The plan straight from above, as it is drawn until the 3D room is ready, or without WebGL. The
// room's own view has the same shape: `at` places a plan point at a height on the picture, and
// `floor` finds the plan point at a height under a picture point.
const FLAT = { aspect: PLAN[0] / PLAN[1], at: (p) => p, floor: (p) => p };
// Where the air lands for a louver position, fanning out from the AC: up/down picks how far it
// throws (1 reaching the far wall … 5 the lowest, which still lands on the bed, not under the AC),
// left/right how far it bends (5 far left … 1 far right, as the louver icons draw it). Each step
// throws further than the last, so the further out, the more of the room a step covers. The saved
// aims land on their spots: the bed V5/H2 and V5/H3, wife's desk V5/H5, my desk V2/H5. 0 is the
// AC's own swing across that axis.
const THROWS = [83, 68, 54, 42, 33];
const BENDS = [1, 0.4, 0, -0.4, -1];
const SPREAD = 25;
const landing = (v, h) => {
  const r = THROWS[(v || 3) - 1];
  const dx = BENDS[(h || 3) - 1] * SPREAD;
  return [AC_AT[0] + dx, AC_AT[1] - Math.sqrt(r * r - dx * dx)].map((n) => +n.toFixed(2));
};
// The landing ring grows with the throw, as the air spreads the further it goes.
const reach = ([x, y]) => +(1.5 + Math.hypot(x - AC_AT[0], y - AC_AT[1]) / 22).toFixed(2);
const AIMS = THROWS.flatMap((_, v) => BENDS.map((_, h) => [v + 1, h + 1]));
// The louver position landing nearest a point on the plan, as [v, h].
const nearest = ([x, y]) => AIMS.reduce((best, aim) => {
  const dist = (a) => Math.hypot(landing(...a)[0] - x, landing(...a)[1] - y);
  return dist(aim) < dist(best) ? aim : best;
});
const fixed = (p) => p.map((n) => n.toFixed(2)).join(" ");
// The air's way from the AC to where it lands, as `view` shows it: bending out to the side it is
// aimed and staying up before it falls onto the spot. Always 16 steps, so a sweep can morph it.
const curve = (view, [x, y]) => {
  const [ax, ay] = AC_AT;
  const [cx, cy] = [(ax + x) / 2 + (x < ax ? 8 : -8), (ay + y) / 2];
  const steps = Array.from({ length: 17 }, (_, i) => {
    const t = i / 16;
    const u = 1 - t;
    return view.at([u * u * ax + 2 * u * t * cx + t * t * x, u * u * ay + 2 * u * t * cy + t * t * y], (1 - t * t) * AC_Y + t * t * LAND_Y);
  });
  return `M${steps.map(fixed).join(" L")}`;
};
// The landing ring, a circle on the plan, as `view` shows it.
const ring = (view, [x, y]) => {
  const r = reach([x, y]);
  const across = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]) / 2;
  const [cx, cy] = view.at([x, y], LAND_Y);
  return { cx, cy, rx: across(view.at([x - r, y], LAND_Y), view.at([x + r, y], LAND_Y)), ry: across(view.at([x, y - r], LAND_Y), view.at([x, y + r], LAND_Y)) };
};
// The outline around points on the picture, for a tap area that covers a piece however it is seen.
const hull = (points) => {
  const cross = (o, a, b) => (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]);
  const half = (list) => {
    const h = [];
    for (const p of list) {
      while (h.length > 1 && cross(h.at(-2), h.at(-1), p) <= 0) h.pop();
      h.push(p);
    }
    return h.slice(0, -1);
  };
  const sorted = [...points].sort((a, b) => a[0] - b[0] || a[1] - b[1]);
  return [...half(sorted), ...half(sorted.reverse())];
};
// A box standing on the plan's `rect` = [x, y, w, h] from y0 to y1 metres, as `view` shows it.
const outline = (view, [x, y, w, h], y0, y1) => hull([[x, y], [x + w, y], [x + w, y + h], [x, y + h]].flatMap((p) => [view.at(p, y0), view.at(p, y1)]));
const bounds = (pts) => [0, 1].map((i) => [Math.min(...pts.map((p) => p[i])), Math.max(...pts.map((p) => p[i]))]);
const polygon = (pts) => `<polygon points="${pts.map((p) => p.map((n) => n.toFixed(2)).join(",")).join(" ")}"/>`;
// The MirAIe AC's modes; the AC's own lists win when it reports them. "off" is not a fan speed.
const FANS = ["low", "medium", "high", "auto"];
// The AC's own swing on an axis, drawn as a sweeping arc: up/down seen from the side, left/right
// seen from above as on the plan.
// Each is placed so the drawing sits centred in its button.
const AT = { V: { ac: '<rect x="1" y="3" width="6" height="4" rx="1"/>', from: [7.5, 6], swing: [0, 90] },
  H: { ac: '<rect x="7" y="17.5" width="10" height="3.5" rx="1"/>', from: [12, 16], swing: [-140, -40] } };
const pt = ([x, y], deg, r) => [x + r * Math.cos((deg * Math.PI) / 180), y + r * Math.sin((deg * Math.PI) / 180)].map((v) => +v.toFixed(2));
// An arrowhead at `tip`, pointing along `deg`.
const head = (tip, deg) => `M${pt(tip, deg + 145, 4.5)} L${tip} L${pt(tip, deg - 145, 4.5)}`;
const swingIcon = (axis) => {
  const { ac, from, swing } = AT[axis];
  const [a, b] = swing.map((d) => pt(from, d, 13));
  return `<svg class="louver" viewBox="0 0 24 24" aria-hidden="true">${ac}<path d="M${a} A13 13 0 0 1 ${b} ${head(a, swing[0] - 90)} ${head(b, swing[1] + 90)}"/></svg>`;
};
// A louver mode the plan knows: V/H 0–5.
const known = (m) => /^[VH][0-5]$/.test(m);
// A tap waits for HA to report what it asked for: from SHOW_AFTER ms (quicker ones don't flicker)
// its control shows it is working, until the state arrives or WAIT runs out. The AC answers over
// the cloud and is the slowest.
const SHOW_AFTER = 300;
const WAIT = { ac: 60000, other: 20000 };
const NOTICE_MS = 6000;

const ICON = {
  auto: `<svg viewBox="0 0 24 24"><path fill="currentColor" d="M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20m0 18a8 8 0 1 1 0-16 8 8 0 0 1 0 16m.5-13H11v6l5.25 3.15.75-1.23-4.5-2.67z"/></svg>`,
  home: `<svg viewBox="0 0 24 24" class="line"><path d="M3 11l9-7 9 7M5 9.5V20h14V9.5M10 20v-5h4v5"/></svg>`,
  me: `<svg viewBox="0 0 24 24" class="line"><path d="M12 7a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5M8 22l1.5-7L7 13l1.5-4h7l1.5 4-2.5 2 1.5 7"/></svg>`,
  we: `<svg viewBox="0 0 24 24" class="line"><path d="M8 7a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5M16 7a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5M4 21l1-7-1.5-2 1-3h7M20 21l-1-7 1.5-2-1-3h-7"/></svg>`,
  none: `<svg viewBox="0 0 24 24" class="line"><path d="M3 11l9-7 9 7M5 9.5V20h14V9.5M10 13h4M9 16.5h6"/></svg>`,
  pump: `<svg viewBox="0 0 24 24"><path fill="currentColor" d="M12 3.2s-6 6.6-6 10.8a6 6 0 0 0 12 0c0-4.2-6-10.8-6-10.8m0 15.3a4.5 4.5 0 0 1-4.5-4.5h2a2.5 2.5 0 0 0 2.5 2.5z"/></svg>`,
  power: `<svg viewBox="0 0 24 24"><path fill="currentColor" d="M13 3h-2v10h2zm4.83 2.17-1.42 1.42A6.92 6.92 0 0 1 19 12a7 7 0 1 1-11.42-5.42L6.17 5.17A9 9 0 1 0 21 12a8.94 8.94 0 0 0-3.17-6.83"/></svg>`,
};

// A light's colour while it is on, or null.
const lightColor = (st) => (st?.state === "on" ? (st.attributes.rgb_color ?? [250, 179, 135]) : null);
const escape = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
const clock = (iso) => new Date(iso).toLocaleTimeString("en-GB", { hour: "2-digit", minute: "2-digit" });

// The room in 3D under the plan, one for every card: HA rebuilds cards on view and dashboard
// changes, and each would hold a WebGL context. Without WebGL the plan stays flat. Loaded at
// the card's own version, as the files are served with long cache headers.
let room;
const room3d = () => (room ??= import(`./room-3d.js${new URL(import.meta.url).search}`).then(({ Room3D }) => new Room3D()));

class FrequentCard extends HTMLElement {
  constructor() {
    super();
    this.attachShadow({ mode: "open" });
    this.shadowRoot.addEventListener("click", (ev) => this.onClick(ev));
    this.shadowRoot.addEventListener("pointerdown", (ev) => this.dragStart(ev));
    this.shadowRoot.addEventListener("pointermove", (ev) => this.dragMove(ev));
    this.shadowRoot.addEventListener("pointerup", (ev) => this.dragEnd(ev, true));
    this.shadowRoot.addEventListener("pointercancel", (ev) => this.dragEnd(ev, false));
    // touch-action doesn't reach SVG children in Chromium, so a finger on the handle would scroll the
    // page and cancel the drag; only a touch that starts on the handle is kept from scrolling.
    this.shadowRoot.addEventListener("touchstart", (ev) => ev.target.closest?.(".handle") && ev.preventDefault(), { passive: false });
    this.shadowRoot.addEventListener("change", (ev) => this.onChange(ev));
    // From auto the slider sits on the lowest speed, and picking that fires no change (nor, on a
    // touch screen, a click), so letting go of it sends the speed unless change just did.
    this.shadowRoot.addEventListener("pointerup", (ev) => {
      const t = ev.target;
      // A disabled slider (AC off) still gets pointerup.
      if (t.dataset?.action !== "fan-speed" || t.disabled) return;
      setTimeout(() => {
        const sent = Date.now() - (this.fanSentAt ?? 0) < 1000;
        if (!sent && this._hass.states[AC]?.attributes.fan_mode === "auto") this.setSpeed(t);
      }, 150);
    });
    this.resized = new ResizeObserver(() => this.drawRoom());
    // What was tapped and not yet reported by HA, by control (see send()).
    this.pending = new Map();
  }

  connectedCallback() {
    this.resized.observe(this);
    // The room's view moves everything on the plan, so it is drawn again on it.
    room3d().then((room) => {
      this.room3d = room;
      if (this._hass) this.render();
    }).catch((err) => console.warn("frequent-card: no 3D room", err));
  }

  disconnectedCallback() {
    this.resized.disconnect();
  }

  get view() {
    return this.room3d ?? FLAT;
  }

  // A render replaces the plan's box, so the canvas moves into the new one; it keeps its picture,
  // so it is drawn again only when its size or the AC changes.
  drawRoom() {
    const box = this.shadowRoot.querySelector(".room3d");
    if (!this.room3d || !box || !box.clientWidth) return;
    if (this.room3d.canvas.parentNode !== box) box.replaceChildren(this.room3d.canvas);
    const states = this._hass.states;
    const shown = {
      acOn: this.acOn(),
      spots: Object.keys(SPOTS).filter((k) => states[`switch.air_zones_${k}`]?.state === "on"),
    };
    const look = JSON.stringify([box.clientWidth, window.devicePixelRatio, shown]);
    if (look !== this.room3d.look) {
      this.room3d.look = look;
      this.room3d.draw(box.clientWidth, shown);
    }
    this.shadowRoot.querySelector(".plan-box").classList.add("solid");
  }

  setConfig(config) {
    this.config = config;
  }

  getCardSize() {
    return 12;
  }

  set hass(hass) {
    this._hass = hass;
    // Only the entities the card shows: a render resets the fan slider mid-drag.
    const key = this.watched().map((id) => {
      const s = hass.states[id];
      return s ? `${s.state}|${s.last_updated}` : "";
    }).join(",");
    if (key !== this.key) {
      this.key = key;
      // A render mid-drag would drop the stream being dragged; it waits for the drop.
      if (this.drag) this.drag.stale = true;
      else this.render();
    }
  }

  watched() {
    return [AC, STATUS, AUTOMATION, COMFORT, ROOM_TEMP, PUMP, ...LIGHTS.map((l) => l.entity), ...AWAY.filter((a) => a.entity).map((a) => a.entity),
      ...Object.keys(SPOTS).map((k) => `switch.air_zones_${k}`)];
  }

  // Sends `calls` ([domain, service, data] each) and marks `key` pending until `done()` holds. The
  // same tap again while it is pending is ignored, so nothing is sent twice; a different one
  // replaces it, as does any new one in `group` (one of several to pick). A call HA refuses, or a
  // state that doesn't arrive in `wait`, is said in a notice.
  send(key, label, done, calls, { group, wait = WAIT.other } = {}) {
    const sig = JSON.stringify(calls);
    if (this.pending.get(key)?.sig === sig) return;
    for (const k of this.pending.keys()) if (k === key || (group && k.startsWith(group))) this.pending.delete(k);
    const entry = { label, done, sig, at: Date.now(), until: Date.now() + wait };
    if (!done()) this.pending.set(key, entry);
    for (const [domain, service, data] of calls) {
      Promise.resolve(this._hass.callService(domain, service, data)).catch((err) => {
        if (this.pending.get(key) === entry) this.pending.delete(key);
        this.notice(`${label} failed: ${err?.message ?? err}`);
      });
    }
    setTimeout(() => this.paint(), SHOW_AFTER);
    setTimeout(() => this.paint(), wait + 50);
    this.paint();
  }

  notice(text) {
    this.toast = { text, until: Date.now() + NOTICE_MS };
    setTimeout(() => this.paint(), NOTICE_MS + 50);
    this.paint();
  }

  // Drops what has arrived or timed out, then marks every control (data-pk) with a pending key, or
  // a key under it ("aim" for "aim:V"), without a render: a render resets the fan slider mid-drag.
  paint() {
    if (!this._hass) return;
    const now = Date.now();
    for (const [key, p] of this.pending) {
      if (p.done()) this.pending.delete(key);
      else if (now >= p.until) {
        this.pending.delete(key);
        this.notice(`${p.label} didn't respond`);
      }
    }
    const shown = [...this.pending].filter(([, p]) => now - p.at >= SHOW_AFTER).map(([k]) => k);
    for (const el of this.shadowRoot.querySelectorAll("[data-pk]")) {
      const pk = el.dataset.pk;
      const on = shown.some((k) => k === pk || k.startsWith(`${pk}:`));
      el.classList.toggle("pending", on);
      el.setAttribute("aria-busy", String(on));
    }
    const toast = this.shadowRoot.querySelector(".toast");
    if (toast) {
      const show = !!this.toast && now < this.toast.until;
      toast.textContent = show ? this.toast.text : "";
      toast.classList.toggle("show", show);
    }
  }

  state(id) {
    return this._hass.states[id]?.state;
  }

  switchTo(key, label, entity, want, domain = "switch") {
    this.send(key, label, () => this.state(entity) === want, [[domain, `turn_${want}`, { entity_id: entity }]]);
  }

  power(want) {
    this.send("power", "The AC", () => this.acOn() === want, [["climate", want ? "turn_on" : "turn_off", { entity_id: AC }]], { wait: WAIT.ac });
  }

  lightsTo(want) {
    this.send("lights", "The office lights", () => this.lightsOn() === want,
      [["light", want ? "turn_on" : "turn_off", { entity_id: LIGHTS.map((l) => l.entity) }]]);
  }

  fanTo(mode) {
    this.send(mode === "auto" ? "fan:auto" : "fan:speed", "The fan", () => this._hass.states[AC]?.attributes.fan_mode === mode,
      [["climate", "set_fan_mode", { entity_id: AC, fan_mode: mode }]], { group: "fan:", wait: WAIT.ac });
  }

  comfortTo(level) {
    this.send(`comfort:${level}`, "How cold", () => this.state(COMFORT) === level,
      [["select", "select_option", { entity_id: COMFORT, option: level }]], { group: "comfort:" });
  }

  levelTo(entity, level) {
    const name = LIGHTS.find((l) => l.entity === entity)?.name ?? "The light";
    this.send(`level:${entity}:${level}`, `${name}'s light`, () => this.level(entity) === level,
      [level === "off" ? ["light", "turn_off", { entity_id: entity }] : ["light", "turn_on", { entity_id: entity, brightness_pct: LEVELS[level] }]],
      { group: `level:${entity}:` });
  }

  // A light's step: off, dim or bright.
  level(entity) {
    const st = this._hass.states[entity];
    const pct = st?.state === "on" ? Math.round(((st.attributes.brightness ?? 255) / 255) * 100) : 0;
    return !pct ? "off" : pct <= DIM_UPTO ? "dim" : "bright";
  }

  onClick(ev) {
    const t = ev.target.closest("[data-action]");
    if (!t) return;
    const d = t.dataset;
    switch (d.action) {
      case "all-power": return this.allPower();
      case "pump": return this.pump();
      case "confirm-yes": { const run = this.confirming.run; this.confirming = null; this.render(); return run(); }
      case "confirm-no": this.confirming = null; return this.render();
      case "spot": {
        const id = `switch.air_zones_${d.spot}`;
        return this.switchTo(`spot:${d.spot}`, SPOTS[d.spot].name, id, this.state(id) === "on" ? "off" : "on");
      }
      case "power": return this.power(!this.acOn());
      case "auto": return this.switchTo("auto", "The automation", AUTOMATION, this.state(AUTOMATION) === "on" ? "off" : "on");
      case "fan": return this.fanTo(d.mode);
      case "comfort": return this.comfortTo(d.comfort);
      case "swing": {
        // Swing on an axis is its 0; off goes back to the middle of it.
        const [v, h] = this.aim();
        return this.aimAt(d.axis === "V" ? (v ? 0 : 3) : v, d.axis === "H" ? (h ? 0 : 3) : h);
      }
      case "level": return this.levelTo(d.entity, d.level);
      // On without a level: light_memory brings each back as it was last set.
      case "lights": return this.lightsTo(!this.lightsOn());
      case "away": return this.setAway(d.mode);
    }
  }

  // The AC's louver positions; a mode the drawings don't know (not V/H 0–5) is drawn at the middle.
  aim() {
    const attrs = this._hass.states[AC]?.attributes ?? {};
    const aim = [attrs.swing_mode, attrs.swing_horizontal_mode].map((m) => (m && known(m) ? Number(m.slice(1)) : 3));
    // A dropped aim stays drawn until HA reports it, for at most 15 s, so the air doesn't jump back.
    const sent = this.sent;
    if (sent && Date.now() < sent.until && sent.aim.join() !== aim.join()) return sent.aim;
    this.sent = null;
    return aim;
  }

  // Sends only the axes that change: each is its own call, and the AC answers each.
  aimAt(v, h) {
    const [cv, ch] = this.aim();
    this.sent = { aim: [v, h], until: Date.now() + 15000 };
    const axis = (key, attr, service, mode) => this.send(`aim:${key}`, "The louvers", () => this._hass.states[AC]?.attributes[attr] === mode,
      [["climate", service, { entity_id: AC, [attr]: mode }]], { wait: WAIT.ac });
    if (v !== cv) axis("V", "swing_mode", "set_swing_mode", `V${v}`);
    if (h !== ch) axis("H", "swing_horizontal_mode", "set_swing_horizontal_mode", `H${h}`);
  }

  // Dragging the air's landing point snaps it to the nearest louver position and sends it on drop.
  // It starts only once the pointer moves: a tap on the handle goes to whatever is under it.
  dragStart(ev) {
    const handle = ev.target.closest?.(".handle");
    if (!handle || !this.acOn()) return;
    ev.preventDefault();
    handle.setPointerCapture(ev.pointerId);
    const svg = handle.ownerSVGElement;
    this.drag = { id: ev.pointerId, svg, handle, air: svg.querySelector(".air"), from: [ev.clientX, ev.clientY], moved: false };
  }

  dragMove(ev) {
    const drag = this.drag;
    if (!drag || ev.pointerId !== drag.id) return;
    if (!drag.moved && Math.hypot(ev.clientX - drag.from[0], ev.clientY - drag.from[1]) < 6) return;
    drag.moved = true;
    drag.svg.classList.add("dragging");
    const p = new DOMPoint(ev.clientX, ev.clientY).matrixTransform(drag.svg.getScreenCTM().inverse());
    const [px, py] = this.view.floor([p.x, p.y], LAND_Y);
    const x = Math.min(Math.max(px, 0), PLAN[0]);
    const y = Math.min(Math.max(py, 0), PLAN[1]);
    drag.aim = nearest([x, y]);
    const { air, handle } = drag;
    const at = landing(...drag.aim);
    air.classList.remove("sweep");
    for (const path of air.querySelectorAll("path")) path.setAttribute("d", curve(this.view, at));
    air.querySelectorAll("animate").forEach((a) => a.remove());
    for (const e of air.querySelectorAll("ellipse")) for (const [k, v] of Object.entries(ring(this.view, at))) e.setAttribute(k, v.toFixed(2));
    handle.setAttribute("transform", `translate(${fixed(this.view.at(at, LAND_Y))})`);
  }

  dragEnd(ev, drop) {
    const drag = this.drag;
    if (!drag || ev.pointerId !== drag.id) return;
    this.drag = null;
    if (!drag.moved) {
      // A tap: the spot or AC under the handle gets it.
      const under = this.shadowRoot.elementsFromPoint(ev.clientX, ev.clientY).find((el) => !el.closest(".handle") && el.closest("[data-action]"));
      if (drag.stale) this.render();
      if (drop && under) this.onClick({ target: under });
      return;
    }
    if (drop) this.aimAt(...drag.aim);
    this.render();
  }

  setSpeed(input) {
    const speeds = (this._hass.states[AC]?.attributes.fan_modes ?? FANS).filter((m) => !["off", "auto"].includes(m));
    this.fanTo(speeds[Number(input.value)]);
  }

  onChange(ev) {
    const t = ev.target;
    if (t.dataset.action === "fan-speed") {
      this.fanSentAt = Date.now();
      this.setSpeed(t);
    }
  }

  // Off takes the office lights with it; on brings back only the AC.
  allPower() {
    if (!this.acOn()) return this.power(true);
    this.power(false);
    if (this.lightsOn()) this.lightsTo(false);
  }

  // Stopping the pump early, or filling a tank that was filled in the last day, is asked first.
  async pump() {
    if (this.pending.has("pump")) return;
    if (this._hass.states[PUMP]?.state === "on") {
      return this.ask("Turn off the water pump?", "The tank may not be full yet.", "Turn off", () => this.pumpTo("off"));
    }
    let ran;
    try {
      ran = await this.lastPumpRun();
    } catch {
      return this.ask("Turn on the water pump?", "Couldn't check when it last ran.", "Turn on", () => this.pumpTo("on"));
    }
    if (!ran) return this.pumpTo("on");
    const when = ran.toDateString() === new Date().toDateString() ? `today at ${clock(ran)}` : `yesterday at ${clock(ran)}`;
    this.ask("Run the water pump again?", `It already ran ${when}. The tank is probably still full.`, "Turn on", () => this.pumpTo("on"));
  }

  pumpTo(want) {
    this.switchTo("pump", "The water pump", PUMP, want);
  }

  // When the pump last started in the past 24 hours, or null.
  async lastPumpRun() {
    const start = new Date(Date.now() - 24 * 3600 * 1000);
    const res = await this._hass.callWS({ type: "history/history_during_period", start_time: start.toISOString(),
      entity_ids: [PUMP], minimal_response: true, no_attributes: true, significant_changes_only: false });
    const runs = (res[PUMP] ?? []).filter((e) => e.s === "on");
    return runs.length ? new Date(Math.max(start.getTime(), runs.at(-1).lu * 1000)) : null;
  }

  ask(title, text, yes, run) {
    this.confirming = { title, text, yes, run };
    this.render();
  }

  lightsOn() {
    return LIGHTS.some((l) => this._hass.states[l.entity]?.state === "on");
  }

  // The away mode showing: the widest one on, else home.
  away() {
    return AWAY.findLast((a) => a.entity && this._hass.states[a.entity]?.state === "on")?.key ?? "home";
  }

  setAway(key) {
    const modes = AWAY.filter((m) => m.entity).map((a) => [a.entity, a.key === key ? "on" : "off"]);
    const calls = modes.filter(([id, want]) => this.state(id) !== want).map(([id, want]) => ["input_boolean", `turn_${want}`, { entity_id: id }]);
    this.send(`away:${key}`, AWAY.find((a) => a.key === key).name, () => modes.every(([id, want]) => this.state(id) === want), calls, { group: "away:" });
  }

  acOn() {
    const s = this._hass.states[AC]?.state;
    return !!s && !["off", "unavailable", "unknown"].includes(s);
  }

  statusLine(status, ac) {
    const a = status?.attributes ?? {};
    const names = (a.targets ?? []).map((t) => SPOTS[t === "bed_sleep" ? "bed" : t].name);
    switch (status?.state) {
      case "ac_off": return ac?.state === "unavailable" ? "AC unreachable" : "AC is off";
      case "paused": return "Automation off · you're steering";
      case "holding": return `Keeping your change until ${clock(a.hold_until)}`;
      case "idle": return "No spot needs air";
      case "aimed": return `Cooling ${names[0]}${a.asleep_since ? (a.fan !== "high" ? " · gentle" : " · asleep") : ""}`;
      case "sweeping": return `Sweeping ${names.join(" → ")}`;
      default: return "Air zones not loaded";
    }
  }

  // The air from the AC to where it lands: an animated stream, a landing ring and the handle to
  // drag it by. A swinging axis sweeps the stream across its row or column.
  air(fan) {
    const view = this.view;
    const [v, h] = this.aim();
    const steps = (n) => (n ? [n] : [1, 2, 3, 4, 5, 4, 3, 2]);
    const vs = steps(v);
    const hs = steps(h);
    const frames = Array.from({ length: Math.max(vs.length, hs.length) }, (_, i) => landing(vs[i % vs.length], hs[i % hs.length]));
    const at = landing(v, h);
    const path = curve(view, at);
    const sweep = frames.length > 1;
    const loop = [...frames, frames[0]];
    const anim = (attr, values) => (sweep ? `<animate attributeName="${attr}" dur="${frames.length * 1.4}s" repeatCount="indefinite" values="${values.join(";")}"/>` : "");
    const d = anim("d", loop.map((p) => curve(view, p)));
    const width = { low: 0.6, medium: 0.9, high: 1.3 }[fan] ?? 1;
    const rings = loop.map((p) => ring(view, p));
    const landed = ring(view, at);
    const ringEl = `<ellipse ${Object.entries(landed).map(([k, n]) => `${k}="${n.toFixed(2)}"`).join(" ")}>${Object.keys(landed).map((k) => anim(k, rings.map((r) => r[k].toFixed(2)))).join("")}</ellipse>`;
    const grid = AIMS.map((a) => view.at(landing(...a), LAND_Y)).map(([x, y]) => `<circle cx="${x.toFixed(2)}" cy="${y.toFixed(2)}" r=".7"/>`).join("");
    return `<g class="grid">${grid}</g>
      <g class="air ${fan === "low" ? "slow" : ""} ${sweep ? "sweep" : ""}" style="--w:${width}">
        <path d="${path}">${d}</path><path d="${path}" class="b">${d}</path><path d="${path}" class="c">${d}</path>${ringEl}</g>
      <g class="handle" data-pk="aim" transform="translate(${fixed(view.at(at, LAND_Y))})" role="slider" aria-label="Drag to aim the air"><circle class="hit" r="7"/><circle class="knob" r="2.4"/></g>`;
  }

  plan(states) {
    const view = this.view;
    const on = this.acOn();
    const fan = states[AC]?.attributes.fan_mode;
    const spots = Object.entries(SPOTS).map(([k, s]) => {
      const active = states[`switch.air_zones_${k}`]?.state === "on";
      const [x, y, w, h] = s.rect;
      // The name sits on the floor along the spot's edge nearest the camera, clear of the air.
      const [lx, ly] = [view.at([x + w / 2, y]), view.at([x + w / 2, y + h])].reduce((a, b) => (b[1] > a[1] ? b : a));
      return `<g class="spot ${active ? "on" : ""}" data-action="spot" data-spot="${k}" data-pk="spot:${k}" role="button" aria-label="${s.name}" aria-pressed="${active}">
        ${polygon(outline(view, s.rect, 0, SPOT_H))}
        <text x="${lx.toFixed(2)}" y="${(ly - 1.2).toFixed(2)}">${s.name}</text></g>`;
    }).join("");
    const air = on ? this.air(fan) : "";
    const ac = outline(view, AC_RECT, AC_Y, AC_TOP);
    const [[, acRight], [acTop, acBottom]] = bounds(ac);
    // Marked solid as it is built once the room is drawn, so the flat outlines never flash in.
    return `<div class="plan-box ${this.room3d ? "solid" : ""}"><div class="room3d"></div>
      <svg class="plan" viewBox="0 0 ${PLAN[0]} ${(PLAN[0] / view.aspect).toFixed(2)}" role="img" aria-label="Office plan">
      <rect class="room" x="1" y="1" width="${PLAN[0] - 2}" height="${PLAN[1] - 2}" rx="1.5"/>
      ${spots}
      <g class="ac ${on ? "on" : ""}" data-action="power" data-pk="power" role="button" aria-label="AC power">${polygon(ac)}
        <text x="${(acRight + 1.5).toFixed(2)}" y="${((acTop + acBottom) / 2 + 1).toFixed(2)}">AC</text></g>
      ${air}
    </svg></div>`;
  }

  // The bar under the room, beside the AC: fan, how cold, swing, then the automation.
  bar(states) {
    const on = this.acOn();
    const attrs = states[AC]?.attributes ?? {};
    const auto = states[AUTOMATION]?.state === "on";
    const [v, h] = this.aim();
    // The AC's controls are disabled while it is off.
    const off = on ? "" : "disabled";
    const swing = (axis, value, label) =>
      `<button class="chip icon ${value === 0 ? "sel" : ""}" data-action="swing" data-axis="${axis}" data-pk="aim:${axis}" aria-pressed="${value === 0}" aria-label="Swing ${label}" title="Swing ${label}" ${off}>${swingIcon(axis)}</button>`;
    // The slider runs through the AC's speeds; auto sits beside it, as it is not a speed.
    const speeds = (attrs.fan_modes ?? FANS).filter((m) => !["off", "auto"].includes(m));
    const fanAuto = attrs.fan_mode === "auto";
    const speed = speeds.indexOf(attrs.fan_mode);
    const fan = `<div class="fan ${fanAuto ? "auto" : ""}">
          <div class="slider" data-pk="fan:speed"><input type="range" min="0" max="${speeds.length - 1}" step="1" value="${Math.max(speed, 0)}" data-action="fan-speed" aria-label="Fan speed" ${off}>
            <div class="ticks">${speeds.map((m) => `<span class="${m === attrs.fan_mode ? "sel" : ""}">${m}</span>`).join("")}</div></div>
          <button class="chip ${fanAuto ? "sel" : ""}" data-action="fan" data-mode="auto" data-pk="fan:auto" ${off}>Auto</button></div>`;
    // Picked while the AC is off, it is sent when the AC comes on.
    const comfort = states[COMFORT];
    const level = `<div class="comfort" role="radiogroup" aria-label="How cold">${COMFORTS.map((c) => {
      const sel = comfort?.state === c.key;
      return `<button class="${c.key} ${sel ? "sel" : ""}" data-action="comfort" data-comfort="${c.key}" data-pk="comfort:${c.key}" role="radio" aria-checked="${sel}"
        ${comfort && comfort.state !== "unavailable" ? "" : "disabled"}><b>${c.name}</b><small>${c.degrees}°</small></button>`;
    }).join("")}</div>`;
    return `<div class="bar">
      ${fan}
      ${level}
      <div class="tools">
        ${swing("V", v, "up and down")}${swing("H", h, "left and right")}
        <span class="gap"></span>
        <button class="automation ${auto ? "on" : ""}" data-action="auto" data-pk="auto" role="switch" aria-checked="${auto}" aria-label="Automation">${ICON.auto}<i></i></button>
      </div>
    </div>`;
  }

  render() {
    // The SVG being dragged is replaced, so a drag in progress ends here, sending nothing.
    this.drag = null;
    const states = this._hass.states;
    const ac = states[AC];
    const status = states[STATUS];
    const room = Number(states[ROOM_TEMP]?.state);
    const on = this.acOn();
    const pump = states[PUMP];
    const ask = this.confirming;
    const attrs = ac?.attributes ?? {};
    this.shadowRoot.innerHTML = `<style>${CSS}</style>
      <div class="page" style="--aspect:${this.view.aspect.toFixed(4)}">
        <header>
          <div>
            <h1>${Number.isFinite(room) ? `${room.toFixed(1)}°` : "—"}<small>office</small></h1>
            <p class="status">${escape(this.statusLine(status, ac))}</p>
          </div>
          <div class="head-right">
            <div class="head-button">
              <button class="power pump ${pump?.state === "on" ? "on" : ""}" data-action="pump" data-pk="pump" aria-label="Water pump" ${pump && pump.state !== "unavailable" ? "" : "disabled"}>${ICON.pump}</button>
              <span class="setpoint">${pump?.state === "on" ? `Pump till ${clock(new Date(new Date(pump.last_changed).getTime() + PUMP_MINUTES * 60000))}` : "Pump"}</span>
            </div>
            <div class="head-button">
              <button class="power ${on ? "on" : ""}" data-action="all-power" data-pk="power" aria-label="AC and office lights power">${ICON.power}</button>
              <span class="setpoint">${on && attrs.temperature != null ? `${attrs.temperature}° set` : "off"}</span>
            </div>
          </div>
        </header>
        <section class="plan-wrap"><div class="frame">${this.plan(states)}${this.bar(states)}</div>
          <p class="hint">${states[AUTOMATION]?.state === "on" ? "Tap a spot to cool it, drag the air to aim it — your aim holds for an hour."
            : "Tap a spot to cool it, drag the air to aim it, tap the AC to switch it."}</p></section>
        <div class="side">${this.lightsHtml(states)}${this.awayHtml()}</div>
      </div>
      ${ask ? `<div class="scrim" data-action="confirm-no"><div class="dialog" data-action="dialog" role="alertdialog" aria-modal="true" aria-label="${escape(ask.title)}">
        <h2>${escape(ask.title)}</h2><p>${escape(ask.text)}</p>
        <div class="actions"><button data-action="confirm-no">Cancel</button><button class="yes" data-action="confirm-yes">${escape(ask.yes)}</button></div>
      </div></div>` : ""}
      <div class="toast" role="status" aria-live="polite"></div>`;
    this.drawRoom();
    this.paint();
  }

  // The office lights in one panel: each light off, dim or bright, and both on or off at once.
  lightsHtml(states) {
    const rows = LIGHTS.map(({ entity, name }) => {
      const st = states[entity];
      const gone = !st || st.state === "unavailable";
      const pct = st?.state === "on" ? Math.round(((st.attributes.brightness ?? 255) / 255) * 100) : 0;
      const level = this.level(entity);
      const rgb = lightColor(st);
      const steps = ["off", "dim", "bright"].map((k) => `<button class="${k} ${k === level ? "sel" : ""}" data-action="level" data-entity="${entity}" data-level="${k}" data-pk="level:${entity}:${k}"
        aria-pressed="${k === level}" ${gone ? "disabled" : ""}>${k[0].toUpperCase() + k.slice(1)}</button>`).join("");
      return `<div class="row ${level} ${gone ? "gone" : ""}" style="${rgb ? `--glow:rgb(${rgb.join(",")})` : ""}">
        <div class="name"><i></i><b>${name}</b><small>${gone ? "Unavailable" : pct ? `${pct}%` : "Off"}</small></div>
        <div class="steps" role="group" aria-label="${name}">${steps}</div></div>`;
    }).join("");
    const on = LIGHTS.filter((l) => states[l.entity]?.state === "on").map((l) => l.name);
    return `<section class="card lights ${on.length ? "on" : ""}">
      <div class="card-head"><div><h2>Office lights</h2><small>${on.length ? `${on.join(" and ")} on` : "All off"}</small></div>
        <button class="power ${on.length ? "warm" : ""}" data-action="lights" data-pk="lights" aria-label="All office lights">${ICON.power}</button></div>
      ${rows}</section>`;
  }

  awayHtml() {
    const away = this.away();
    return `<section class="card away" role="radiogroup" aria-label="Away mode">${AWAY.map((a) => `<button class="mode ${a.key} ${a.key === away ? "sel" : ""}"
      data-action="away" data-mode="${a.key}" data-pk="away:${a.key}" role="radio" aria-checked="${a.key === away}"><i>${ICON[a.key]}</i><b>${a.name}</b><span class="dot"></span></button>`).join("")}</section>`;
  }
}

const CSS = `
  :host {
    --bg: #11111b; --glass: rgba(30,30,46,.78); --line: rgba(205,214,244,.08); --ink: #cdd6f4; --muted: #7f849c;
    --warm: #fab387; --cool: #74c7ec;
    display: block; background: radial-gradient(120% 70% at 50% 20%, #1e1e2e 0%, var(--bg) 70%); color: var(--ink);
    font: 14px/1.4 Inter, ui-sans-serif, system-ui, -apple-system, "Segoe UI", sans-serif; -webkit-font-smoothing: antialiased;
    min-height: calc(100dvh - var(--header-height, 56px));
  }
  * { box-sizing: border-box; }
  button { font: inherit; color: inherit; background: none; border: 0; cursor: pointer; padding: 0; }
  button:disabled { opacity: .35; cursor: default; }
  .page { max-width: 1180px; margin: 0 auto; padding: 20px 16px 32px; display: grid; gap: 14px;
    grid-template-columns: minmax(0, 1fr); grid-template-areas: "head" "plan" "side"; }
  header { grid-area: head; display: flex; justify-content: space-between; align-items: flex-start; }
  h1 { margin: 0; font-size: 44px; font-weight: 300; letter-spacing: -.03em; line-height: 1; font-variant-numeric: tabular-nums; }
  h1 small { font-size: 13px; color: var(--muted); letter-spacing: 0; margin-left: 8px; font-weight: 400; }
  .status { margin: 10px 0 0; color: var(--cool); font-size: 14px; }
  .head-right { display: flex; gap: 14px; }
  .head-button { display: grid; justify-items: center; gap: 6px; }
  .power.pump.on { background: #89b4fa; border-color: #89b4fa; }
  .scrim { position: fixed; inset: 0; z-index: 10; background: rgba(0,0,0,.55); display: grid; place-items: center; padding: 16px; }
  .dialog { width: min(360px, 100%); background: #1e1e2e; border: 1px solid var(--line); border-radius: 16px; padding: 20px; box-shadow: 0 20px 60px rgba(0,0,0,.5); }
  .dialog h2 { margin: 0 0 6px; font-size: 17px; font-weight: 600; }
  .dialog p { margin: 0 0 18px; color: var(--muted); }
  .actions { display: flex; justify-content: flex-end; gap: 8px; }
  .actions button { padding: 10px 16px; border-radius: 10px; border: 1px solid var(--line); color: var(--ink); }
  .actions .yes { background: var(--cool); border-color: var(--cool); color: #11111b; }
  .power { width: 52px; height: 52px; border-radius: 50%; border: 1px solid var(--line); background: var(--glass); display: grid; place-items: center; color: var(--muted); }
  .power svg { width: 24px; }
  .power.on { color: #11111b; background: var(--cool); border-color: var(--cool); box-shadow: 0 0 24px rgba(116,199,236,.35); }
  .setpoint { font-size: 12px; color: var(--muted); white-space: nowrap; }
  .plan-wrap { grid-area: plan; }
  .frame { background: var(--glass); border: 1px solid var(--line); border-radius: 16px; overflow: hidden; }
  .plan-box { position: relative; aspect-ratio: var(--aspect); overflow: hidden; }
  .room3d canvas { width: 100%; height: 100%; display: block; }
  .plan { position: absolute; inset: 0; width: 100%; height: 100%; }
  .room { fill: rgba(205,214,244,.015); stroke: #45475a; stroke-width: .6; }
  .solid .room { display: none; }
  .spot polygon { fill: rgba(116,199,236,0); stroke: rgba(205,214,244,.07); stroke-width: .3; stroke-dasharray: 1.2 1; stroke-linejoin: round; transition: fill .3s, stroke .3s; }
  /* With the room drawn, the furniture itself turns from grey to colour; the outlines are only for the flat plan. */
  .solid .spot polygon { stroke: none; }
  .spot text, .ac text { fill: var(--muted); font-size: 2.6px; font-weight: 500; letter-spacing: .02em; pointer-events: none;
    paint-order: stroke; stroke: rgba(17,17,27,.85); stroke-width: .8px; stroke-linejoin: round; }
  .ac text { font-size: 2.2px; }
  .spot text { text-anchor: middle; }
  .spot { cursor: pointer; }
  .plan-box:not(.solid) .spot.on polygon { fill: rgba(116,199,236,.10); stroke: var(--cool); stroke-dasharray: none; stroke-width: .4; }
  .spot.on text { fill: var(--cool); }
  .ac polygon { fill: transparent; cursor: pointer; }
  .ac.on text { fill: var(--cool); }
  .air { pointer-events: none; }
  .air path { fill: none; stroke: var(--cool); stroke-width: calc(var(--w) * 1px); stroke-linecap: round; stroke-dasharray: 2 5; opacity: .85; animation: flow 1.1s linear infinite; }
  .air path.b { opacity: .45; transform: translate(-1.5px, 1px); animation-delay: -.4s; }
  .air path.c { opacity: .3; transform: translate(1.5px, -1px); animation-delay: -.8s; }
  .air.slow path { animation-duration: 2.6s; }
  .handle { cursor: grab; touch-action: none; }
  .dragging .handle { cursor: grabbing; }
  .handle .hit { fill: transparent; }
  .handle .knob { fill: var(--ink); stroke: var(--cool); stroke-width: .6; filter: drop-shadow(0 0 1.2px rgba(116,199,236,.9)); }
  .grid circle { fill: var(--ink); opacity: 0; transition: opacity .2s; pointer-events: none; }
  .dragging .grid circle { opacity: .35; }
  /* The bar's buttons are all 40px tall, and every control is centred on the slider's track. */
  .bar { display: flex; flex-wrap: wrap; align-items: center; gap: 10px 14px; padding: 12px 14px; border-top: 1px solid var(--line); }
  .bar .fan { flex: 1 1 260px; }
  .comfort { flex: 1 1 250px; display: grid; grid-template-columns: repeat(3, 1fr); padding: 3px; border-radius: 999px; background: #181825; border: 1px solid var(--line); }
  .comfort button { height: 34px; border-radius: 999px; color: var(--muted); display: flex; align-items: center; justify-content: center; gap: 5px; transition: background .2s, color .2s; }
  .comfort b { font-weight: 500; font-size: 13px; }
  .comfort small { font-size: 11px; font-variant-numeric: tabular-nums; opacity: .8; }
  .comfort button { --c: var(--cool); } .comfort .cold { --c: #89b4fa; } .comfort .normal { --c: #94e2d5; }
  .comfort .sel { background: var(--c); color: #11111b; box-shadow: 0 6px 18px -8px var(--c); }
  .tools { display: flex; align-items: center; gap: 8px; flex: 1 1 auto; }
  .tools .gap { flex: 1; }
  .chip.icon { width: 40px; height: 40px; padding: 0; display: grid; place-items: center; }
  .chip.icon svg { width: 22px; }
  .chip.icon .louver { width: 24px; height: 24px; }
  .automation { height: 40px; padding: 0 6px 0 10px; border-radius: 999px; border: 1px solid var(--line); display: flex; align-items: center; gap: 8px; color: var(--muted); }
  .automation svg { width: 20px; }
  .automation i { width: 36px; height: 22px; border-radius: 999px; background: #313244; position: relative; transition: background .2s; }
  .automation i::after { content: ""; position: absolute; top: 3px; left: 3px; width: 16px; height: 16px; border-radius: 50%; background: #a6adc8; transition: transform .2s, background .2s; }
  .automation.on { color: var(--cool); border-color: rgba(116,199,236,.4); }
  .automation.on i { background: rgba(116,199,236,.35); } .automation.on i::after { transform: translateX(14px); background: var(--cool); }
  .air ellipse { fill: rgba(116,199,236,.18); stroke: var(--cool); stroke-width: .3; animation: land 2s ease-out infinite; transform-box: fill-box; transform-origin: center; }
  @keyframes flow { to { stroke-dashoffset: -14; } }
  @keyframes land { from { transform: scale(.6); opacity: 1; } to { transform: scale(1.5); opacity: 0; } }
  @media (prefers-reduced-motion: reduce) { .air path, .air ellipse { animation: none; } }
  .hint { color: var(--muted); font-size: 12px; margin: 8px 2px 0; }
  .louver { width: 28px; height: 28px; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }
  .louver rect { fill: currentColor; stroke: none; opacity: .5; }
  .fan { display: flex; align-items: center; gap: 12px; }
  /* As much room above the track as the speeds take below it, so the track is the slider's middle. */
  .slider { flex: 1; min-width: 0; --ticks: 17px; padding-top: var(--ticks); }
  .slider input { display: block; width: 100%; margin: 4px 0; accent-color: var(--cool); }
  .fan.auto .slider input { accent-color: var(--muted); opacity: .5; }
  .ticks { display: flex; justify-content: space-between; height: var(--ticks); color: var(--muted); font-size: 12px; text-transform: capitalize; }
  .ticks span.sel { color: var(--cool); }
  .chip { height: 40px; padding: 0 14px; border-radius: 999px; border: 1px solid var(--line); color: var(--muted); font-size: 13px; }
  .chip.sel { color: #11111b; background: var(--cool); border-color: var(--cool); }
  .side { grid-area: side; display: grid; gap: 14px; align-content: start; }
  .card { background: var(--glass); border: 1px solid var(--line); border-radius: 20px; }
  .lights { position: relative; overflow: hidden; padding: 18px; display: grid; gap: 18px; transition: box-shadow .3s; }
  .lights.on { box-shadow: 0 24px 60px -28px rgba(250,179,135,.5); }
  .lights.on::before { content: ""; position: absolute; inset: 0; pointer-events: none; background: radial-gradient(80% 60% at 100% 0%, rgba(250,179,135,.14), transparent 70%); }
  .card-head { position: relative; display: flex; justify-content: space-between; align-items: center; }
  .card-head h2 { margin: 0; font-size: 18px; font-weight: 500; }
  .card-head small { color: var(--muted); font-size: 13px; }
  .power.warm { color: #11111b; background: var(--warm); border-color: var(--warm); box-shadow: 0 0 24px rgba(250,179,135,.4); }
  .row { position: relative; display: grid; gap: 10px; padding-top: 16px; border-top: 1px solid var(--line); }
  .row .name { display: flex; align-items: center; gap: 10px; }
  .row .name i { width: 10px; height: 10px; border-radius: 50%; background: #45475a; transition: background .3s, box-shadow .3s; }
  .row:not(.off) .name i { background: var(--glow); box-shadow: 0 0 8px var(--glow); }
  .row.bright .name i { box-shadow: 0 0 14px var(--glow); }
  .row .name b { flex: 1; font-weight: 500; font-size: 15px; }
  .row .name small { color: var(--muted); font-variant-numeric: tabular-nums; }
  .row:not(.off) .name small { color: var(--glow); }
  .row.gone { opacity: .45; }
  .steps { display: grid; grid-template-columns: repeat(3, 1fr); padding: 4px; border-radius: 14px; background: #181825; border: 1px solid var(--line); }
  .steps button { height: 40px; border-radius: 10px; color: var(--muted); font-weight: 500; transition: background .2s, color .2s; }
  .steps .off.sel { background: #313244; color: var(--ink); }
  .steps .dim.sel { background: color-mix(in srgb, var(--glow) 45%, #181825); color: #cdd6f4; }
  .steps .bright.sel { background: var(--glow); color: #11111b; box-shadow: 0 6px 20px -8px var(--glow); }
  .away { padding: 6px; display: grid; gap: 2px; }
  .mode { display: flex; align-items: center; gap: 12px; padding: 10px 12px; border-radius: 14px; text-align: left; --c: var(--cool); transition: background .2s; }
  .mode.me { --c: var(--warm); } .mode.we { --c: #f5c2e7; } .mode.none { --c: #f38ba8; }
  .mode i { width: 38px; height: 38px; border-radius: 12px; display: grid; place-items: center; background: #313244; color: var(--muted); transition: background .2s, color .2s; }
  .mode .line { width: 20px; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }
  .mode b { flex: 1; font-weight: 500; font-size: 15px; }
  .mode .dot { width: 20px; height: 20px; border-radius: 50%; border: 2px solid #45475a; display: grid; place-items: center; }
  .mode.sel { background: color-mix(in srgb, var(--c) 10%, transparent); box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--c) 40%, transparent); }
  .mode.sel i { background: var(--c); color: #11111b; }
  .mode.sel .dot { border-color: var(--c); }
  .mode.sel .dot::after { content: ""; width: 8px; height: 8px; border-radius: 50%; background: var(--c); }
  /* Waiting for HA to report a tap: a ring turns round the round buttons, a sheen runs across the
     others, the away dot spins and the plan's pieces get a running outline. */
  .power, .chip, .automation, .steps button, .mode, .comfort button { position: relative; }
  .chip, .automation, .steps button, .mode { overflow: hidden; }
  .pending { cursor: progress; }
  .power.pending::after { content: ""; position: absolute; inset: -5px; border-radius: 50%; border: 2px solid transparent;
    border-top-color: var(--cool); border-right-color: var(--cool); animation: spin .9s linear infinite; }
  .power.warm.pending::after { border-top-color: var(--warm); border-right-color: var(--warm); }
  button.pending:not(.power)::before { content: ""; position: absolute; inset: 0; border-radius: inherit; pointer-events: none;
    box-shadow: inset 0 0 0 1px rgba(116,199,236,.55); background: linear-gradient(100deg, transparent 30%, rgba(205,214,244,.2) 50%, transparent 70%) 0 0 / 250% 100%;
    animation: sheen 1.2s linear infinite; }
  .mode.pending .dot { border-color: var(--c); border-top-color: transparent; animation: spin .8s linear infinite; }
  .slider.pending input { animation: breathe .9s ease-in-out infinite alternate; }
  .spot.pending polygon, .solid .spot.pending polygon, .ac.pending polygon { stroke: var(--cool); stroke-width: .4; stroke-dasharray: 1.2 1; animation: march .8s linear infinite; }
  .spot.pending text, .ac.pending text, .handle.pending .knob { animation: breathe .9s ease-in-out infinite alternate; }
  @keyframes spin { to { transform: rotate(360deg); } }
  @keyframes sheen { from { background-position: 100% 0; } to { background-position: -150% 0; } }
  @keyframes breathe { from { opacity: 1; } to { opacity: .35; } }
  @keyframes march { to { stroke-dashoffset: -4.4; } }
  @media (prefers-reduced-motion: reduce) {
    .pending::before, .pending::after, .pending .dot, .pending input, .pending polygon, .pending text, .pending .knob { animation: none; }
    .slider.pending input, .spot.pending text, .ac.pending text, .handle.pending .knob { opacity: .5; }
  }
  .toast { position: fixed; left: 50%; bottom: 24px; z-index: 11; transform: translate(-50%, 16px); max-width: calc(100% - 32px);
    padding: 10px 16px; border-radius: 12px; background: #313244; color: var(--ink); border: 1px solid #f38ba8;
    box-shadow: 0 12px 40px rgba(0,0,0,.5); opacity: 0; pointer-events: none; transition: opacity .2s, transform .2s; }
  .toast.show { opacity: 1; transform: translate(-50%, 0); }
  @media (min-width: 900px) {
    /* The room takes the left column from the top, as tall as the screen allows; the header sits over the lights. */
    .page { max-width: 1240px; padding: 28px 32px 32px; gap: 18px 28px; align-items: start;
      grid-template-columns: min(calc((100dvh - 230px) * var(--aspect)), 64%) minmax(300px, 1fr);
      grid-template-rows: auto 1fr; grid-template-areas: "plan head" "plan side"; }
    h1 { font-size: 56px; }
  }`;

customElements.define("frequent-card", FrequentCard);
