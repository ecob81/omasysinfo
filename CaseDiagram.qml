import QtQuick
import qs.Commons
import qs.Commons as Commons

// Case diagram — schematic of the build inside the Montech KING 95 PRO
// (side cutaway: front of the case on the right, where the pumps live).
// Shown on the CASE tab, which only exists while the "show case diagram"
// setting is on.
//
// Static for now; every part carries an id (topRad, bottomRad, fans,
// motherboard, cpu, gpu, pumps) so live sensor values can be bound to it
// later without re-laying-out the drawing.
//
// The drawing lives in a fixed 760x540 logical space and is scaled to the
// available width, so the section header above it stays the only thing that
// moves when the window resizes.
//
// Structure: all geometry lives in the LAYOUT constants block at the top of
// onPaint; the paint itself is split into one paint*() function per diagram
// section (shell, radiators, fans, board, loops, pumps, thermometers,
// captions, orientation hint), called in z-order at the bottom of onPaint.
// To change geometry, edit LAYOUT — don't hunt for literals in the draw code.
Item {
  id: diagram

  // Pump impeller rotation, radians — one angle per pump so each spins at its
  // own live RPM (the CPU and GPU pumps are separate Aquaero channels). A timer
  // advances both each tick by an amount proportional to that pump's RPM.
  property real pumpAngleCpu: 0
  property real pumpAngleGpu: 0
  onPumpAngleCpuChanged: canvas.requestPaint()
  onPumpAngleGpuChanged: canvas.requestPaint()

  // Panel.qml root — live sensor values are read from host.metrics each repaint.
  // (Wired in Panel.qml; null until then, so the diagram draws its static form.)
  property var host: null

  // Latest sampler document (host.metrics), re-read so the Canvas repaints on
  // every sample. Drives the thermometers and the fan RPM/spin readouts.
  property var doc: host && host.metrics ? host.metrics : null
  onDocChanged: canvas.requestPaint()

  // Fan blade rotation, radians — one angle per fan group so each spins at its
  // own live RPM. A timer advances both each tick by an amount proportional to
  // that group's RPM, so the blades visibly speed up as the fans do.
  // Group 0 = bottom (CPU rad) fans, group 1 = top (GPU rad) fans.
  property real fanAngleBottom: 0
  property real fanAngleTop: 0
  onFanAngleBottomChanged: canvas.requestPaint()
  onFanAngleTopChanged: canvas.requestPaint()

  // Resolve an Aquaero target ("aq-fan-1", "aq-temp-2", …) to its live sensor
  // through the panel's own binding + label system, so the diagram always shows
  // the same channel the panel labels instead of hardcoded hwmon indices.
  function aqSensor(target) {
    if (!host) return null
    var key = host.boundKey(target)
    return key ? host.sensorByKey(key) : null
  }
  function aqVal(target) {
    var s = aqSensor(target)
    return s && s.value !== null && s.value !== undefined ? s.value : null
  }
  // Display name for a target (the user's panel label, e.g. "CPUfan"), falling
  // back to a role name when the panel hasn't labelled it.
  function aqName(target, fallback) {
    if (host) {
      var n = host.targetName(target)
      if (n) return n
    }
    return fallback
  }

  // Coolant heat → colour. The fluid is what the radiators cool, so its
  // temperature is the rad reading. Scales across [lo, hi] °C (default the
  // fluid's 20–40°C run): lo → cool blue (#7dcfff), hi → hot red (#f7768e),
  // linear between and clamped at both ends. Pass a tighter range for a loop
  // that runs in a narrower band (e.g. the GPU rad's 30–40°C). Returns an
  // "#rrggbb" string the Canvas can stroke with.
  function coolantColor(t, lo, hi) {
    if (lo === undefined) lo = 20
    if (hi === undefined) hi = 40
    var f = Math.max(0, Math.min(1, ((t || 0) - lo) / (hi - lo)))
    var r = Math.round(0x7d + (0xf7 - 0x7d) * f)
    var g = Math.round(0xcf + (0x76 - 0xcf) * f)
    var b = Math.round(0xff + (0x8e - 0xff) * f)
    return "#" + ((1 << 24) | (r << 16) | (g << 8) | b).toString(16).slice(1)
  }

  // Component (die) heat → colour, for the CPU/GPU block outlines. Die temps run
  // hotter than the coolant, so this maps ~30°C (idle → cool blue) to ~90°C (max
  // → hot red), linear between and clamped at both ends. Same gradient endpoints
  // as coolantColor, so the whole diagram shares one blue→red palette.
  function dieColor(t) {
    var f = Math.max(0, Math.min(1, ((t || 0) - 30) / (90 - 30)))
    var r = Math.round(0x7d + (0xf7 - 0x7d) * f)
    var g = Math.round(0xcf + (0x76 - 0xcf) * f)
    var b = Math.round(0xff + (0x8e - 0xff) * f)
    return "#" + ((1 << 24) | (r << 16) | (g << 8) | b).toString(16).slice(1)
  }

  // Fan groups follow the panel's labels: the bottom (CPU-rad) fans are the
  // "CPUfan" channel, the top (GPU-rad) fans the "GPUfan" channel. The pumps
  // are separate channels and are not drawn as spinning fan groups.
  readonly property real fanRpmBottom: aqVal("aq-fan-1") || 0
  readonly property real fanRpmTop: aqVal("aq-fan-3") || 0
  // Pumps are their own channels (aq-fan-2 = CPUpump, aq-fan-4 = GPUpump).
  readonly property real pumpRpmCpu: aqVal("aq-fan-2") || 0
  readonly property real pumpRpmGpu: aqVal("aq-fan-4") || 0

  // Pump impeller spin, radians per 50 ms tick, scaled to the pump's real
  // operating range: 1800 RPM (min) → a slow legible turn, 4000 RPM (max) → a
  // fast turn, linear between and clamped at both ends. Keeps the visible speed
  // proportional across the actual range instead of hitting a flat cap early.
  function pumpSpin(rpm) {
    var f = (rpm - 1800) / (4000 - 1800)
    if (f < 0) f = 0
    if (f > 1) f = 1
    return 0.12 + f * (0.5 - 0.12)
  }

  // Advance the blades on a fixed cadence. The per-tick step is proportional to
  // RPM (scaled down and capped so even max speed stays legible rather than a
  // blur), so a faster fan group visibly spins faster than a slower one. Runs
  // only while the CASE tab is actually showing (host.mainTab === 2); a child
  // item's own `visible` stays true when its parent tab is hidden, so we gate on
  // the tab condition directly.
  Timer {
    id: fanSpin
    interval: 50
    running: diagram.host && diagram.host.mainTab === 2
    repeat: true
    onTriggered: {
      var twoPi = 2 * Math.PI
      // Per-tick step proportional to RPM; the scale keeps even max speed a
      // legible ~1.5 rev/s instead of a blur (capped at 0.5 rad/tick).
      var b = Math.min(0.5, diagram.fanRpmBottom * 0.0002)
      var t = Math.min(0.5, diagram.fanRpmTop * 0.0002)
      diagram.fanAngleBottom = (diagram.fanAngleBottom + b) % twoPi
      diagram.fanAngleTop = (diagram.fanAngleTop + t) % twoPi
      // Pump impellers: spin scaled to the pump's 1800–4000 RPM range.
      var pc = diagram.pumpSpin(diagram.pumpRpmCpu)
      var pg = diagram.pumpSpin(diagram.pumpRpmGpu)
      diagram.pumpAngleCpu = (diagram.pumpAngleCpu + pc) % twoPi
      diagram.pumpAngleGpu = (diagram.pumpAngleGpu + pg) % twoPi
    }
  }

  readonly property real logicalWidth: 760
  readonly property real logicalHeight: 600

  // Palette: the plugin's hardcoded Tokyo Night tokens (see Panel.qml).
  readonly property color bg: "#1a1b26"
  readonly property color caseLine: "#414868"
  readonly property color partFill: "#24283b"
  readonly property color partLine: "#565f89"
  readonly property color accent: "#f7768e"     // red accent: pumps + CPU loop
  readonly property color loopGpu: "#7dcfff"    // cyan: GPU coolant loop
  readonly property color radFill: "#2f3549"
  readonly property color fanBlade: "#7aa2f7"
  readonly property color label: "#a9b1d6"
  readonly property color labelDim: "#565f89"

  width: parent ? parent.width : logicalWidth
  implicitHeight: width * logicalHeight / logicalWidth

  Canvas {
    id: canvas
    width: diagram.width
    height: diagram.implicitHeight
    renderStrategy: Canvas.Cooperative

    onPaint: {
      var ctx = getContext("2d")
      var s = width / diagram.logicalWidth   // scale factor
      ctx.save()
      ctx.scale(s, s)
      ctx.clearRect(0, 0, diagram.logicalWidth, diagram.logicalHeight)

      var W = diagram.logicalWidth
      var H = diagram.logicalHeight

      // ---- layout constants ---------------------------------------------
      // All geometry in one place. Derived values reference the constants
      // above them; change a constant here and every section follows.
      var L = {
        // Case shell: outer chassis inset from the canvas edge, rounded
        // corner; glass front hint is a brighter vertical edge near the right
        // (front = pump side).
        shellInsetX: 20, shellInsetY: 16, shellRadius: 10,
        glassEdgeInset: 23, glassEdgeY0: 30, glassEdgeY1: H - 30, glassEdgeWidth: 3,

        // Radiators: slab across the case, fin hatch every 10px. The CPU loop's
        // bottom run passes through the bottom slab's centre (botRadY + 13).
        radGap: 30,               // clearance between each fan row and its radiator
        radX: 70, radW: W - 140, radH: 26, radRadius: 4,
        finStep: 10, finInset: 10, finY0: 4, finY1: 22,   // fin x start/inset, y span within slab
        topRadY: 20,             // top slab spans 20..46; fans 76..128 -> 30px gap below it
        botRadY: 0,              // computed below (needs radGap)

        // Fans: 3 per row, same x positions top and bottom.
        fanR: 26,
        fanXs: [180, 380, 580],
        topFanY: 0,              // computed after radGap is known (see below)
        botFanY: H - 112,

        // Motherboard: vertical board centre-right of the cutaway. Spans
        // 148..442: 20px clear of the top fan row (bottom edge 128) and 20px
        // of the bottom fan row (top edge 462).
        mbX: 250, mbY: 148, mbW: 260, mbH: 294, mbRadius: 4,
        mbLabelDy: -16,          // "MOTHERBOARD" label sits this far above the board's bottom edge

        // CPU water block on the board.
        cpuDx: 40, cpuDy: 43, cpuSize: 64, cpuRadius: 3,

        // RAM modules (vertical sticks) right of the CPU. Two sticks (the board
        // is 2×16 GiB DDR5).
        ramGapFromCpu: 58, ramDy: 44, ramW: 50, ramH: 0,  // ramH = cpuSize + 24, set below
        ramRadius: 3, ramStickInsetX: 16, ramStickStep: 18, ramStickInsetY: 8,
        ramLabelDy: 12,          // "RAM" label below the sticks

        // GPU water block below the CPU.
        gpuDx: 20, gpuGapBelowCpu: 76, gpuW: 0,  // gpuW = mbW - 60, set below
        gpuH: 44, gpuRadius: 3,

        // Cooling loops: two independent closed circuits running out to the
        // same outer lanes (laneL / laneR) and crossing their radiator into
        // both ends. The CPU loop leaves the BOTTOM of the CPU and runs down
        // the left lane to the bottom rad, then returns up the right lane,
        // across ABOVE the CPU/RAM thermometer bars (y=168), and back down into
        // the TOP of the CPU. The GPU loop keeps its side connections at y=353.
        laneL: 110, laneR: 650,
        loopWidth: 2.5,
        cpuStub: 12,             // CPU loop exit stub below the CPU bottom edge
        cpuReturnY: 168,         // CPU loop return run above the CPU/RAM bars
        gpuSideY: 353,           // GPU loop side connections (block mid-height)
        gpuSideInset: 10,        // GPU loop's left connection sits this far inside the block's left edge
        gpuReturnY: 160,         // GPU loop return run

        // Pumps: seated in each loop's front (right-lane) riser. Casing radius
        // 17; impeller hub 4, rim 13, 6 swept vanes.
        pumpR: 17, pumpCpuX: 650, pumpCpuY: 380,
        pumpGpuX: 650, pumpGpuYdy: 88,  // GPU pump y = topRadY + 88
        impHubR: 4, impRimR: 13, impVanes: 6, impSweep: 0.7,

        // Thermometers: glass tube width 7, bulb radius 6. Block thermometers
        // are one unified size (bar h=34), each 18px to the right of its block;
        // the temp is centred below the bulb. CPU and RAM are vertically centred
        // on their block; the GPU one sits 10px above its block centre. Margin
        // readouts sit at x=42 in the empty strip between the case wall and the
        // loop lanes, one unified bar size (h=34): TOP RAD near the top, CASE
        // centred on the case midline, BOT RAD near the bottom.
        thermoTubeW: 7, thermoBulbR: 6, thermoBarH: 34,
        blockThermoDx: 18, blockThermoTextDy: 60,  // text 60px below the bar top (bulb + 26)
        gpuThermoLift: 10,      // GPU block thermometer sits this far above block centre
        marginX: 42, marginBarH: 34, marginTextDy: 60,
        topRadThermoDy: -2,     // top rad thermometer top = topRadY - 2
        topRadThermoTextDy: 58, // its readout = topRadY + 58
        caseThermoY: 283, caseLabelDy: -12, caseTextDy: 60,  // CASE readout = bar top + 60
        botRadThermoY: 530, botRadThermoTextDy: 50,  // BOT RAD readout = bar top + 50

        // Radiator captions: 10px visible gap to the slab, both sides. Measured
        // on the live render (grim + row-ink scan): 12px monospace with
        // textBaseline "middle" puts the dense ink ~6px above and ~1.5px below
        // the anchor, so offsets are slabEdge ± (10 + ink offset) -> +18 below
        // the top slab, -13 above the bottom slab. After any font/geometry
        // change, re-measure with a screenshot — don't re-guess.
        gpuCaptionDy: 18,       // below the top slab: topRadY + radH + 18
        cpuCaptionDy: -13,      // above the bottom slab: botRadY - 13

        // Pump RPM readouts. CPU pump sits in the front riser, so its readout is
        // right-aligned to end just clear of the impeller (robust to any label
        // length); the GPU pump's readout sits in the clear front margin above
        // it, right of the top-right fan.
        cpuPumpTextX: 626, cpuPumpTextY: 380,
        gpuPumpTextX: 612, gpuPumpTextY: 82,

        // Orientation hint: front of the case is the RIGHT side.
        frontLabelInset: 34
      }

      // Derived values that reference other constants (kept as plain computed
      // fields so L stays a single flat object).
      L.botRadY = H - 86 + L.radGap          // slab top = fan bottom + radGap (slab 544..570)
      L.topFanY = L.topRadY + L.radH + L.radGap + L.fanR   // fan centre: top edge radGap below the slab
      L.ramH = L.cpuSize + 24
      L.ramX = L.mbX + L.cpuDx + L.cpuSize + L.ramGapFromCpu
      L.ramY = L.mbY + L.ramDy
      L.cpuX = L.mbX + L.cpuDx
      L.cpuY = L.mbY + L.cpuDy
      L.gpuX = L.mbX + L.gpuDx
      L.gpuY = L.cpuY + L.cpuSize + L.gpuGapBelowCpu
      L.gpuW = L.mbW - 60
      L.pumpGpuY = L.topRadY + L.pumpGpuYdy

      // ---- live readings -------------------------------------------------
      // CPU/GPU/VRAM come straight from the sampler document. The Aquaero
      // coolant/case temps are resolved through the panel's targets
      // (aq-temp-1/2/3), so they always match the channels the user labelled
      // (CPUrad / GPUrad / Case) — no hardcoded hwmon indices.
      var d = diagram.doc
      var R = {
        cpuT: d && d.cpu ? d.cpu.temp_c : null,
        gpuT: d && d.gpu ? d.gpu.temp_c : null,
        ramTemp: d && d.ram ? d.ram.ram_temp_c : null,
        cpuRadT: diagram.aqVal("aq-temp-1"),   // CPUrad — bottom (CPU-loop) rad
        gpuRadT: diagram.aqVal("aq-temp-2"),   // GPUrad — top (GPU-loop) rad
        caseT: diagram.aqVal("aq-temp-3")      // Case — rear of the case
      }

      // ---- helpers -------------------------------------------------------
      function roundRect(x, y, w, h, r) {
        ctx.beginPath()
        ctx.moveTo(x + r, y)
        ctx.arcTo(x + w, y, x + w, y + h, r)
        ctx.arcTo(x + w, y + h, x, y + h, r)
        ctx.arcTo(x, y + h, x, y, r)
        ctx.arcTo(x, y, x + w, y, r)
        ctx.closePath()
      }
      function fillStroke(fill, line, lw) {
        ctx.fillStyle = fill
        ctx.fill()
        ctx.strokeStyle = line
        ctx.lineWidth = lw || 1.5
        ctx.stroke()
      }
      function label(text, x, y, color, align) {
        ctx.fillStyle = color || diagram.label
        ctx.font = "12px monospace"
        ctx.textAlign = align || "left"
        ctx.textBaseline = "middle"
        ctx.fillText(text, x, y)
      }
      function fmtT(v) {
        return (v === null || v === undefined) ? "—" : Math.round(v) + "°"
      }
      function tempText(text, x, y, color) {
        ctx.fillStyle = color
        ctx.font = "12px monospace"
        ctx.textAlign = "left"
        ctx.textBaseline = "middle"
        ctx.fillText(text, x, y)
      }
      // Right-aligned variant of tempText (same 12px mono), for readouts that
      // must end at a fixed x regardless of the label's length.
      function tempTextRight(text, x, y, color) {
        ctx.fillStyle = color
        ctx.font = "12px monospace"
        ctx.textAlign = "right"
        ctx.textBaseline = "middle"
        ctx.fillText(text, x, y)
      }
      // Centred variant that measures only the numeric part (text before a
      // trailing "°"), so the degree symbol doesn't push the digits left of the
      // thermometer's centre. The ° hangs off to the right.
      function tempTextCentred(text, cx, y, color) {
        ctx.fillStyle = color
        ctx.font = "12px monospace"
        ctx.textBaseline = "middle"
        ctx.textAlign = "left"
        var deg = text.endsWith("°")
        var core = deg ? text.slice(0, -1) : text
        ctx.fillText(text, cx - ctx.measureText(core).width / 2, y)
      }
      // Small vertical thermometer: glass tube + round bulb, coloured fill
      // rising from the bulb. The fill is scaled to [tMin, tMax] °C (default
      // 0–90) so each reading sits at a meaningful height instead of bunching
      // up near the bottom.
      function thermometer(cx, topY, h, value, color, tMin, tMax) {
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
        roundRect(cx - tw / 2, topY, tw, h + br, tw / 2)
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
      function fan(cx, cy, r, angle) {
        ctx.beginPath()
        ctx.arc(cx, cy, r, 0, 2 * Math.PI)
        fillStroke(diagram.partFill, diagram.partLine, 1.5)
        ctx.strokeStyle = diagram.fanBlade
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
      // Stroke a polyline through a point list.
      function strokePath(pts) {
        ctx.beginPath()
        ctx.moveTo(pts[0][0], pts[0][1])
        for (var i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1])
        ctx.stroke()
      }
      // Pump: casing filled with the coolant (same colour as the tubing), dark
      // swept-back impeller vanes + hub, rim in the same coolant colour so the
      // pump's outline matches its loop's tubing. The impeller turns by that
      // pump's own live angle.
      function pump(cx, cy, angle, fillColor) {
        ctx.beginPath()
        ctx.arc(cx, cy, L.pumpR, 0, 2 * Math.PI)
        ctx.fillStyle = fillColor
        ctx.fill()
        var hubR = L.impHubR, rimR = L.impRimR, n = L.impVanes, sweep = L.impSweep
        ctx.strokeStyle = diagram.partFill
        ctx.lineWidth = 2
        for (var b = 0; b < n; b++) {
          var a = angle + b * (2 * Math.PI / n)
          ctx.beginPath()
          ctx.moveTo(cx + Math.cos(a) * hubR, cy + Math.sin(a) * hubR)
          ctx.quadraticCurveTo(
            cx + Math.cos(a + sweep * 0.35) * (hubR + rimR) / 2,
            cy + Math.sin(a + sweep * 0.35) * (hubR + rimR) / 2,
            cx + Math.cos(a + sweep) * rimR, cy + Math.sin(a + sweep) * rimR)
          ctx.stroke()
        }
        ctx.beginPath()
        ctx.arc(cx, cy, hubR, 0, 2 * Math.PI)
        ctx.fillStyle = diagram.partFill
        ctx.fill()
        ctx.beginPath()
        ctx.arc(cx, cy, L.pumpR, 0, 2 * Math.PI)
        ctx.strokeStyle = fillColor
        ctx.lineWidth = 2
        ctx.stroke()
      }
      // Radiator slab + fin hatch (shared by top and bottom radiators).
      function radSlab(slabY) {
        roundRect(L.radX, slabY, L.radW, L.radH, L.radRadius)
        fillStroke(diagram.radFill, diagram.partLine, 1.5)
        ctx.strokeStyle = diagram.partLine
        ctx.lineWidth = 1
        for (var fx = L.radX + L.finInset; fx < L.radX + L.radW - L.finInset; fx += L.finStep) {
          ctx.beginPath()
          ctx.moveTo(fx, slabY + L.finY0)
          ctx.lineTo(fx, slabY + L.finY1)
          ctx.stroke()
        }
      }

      // ---- case shell ----------------------------------------------------
      // Outer chassis with a slight rounded corner; front (right) and top are
      // the glass panels of the KING 95 PRO, drawn as a brighter edge.
      function paintCaseShell() {
        roundRect(L.shellInsetX, L.shellInsetY, W - 2 * L.shellInsetX, H - 2 * L.shellInsetY, L.shellRadius)
        fillStroke(diagram.bg, diagram.caseLine, 2)
        // Glass front panel hint: brighter right edge (front = pump side).
        ctx.strokeStyle = diagram.partLine
        ctx.lineWidth = L.glassEdgeWidth
        ctx.beginPath()
        ctx.moveTo(W - L.glassEdgeInset, L.glassEdgeY0)
        ctx.lineTo(W - L.glassEdgeInset, L.glassEdgeY1)
        ctx.stroke()
      }

      // ---- radiators + fans ----------------------------------------------
      // Drawn in the original z-order: top slab + its caption, then both fan
      // rows, then the bottom slab + its caption (the CPU loop's bottom run
      // passes through the bottom slab's centre, drawn later with the loops).
      function paintTopRad() {
        radSlab(L.topRadY)
        // Radiator caption: 10px visible gap to the slab (see L.gpuCaptionDy note).
        label("GPU RAD FANS " + Math.round(diagram.fanRpmTop) + "rpm", W / 2, L.topRadY + L.radH + L.gpuCaptionDy, diagram.labelDim, "center")
      }
      function paintFans() {
        for (var i = 0; i < L.fanXs.length; i++)
          fan(L.fanXs[i], L.topFanY, L.fanR, diagram.fanAngleTop)
        for (var j = 0; j < L.fanXs.length; j++)
          fan(L.fanXs[j], L.botFanY, L.fanR, diagram.fanAngleBottom)
      }
      function paintBottomRad() {
        radSlab(L.botRadY)
        // See the GPU caption note: same 10px visible-gap rule, mirrored above
        // the bottom slab.
        label("CPU RAD FANS " + Math.round(diagram.fanRpmBottom) + "rpm", W / 2, L.botRadY + L.cpuCaptionDy, diagram.labelDim, "center")
      }

      // ---- motherboard + CPU/RAM/GPU blocks -------------------------------
      function paintBoard() {
        roundRect(L.mbX, L.mbY, L.mbW, L.mbH, L.mbRadius)
        fillStroke(diagram.partFill, diagram.partLine, 1.5)
        label("MOTHERBOARD", L.mbX + L.mbW / 2, L.mbY + L.mbH + L.mbLabelDy, diagram.labelDim, "center")

        // CPU (water block) on the board.
        roundRect(L.cpuX, L.cpuY, L.cpuSize, L.cpuSize, L.cpuRadius)
        fillStroke(diagram.radFill, diagram.dieColor(R.cpuT), 2)
        label("CPU", L.cpuX + L.cpuSize / 2, L.cpuY + L.cpuSize / 2, diagram.label, "center")

        // RAM modules (vertical sticks) right of the CPU.
        roundRect(L.ramX, L.ramY, L.ramW, L.ramH, L.ramRadius)
        fillStroke(diagram.radFill, diagram.partLine, 1.5)
        ctx.strokeStyle = diagram.partLine
        ctx.lineWidth = 2
        for (var rs = 0; rs < 2; rs++) {
          var rx = L.ramX + L.ramStickInsetX + rs * L.ramStickStep
          ctx.beginPath()
          ctx.moveTo(rx, L.ramY + L.ramStickInsetY)
          ctx.lineTo(rx, L.ramY + L.ramH - L.ramStickInsetY)
          ctx.stroke()
        }
        label("RAM", L.ramX + L.ramW / 2, L.ramY + L.ramH + L.ramLabelDy, diagram.labelDim, "center")

        // GPU (water block) below the CPU.
        roundRect(L.gpuX, L.gpuY, L.gpuW, L.gpuH, L.gpuRadius)
        fillStroke(diagram.radFill, diagram.dieColor(R.gpuT), 2)
        label("GPU", L.gpuX + L.gpuW / 2, L.gpuY + L.gpuH / 2, diagram.label, "center")
      }

      // ---- cooling loops: two independent closed circuits ----------------
      // Both circuits run out to the same outer lanes and cross their radiator
      // into both ends. The tubing colour is the live coolant heat — blue when
      // cool, red when hot — from each loop's own radiator reading. Solid lines
      // only; the pumps are drawn after this with open (unfilled) casings so the
      // line shows through the middle of each.
      function paintLoops() {
        ctx.lineJoin = "round"
        var cpuLoop = [
          [L.cpuX + L.cpuSize / 2, L.cpuY + L.cpuSize],          // CPU bottom
          [L.cpuX + L.cpuSize / 2, L.cpuY + L.cpuSize + L.cpuStub],
          [L.laneL, L.cpuY + L.cpuSize + L.cpuStub],
          [L.laneL, L.botRadY + 13],                              // through the bottom slab centre
          [L.laneR, L.botRadY + 13],
          [L.laneR, L.cpuReturnY],
          [L.cpuX + L.cpuSize / 2, L.cpuReturnY],
          [L.cpuX + L.cpuSize / 2, L.cpuY]                        // CPU top
        ]
        var gpuLoop = [
          [L.gpuX + L.gpuSideInset, L.gpuSideY],                 // GPU block left side
          [L.gpuX + L.gpuSideInset, L.gpuReturnY],
          [L.laneL, L.gpuReturnY],
          [L.laneL, L.topRadY + 13],                              // through the top slab centre
          [L.laneR, L.topRadY + 13],
          [L.laneR, L.gpuReturnY],
          [530, L.gpuReturnY],
          [530, L.gpuSideY],
          [L.gpuX + L.gpuW, L.gpuSideY]                          // GPU block right edge
        ]
        // CPU circuit — closed loop via the bottom radiator; colour = CPUrad heat.
        ctx.lineWidth = L.loopWidth
        ctx.strokeStyle = diagram.coolantColor(R.cpuRadT)
        strokePath(cpuLoop)
        // GPU circuit — closed loop via the top radiator, into both ends;
        // colour = GPUrad heat on its 30–40°C band.
        ctx.strokeStyle = diagram.coolantColor(R.gpuRadT, 30, 40)
        strokePath(gpuLoop)
      }

      // ---- pumps -----------------------------------------------------------
      // Each pump sits on its own loop's front (right-lane) riser. The casing is
      // filled with the loop's coolant colour — the same fluid as the tubing —
      // so the pump reads as a fluid-filled chamber the line runs into.
      function paintPumps() {
        pump(L.pumpCpuX, L.pumpCpuY, diagram.pumpAngleCpu, diagram.coolantColor(R.cpuRadT))
        pump(L.pumpGpuX, L.pumpGpuY, diagram.pumpAngleGpu, diagram.coolantColor(R.gpuRadT, 30, 40))
      }

      // ---- live readings overlay ----------------------------------------
      // Drawn last so the thermometers and readouts sit on top of the tubing.
      // The two radiator thermometers are coloured by the fluid's heat (the
      // same blue→red scale as the tubing) so they match their loops; the CPU/
      // GPU/VRAM block thermometers keep their identity colours and the case
      // reading stays neutral.
      function paintThermometers() {
        // Block thermometers — one unified size (bar h=34), each sitting 18px to
        // the right of its block; the temp is centred below the bulb (matching the
        // margin readouts). CPU and RAM are vertically centred on their block; the
        // GPU one sits 10px above its block centre by request. CPU/GPU coloured by
        // die heat (0–90°C), RAM by DIMM heat on its 30–70°C band.
        thermometer(372, 206, L.thermoBarH, R.cpuT, diagram.dieColor(R.cpuT), 0, 90)
        tempTextCentred(fmtT(R.cpuT), 372, 266, diagram.dieColor(R.cpuT))
        thermometer(488, 326, L.thermoBarH, R.gpuT, diagram.dieColor(R.gpuT), 0, 90)
        tempTextCentred(fmtT(R.gpuT), 488, 386, diagram.dieColor(R.gpuT))
        thermometer(480, 219, L.thermoBarH, R.ramTemp, diagram.coolantColor(R.ramTemp, 30, 70), 30, 70)
        tempTextCentred(fmtT(R.ramTemp), 480, 279, diagram.coolantColor(R.ramTemp, 30, 70))
        // Margin readouts (x=42) — one unified bar size (h=34), evenly spaced:
        // TOP RAD near the top, CASE centred on the case midline (y=300), BOT RAD
        // near the bottom. Each temp sits centred 14px below its bulb.
        // Top radiator (GPU loop) coolant, 30–40°C band.
        thermometer(L.marginX, L.topRadY + L.topRadThermoDy, L.marginBarH, R.gpuRadT, diagram.coolantColor(R.gpuRadT, 30, 40), 0, 50)
        tempTextCentred(fmtT(R.gpuRadT), L.marginX, L.topRadY + L.topRadThermoTextDy, diagram.coolantColor(R.gpuRadT, 30, 40))
        // Case temperature — rear of the case (left wall), centred. Keeps its
        // "CASE" label above the bar.
        thermometer(L.marginX, L.caseThermoY, L.marginBarH, R.caseT, diagram.label, 0, 50)
        label("CASE", L.marginX, L.caseThermoY + L.caseLabelDy, diagram.labelDim, "center")
        tempTextCentred(fmtT(R.caseT), L.marginX, L.caseThermoY + L.caseTextDy, diagram.label)
        // Bottom radiator (CPU loop) coolant, 20–40°C band. Bar tracks the
        // bottom rad slab (now y 544–570) as far as the case bottom allows.
        thermometer(L.marginX, L.botRadThermoY, L.marginBarH, R.cpuRadT, diagram.coolantColor(R.cpuRadT), 0, 50)
        tempTextCentred(fmtT(R.cpuRadT), L.marginX, L.botRadThermoY + L.botRadThermoTextDy, diagram.coolantColor(R.cpuRadT))
        // Pump RPM readouts beside each impeller, colour-matched to the pump/loop
        // they belong to. Labels come from panel (CPUpump/GPUpump).
        tempTextRight(Math.round(diagram.pumpRpmCpu) + " RPM", L.cpuPumpTextX, L.cpuPumpTextY, diagram.label)
        tempText(diagram.aqName("aq-fan-4", "GPUpump") + " " + Math.round(diagram.pumpRpmGpu) + " RPM", L.gpuPumpTextX, L.gpuPumpTextY, diagram.label)
      }

      // ---- orientation hint ---------------------------------------------
      // Front of the case is the RIGHT side — where the pumps live.
      function paintOrientationHint() {
        label("FRONT", W - L.frontLabelInset, H / 2, diagram.labelDim, "right")
      }

      // ---- paint order (z-order: later calls draw on top) ----------------
      paintCaseShell()
      paintTopRad()
      paintFans()
      paintBottomRad()
      paintBoard()
      paintLoops()
      paintPumps()
      paintThermometers()
      paintOrientationHint()

      ctx.restore()
    }
  }
}