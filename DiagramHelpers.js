// Shared helpers for the case diagrams — one implementation used by
// CaseDiagram.qml, CaseDiagramRidge.qml and any future layout. Both layouts
// expose the same theme properties (partFill, partLine, fanBlade, label) and
// the same thermometer tube constants; layout-specific values (coordinates,
// the L table) stay in the diagram files and are passed in. Canvas painters
// take ctx explicitly; host-backed resolvers take the panel root (the
// diagram's `host` property). Pure JS on purpose: no QML imports — QuickShell
// rejects a script import that contains them, and Qt isn't needed (parseColor
// below does the one colour parse).

// ---- pure value helpers --------------------------------------------------

// Heat → colour across 30–90°C: cool blue #7dcfff → hot red #f7768e, linear
// and clamped at both ends. Returns an "#rrggbb" string.
function dieColor(t) {
  var f = Math.max(0, Math.min(1, ((t || 0) - 30) / (90 - 30)))
  var r = Math.round(0x7d + (0xf7 - 0x7d) * f)
  var g = Math.round(0xcf + (0x76 - 0xcf) * f)
  var b = Math.round(0xff + (0x8e - 0xff) * f)
  return "#" + ((1 << 24) | (r << 16) | (g << 8) | b).toString(16).slice(1)
}

// Temperature readout: em dash for null/undefined, else rounded "NN°".
function fmtT(v) {
  return (v === null || v === undefined) ? "—" : Math.round(v) + "°"
}

// "#rrggbb" → {r, g, b} floats 0–1 — the shape the host's blendColor/hexColor
// read. Stands in for Qt.color, which isn't available inside a QuickShell
// script import.
function parseColor(s) {
  var n = parseInt(String(s).slice(1), 16)
  return { r: ((n >> 16) & 255) / 255,
           g: ((n >> 8) & 255) / 255,
           b: (n & 255) / 255 }
}

// ---- canvas painters (ctx passed explicitly) ------------------------------

function roundRect(ctx, x, y, w, h, r) {
  ctx.beginPath()
  ctx.moveTo(x + r, y)
  ctx.arcTo(x + w, y, x + w, y + h, r)
  ctx.arcTo(x + w, y + h, x, y + h, r)
  ctx.arcTo(x, y + h, x, y, r)
  ctx.arcTo(x, y, x + w, y, r)
  ctx.closePath()
}

function fillStroke(ctx, fill, line, lw) {
  ctx.fillStyle = fill
  ctx.fill()
  ctx.strokeStyle = line
  ctx.lineWidth = lw || 1.5
  ctx.stroke()
}

// 12px mono text; `color` falls back to the diagram's label colour.
function label(diagram, ctx, text, x, y, color, align) {
  ctx.fillStyle = color || diagram.label
  ctx.font = "12px monospace"
  ctx.textAlign = align || "left"
  ctx.textBaseline = "middle"
  ctx.fillText(text, x, y)
}

// Centred variant that measures only the numeric part (text before a
// trailing "°"), so the degree symbol doesn't push the digits left of the
// thermometer's centre. The ° hangs off to the right.
function tempTextCentred(ctx, text, cx, y, color) {
  ctx.fillStyle = color
  ctx.font = "12px monospace"
  ctx.textBaseline = "middle"
  ctx.textAlign = "left"
  var deg = text.endsWith("°")
  var core = deg ? text.slice(0, -1) : text
  ctx.fillText(text, cx - ctx.measureText(core).width / 2, y)
}

// Small vertical thermometer: glass tube + round bulb, coloured fill rising
// from the bulb. The fill scales to [tMin, tMax] °C (default 0–90) so each
// reading sits at a meaningful height. Tube/bulb sizes come from the
// layout's L table; the glass stroke is the diagram's partLine.
function thermometer(diagram, L, ctx, cx, topY, h, value, color, tMin, tMax) {
  var tw = L.thermoTubeW, br = L.thermoBulbR
  var bulbCy = topY + h + br
  var lo = tMin !== undefined ? tMin : 0
  var hi = tMax !== undefined ? tMax : 90
  var frac = 0
  if (value !== null && value !== undefined) {
    frac = (value - lo) / (hi - lo)
    if (frac < 0) frac = 0
    if (frac > 1) frac = 1
  }
  ctx.strokeStyle = diagram.partLine
  ctx.lineWidth = 1.5
  roundRect(ctx, cx - tw / 2, topY, tw, h + br, tw / 2)
  ctx.stroke()
  ctx.beginPath()
  ctx.arc(cx, bulbCy, br, 0, 2 * Math.PI)
  ctx.stroke()
  ctx.fillStyle = color
  ctx.beginPath()
  ctx.arc(cx, bulbCy, br - 1.5, 0, 2 * Math.PI)
  ctx.fill()
  var fillH = frac * h
  if (fillH > 1) ctx.fillRect(cx - (tw - 3) / 2, bulbCy - fillH, tw - 3, fillH + 2)
}

// Fan ring + hub + 5 blades, rotated by `angle` so the group spins.
// `bladeColor` lets the caller fade the blades with the fan channel's
// Ranges-tab range; falls back to the diagram's identity blue.
function fan(diagram, ctx, cx, cy, r, angle, bladeColor) {
  ctx.beginPath()
  ctx.arc(cx, cy, r, 0, 2 * Math.PI)
  fillStroke(ctx, diagram.partFill, diagram.partLine, 1.5)
  ctx.strokeStyle = bladeColor || diagram.fanBlade
  ctx.lineWidth = 2
  for (var b = 0; b < 5; b++) {
    var a = angle + b * (2 * Math.PI / 5) - Math.PI / 2
    ctx.beginPath()
    ctx.moveTo(cx + Math.cos(a) * r * 0.25, cy + Math.sin(a) * r * 0.25)
    ctx.quadraticCurveTo(
      cx + Math.cos(a + 0.5) * r * 0.7, cy + Math.sin(a + 0.5) * r * 0.7,
      cx + Math.cos(a + 0.9) * r * 0.85, cy + Math.sin(a + 0.9) * r * 0.85)
    ctx.stroke()
  }
  ctx.beginPath()
  ctx.arc(cx, cy, r * 0.22, 0, 2 * Math.PI)
  ctx.fillStyle = diagram.partLine
  ctx.fill()
}

// ---- host-backed resolution (host = the panel root) -----------------------

// Opt-in resolution for the pick-your-own channels: these targets resolve
// ONLY through the sensor picked in the Case tab — the sampler's default
// bindings are ignored — so an unassigned channel reads null and its
// readout stays hidden until the user selects one. Doubles as the
// "is it assigned?" check for the draw code.
function targetKindMismatch(host, target) {
  if (!host) return false
  var key = host.rawBoundKey ? host.rawBoundKey(target) : host.windowBindings[target]
  if (!key) return false
  var s = host.sensorByKey ? host.sensorByKey(key) : null
  if (!s) return false
  var want = host.targetSensorKind ? host.targetSensorKind(target) : ""
  return !!want && s.kind !== want
}

function selSensor(host, target) {
  if (!host) return null
  var key = host.windowBindings[target]
  if (!key) return null
  // Unticked in the Sensors tab: the channel reads as unassigned (readout
  // hidden, blades idle), matching the Window-tab targets.
  if (host.sensorEnabled && !host.sensorEnabled(key)) return null
  // A temperature channel only takes a temperature sensor and a fan/pump
  // channel only a fan sensor, so an RPM value can never render as "NN°"
  // (or °C as "NN RPM").
  if (targetKindMismatch(host, target)) return null
  return host.sensorByKey(key) || null
}

function selVal(host, target) {
  var s = selSensor(host, target)
  return s && s.value !== null && s.value !== undefined ? s.value : null
}

// Spin rate (radians per 50 ms tick) for a rotating element, normalised to
// its channel's effective range (saved Ranges-tab range, else the fixed
// per-kind default): range-min spins at `minSpin`, range-max at `maxSpin`,
// linear between and clamped — then quarter-scaled so even a max-speed
// spinner stays legible (~0.4 rev/s) instead of blurring. Only when no
// range exists at all does the element keep its fallback scale (the
// defLo–defHi window through the same envelope).
function rangeSpin(host, target, value, defLo, defHi, minSpin, maxSpin) {
  var lo = defLo, hi = defHi
  if (host) {
    var key = host.boundKey(target)
    if (key && targetKindMismatch(host, target)) key = ""
    var rng = key ? (host.rangeOf(key)
                     || (host.defaultRangeOf ? host.defaultRangeOf(key) : null)) : null
    if (rng && rng.max > rng.min) { lo = rng.min; hi = rng.max }
  }
  var f = 0
  if (value !== null && value !== undefined && hi > lo) {
    f = (value - lo) / (hi - lo)
    if (f < 0) f = 0
    if (f > 1) f = 1
  }
  return (minSpin + f * (maxSpin - minSpin)) / 4
}

// Ranges-tab integration: one helper every live-coloured element goes
// through. When the sensor bound to `target` has a manual range in the
// Ranges tab, the element takes that range; otherwise it uses the fixed
// per-kind default range (defaultRangeOf) — fills scale to [min, max] and
// the colour fades base→the section's range stops across it, matching the
// panel's statColor (same sensor → section-ALL → section stops cascade).
// Gradual-off still applies; only when no range exists at all does the
// element fall back to its own defLo/defHi window, or its identity colour.
// Returns { color, lo, hi }; `baseColor` is the element's role colour.
function rangeStyle(host, target, value, baseColor, fallbackColor, defLo, defHi) {
  var out = { color: fallbackColor,
              lo: defLo !== undefined ? defLo : 0,
              hi: defHi !== undefined ? defHi : 1 }
  if (!host) return out
  var key = host.boundKey(target)
  if (key && targetKindMismatch(host, target)) key = ""
  if (!key) return out
  var rng = host.rangeOf(key)
    || (host.defaultRangeOf ? host.defaultRangeOf(key) : null)
  if (rng) {
    out.lo = rng.min
    out.hi = rng.max
  }
  var base = baseColor
  if (host.gradualOff(key)) {
    out.color = host.hexColor(base)
    return out
  }
  // fadeColor needs the target's section + the resolved key to resolve the
  // gradient stops — without them it returns the flat base colour (the
  // diagram's fades were dead until 2026-12-29). The diagram fades use its
  // own band positions (diagramGradientBands), not the global BANDS.
  var section = host.targetSection ? host.targetSection(target) : ""
  var dbands = host.diagramGradientBands
  if (rng)
    out.color = host.fadeColor(base, value, rng, section, key, dbands)
  else if (defLo !== undefined && defHi !== undefined)
    out.color = host.fadeColor(base, value, { min: defLo, max: defHi }, section, key, dbands)
  else
    out.color = host.hexColor(base)
  return out
}
