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
// The drawing lives in a fixed 760x616 logical space and is scaled to the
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
  // R3-7: Ranges-tab changes bump the host's paintRevision and the diagram
  // reads ranges/colours each repaint — request one when that happens, or a
  // range change while the CASE tab is visible waits for the next sampler doc.
  Connections {
    target: diagram.host
    function onPaintRevisionChanged() { canvas.requestPaint() }
  }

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
  // Value for a window target via its bound sensor, falling back to the raw
  // sampler field when the bound key has no catalog entry (e.g. no RAM temp
  // sensor). Keeps a rebound target's number in sync with its colour/scale.
  function boundVal(target, fallback) {
    var v = aqVal(target)
    return v !== null && v !== undefined ? v : fallback
  }
  // Opt-in resolution for the RAM temp and every aquaero channel: these targets
  // resolve ONLY through the sensor picked in the Case tab — the sampler's
  // default aquaero/RAM bindings are ignored — so an unassigned channel reads
  // null and its readout stays hidden until the user selects one. selSensor()
  // doubles as the "is it assigned?" check for the draw code.
  function selSensor(target) {
    if (!host) return null
    var key = host.windowBindings[target]
    if (!key) return null
    return host.sensorByKey(key) || null
  }
  function selVal(target) {
    var s = selSensor(target)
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

  // Ranges-tab integration: one helper every live-coloured element goes
  // through. When the sensor bound to `target` has a manual range in the
  // Ranges tab, the element takes that range — thermometer fills scale to
  // [min, max] and the colour fades base→red across it with the same curve
  // the panel's readouts use (honouring the gradual tick and the picked
  // colour swatch). With no range set the element keeps its own default
  // scale, but a picked swatch or gradual-off still applies (the fade runs
  // across the default window); with no binding it keeps its own hardcoded
  // heat gradient. Returns { color, lo, hi }; `baseColor` is the element's
  // identity colour used as the fade base when no swatch is picked.
  function rangeStyle(target, value, baseColor, fallbackColor, defLo, defHi) {
    var out = { color: fallbackColor,
                lo: defLo !== undefined ? defLo : 0,
                hi: defHi !== undefined ? defHi : 1 }
    if (!diagram.host) return out
    var key = diagram.host.boundKey(target)
    if (!key) return out
    var rng = diagram.host.rangeOf(key)
    if (rng) {
      out.lo = rng.min
      out.hi = rng.max
    }
    var rc = diagram.host.rangeColor(key)
    var base = rc ? Qt.color(rc) : baseColor
    if (diagram.host.gradualOff(key)) {
      out.color = diagram.host.hexColor(base)
      return out
    }
    // Fade across the manual range when one is set, else across the element's
    // own default window — so a picked swatch or gradual-off still applies
    // without a manual range, matching the panel's statColor. Elements with
    // no default window (the fan/pump sites) keep their identity colour until
    // a manual range is set (R2-2): the old {0,1} fallback window made any
    // RPM ≥ 1 fade fully red.
    if (rng)
      out.color = diagram.host.fadeColor(base, value, rng)
    else if (defLo !== undefined && defHi !== undefined)
      out.color = diagram.host.fadeColor(base, value, { min: defLo, max: defHi })
    else
      out.color = diagram.host.hexColor(base)
    return out
  }

  // Fan groups follow the panel's labels: the bottom (CPU-rad) fans are the
  // "CPUfan" channel, the top (GPU-rad) fans the "GPUfan" channel. The pumps
  // are separate channels and are not drawn as spinning fan groups. All four
  // are pick-your-own channels: unassigned, they read 0 (blades idle).
  readonly property real fanRpmBottom: selVal("aq-fan-1") || 0
  readonly property real fanRpmTop: selVal("aq-fan-3") || 0
  // Pumps are their own channels (aq-fan-2 = CPUpump, aq-fan-4 = GPUpump).
  readonly property real pumpRpmCpu: selVal("aq-fan-2") || 0
  readonly property real pumpRpmGpu: selVal("aq-fan-4") || 0

  // Spin rate (radians per 50 ms tick) for a rotating element, normalised to
  // its channel's Ranges-tab range when one is set: range-min spins at
  // `minSpin`, range-max at `maxSpin`, linear between and clamped at both
  // ends — the same "position within the configured range" idea the
  // thermometer fills and colour fades use. With no range set the element
  // keeps its own fallback scale (the `defLo`–`defHi` window through the same
  // envelope), so nothing changes until a range is configured. The fallbacks
  // reproduce the old behaviour exactly: fans ran a 0–2500 RPM window through
  // 0–0.5 rad/tick, pumps a 1800–4000 window through 0.12–0.5.
  function rangeSpin(target, value, defLo, defHi, minSpin, maxSpin) {
    var lo = defLo, hi = defHi
    if (diagram.host) {
      var key = diagram.host.boundKey(target)
      var rng = key ? diagram.host.rangeOf(key) : null
      if (rng && rng.max > rng.min) { lo = rng.min; hi = rng.max }
    }
    var f = 0
    if (value !== null && value !== undefined && hi > lo) {
      f = (value - lo) / (hi - lo)
      if (f < 0) f = 0
      if (f > 1) f = 1
    }
    return minSpin + f * (maxSpin - minSpin)
  }

  // Advance the blades and impellers on a fixed cadence. Each spinner's step
  // comes from rangeSpin(): normalised to its channel's Ranges-tab range when
  // one is set (range max = fastest), else its fallback RPM window — so an
  // element near its range max visibly spins faster than one near the min.
  // The envelopes keep even max speed a legible ~1.5 rev/s instead of a blur.
  // Runs only while the CASE tab is actually showing (host.mainTab === 2); a
  // child item's own `visible` stays true when its parent tab is hidden, so we
  // gate on the tab condition directly.
  Timer {
    id: fanSpin
    interval: 50
    running: diagram.host && diagram.host.opened && diagram.host.mainTab === 2
    repeat: true
    onTriggered: {
      var twoPi = 2 * Math.PI
      // Unassigned channels don't spin at all — the pump idle floor below only
      // keeps a SELECTED pump that reads near zero looking alive.
      // Fan groups: 0–2500 RPM fallback window, 0–0.5 rad/tick envelope.
      if (diagram.selSensor("aq-fan-1"))
        diagram.fanAngleBottom = (diagram.fanAngleBottom
            + diagram.rangeSpin("aq-fan-1", diagram.fanRpmBottom, 0, 2500, 0, 0.5)) % twoPi
      if (diagram.selSensor("aq-fan-3"))
        diagram.fanAngleTop = (diagram.fanAngleTop
            + diagram.rangeSpin("aq-fan-3", diagram.fanRpmTop, 0, 2500, 0, 0.5)) % twoPi
      // Pump impellers: 1800–4000 RPM fallback window, 0.12–0.5 envelope (the
      // floor keeps an idle pump looking alive rather than frozen).
      if (diagram.selSensor("aq-fan-2"))
        diagram.pumpAngleCpu = (diagram.pumpAngleCpu
            + diagram.rangeSpin("aq-fan-2", diagram.pumpRpmCpu, 1800, 4000, 0.12, 0.5)) % twoPi
      if (diagram.selSensor("aq-fan-4"))
        diagram.pumpAngleGpu = (diagram.pumpAngleGpu
            + diagram.rangeSpin("aq-fan-4", diagram.pumpRpmGpu, 1800, 4000, 0.12, 0.5)) % twoPi
    }
  }

  readonly property real logicalWidth: 760
  readonly property real logicalHeight: 616

  // Palette: the plugin's hardcoded Tokyo Night tokens (see Panel.qml).
  readonly property color bg: "#1a1b26"
  readonly property color caseLine: "#414868"
  readonly property color partFill: "#24283b"
  readonly property color partLine: "#565f89"
  readonly property color accent: "#f7768e"     // red accent: pumps + CPU loop
  readonly property color loopGpu: "#7dcfff"    // cyan: GPU coolant loop
  // Fade bases for the Ranges-tab colouring: the cool end of the diagram's
  // heat gradients (same value as palAqTemp in Panel.qml) for temperature-
  // driven elements, and the panel's fan green (palAqFan) for fan/pump RPM
  // readouts, so a range-driven diagram matches the window's readout colours.
  readonly property color coolBlue: "#7dcfff"
  readonly property color fanGreen: "#9ece6a"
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
        // (front = pump side). The 2px top/bottom insets keep the case outline
        // fully inside the canvas; the top rad sits 20px below the case top
        // (slab top y=22) and the bottom rad 20px above the case bottom
        // (slab bottom y=594) -> case spans y 2..614.
        shellInsetX: 20, shellInsetTop: 2, shellInsetBottom: 2, shellRadius: 10,
        glassEdgeInset: 23, glassEdgeY0: 30, glassEdgeY1: H - 30, glassEdgeWidth: 3,

        // Radiators: slab across the case, fin hatch every 10px. The CPU loop's
        // bottom run passes through the bottom slab's centre (botRadY + 13).
        radGap: 30,               // clearance between each fan row and its radiator
        radX: 70, radW: W - 140, radH: 26, radRadius: 4,
        finStep: 10, finInset: 10, finY0: 4, finY1: 22,   // fin x start/inset, y span within slab
        topRadY: 22,             // top slab spans 22..48; 20px gap to the case top edge (y=2)
        botRadY: 0,              // computed below (needs radGap)

        // Fans: 3 per row, same x positions top and bottom.
        fanR: 26,
        fanXs: [180, 380, 580],
        topFanY: 0,              // computed after radGap is known (see below)
        botFanY: 0,              // computed after botRadY (see below)

        // Motherboard: vertical board centre-right of the cutaway. Spans
        // 148..442: 18px clear of the top fan row (bottom edge 130) and 34px
        // of the bottom fan row (top edge 476).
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

        // Cooling loops: two independent closed circuits crossing their
        // radiators into both ends. The CPU loop leaves the BOTTOM of the CPU
        // and runs down the left lane to the bottom rad, then returns up the
        // right lane, across ABOVE the CPU/RAM thermometer bars (y=168), and
        // back down into the TOP of the CPU. The GPU loop leaves the LEFT side
        // of the block (y=353), rises just right of the CPU lane, and returns
        // via the right riser (gpuRiseXr) down into the TOP of the block.
        laneL: 110, laneR: 650,
        loopWidth: 2.5,
        cpuStub: 12,             // CPU loop exit stub below the CPU bottom edge
        cpuReturnY: 168,         // CPU loop return run above the CPU/RAM bars
        gpuSideY: 353,           // GPU loop side connections (block mid-height)
        gpuRiseX: 122,           // GPU loop's left run rises here, just right of the CPU lane (laneL)
        gpuRiseXr: 638,          // GPU loop's right run rises here, 12px left of the CPU lane (symmetry with LHS)
        gpuRunY: 310,            // GPU loop's horizontal run above the block; the GPU pump sits on it

        // Pumps: seated in each loop's front (right-lane) riser. Casing radius
        // 17; impeller hub 4, rim 13, 6 swept vanes.
        pumpR: 17, pumpCpuX: 650, pumpCpuY: 380,
        pumpGpuX: 570,  // GPU pump sits mid-span on the loop's horizontal run (gpuRunY)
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
        botRadThermoY: 0, botRadThermoTextDy: 60,  // derived below (botRadY - 38, follows the slab); readout = bar top + 60 (14px below the bulb, like the rest)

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
        // length); the GPU pump's readout sits just above-left of it on the
        // horizontal run.
        cpuPumpTextX: 626, cpuPumpTextY: 380,
        gpuPumpTextX: 544, gpuPumpTextY: 284,

        // Orientation hint: front of the case is the RIGHT side.
        frontLabelInset: 34
      }

      // Derived values that reference other constants (kept as plain computed
      // fields so L stays a single flat object).
      L.botRadY = H - L.shellInsetBottom - 20 - L.radH   // slab bottom 20px above the case bottom edge (slab 568..594)
      L.topFanY = L.topRadY + L.radH + L.radGap + L.fanR   // fan centre: top edge radGap below the slab
      L.botFanY = L.botRadY - L.radGap - L.fanR            // fan centre: bottom edge radGap above the slab
      L.botRadThermoY = L.botRadY - 38                     // margin readout follows the bottom slab
      L.ramH = L.cpuSize + 24
      L.ramX = L.mbX + L.cpuDx + L.cpuSize + L.ramGapFromCpu
      L.ramY = L.mbY + L.ramDy
      L.cpuX = L.mbX + L.cpuDx
      L.cpuY = L.mbY + L.cpuDy
      L.gpuX = L.mbX + L.gpuDx
      L.gpuY = L.cpuY + L.cpuSize + L.gpuGapBelowCpu
      L.gpuW = L.mbW - 60
      L.pumpGpuY = L.gpuRunY     // GPU pump sits on the loop's horizontal run

      // ---- live readings -------------------------------------------------
      // CPU/GPU/RAM temps resolve through the panel's targets like the Aquaero
      // ones (aq-temp-1/2/3), so rebinding a target moves its number together
      // with its colour/scale; the raw sampler field is the fallback when the
      // bound key has no catalog entry.
      var d = diagram.doc
      var R = {
        cpuT: diagram.boundVal("cpu-temp", d && d.cpu ? d.cpu.temp_c : null),
        gpuT: diagram.boundVal("gpu-temp", d && d.gpu ? d.gpu.temp_c : null),
        ramTemp: diagram.selVal("ram-temp"),   // pick-your-own: hidden until assigned
        cpuRadT: diagram.selVal("aq-temp-1"),   // CPUrad — bottom (CPU-loop) rad
        gpuRadT: diagram.selVal("aq-temp-2"),   // GPUrad — top (GPU-loop) rad
        caseT: diagram.selVal("aq-temp-3"),      // Case — rear of the case
        vramT: diagram.selVal("vram-temp")      // pick-your-own: hidden until assigned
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
      // `bladeColor` lets the caller fade the blades with the fan channel's
      // Ranges-tab range (the caption does the same); falls back to the
      // identity blue when nothing is passed.
      function fan(cx, cy, r, angle, bladeColor) {
        ctx.beginPath()
        ctx.arc(cx, cy, r, 0, 2 * Math.PI)
        fillStroke(diagram.partFill, diagram.partLine, 1.5)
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
        roundRect(L.shellInsetX, L.shellInsetTop, W - 2 * L.shellInsetX,
                  H - L.shellInsetTop - L.shellInsetBottom, L.shellRadius)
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
        // Colour follows the top fans' Ranges-tab range when one is set. Hidden
        // until the user assigns the channel in the Case tab.
        if (diagram.selSensor("aq-fan-3"))
          label("GPU RAD FANS " + Math.round(diagram.fanRpmTop) + "rpm", W / 2, L.topRadY + L.radH + L.gpuCaptionDy,
                diagram.rangeStyle("aq-fan-3", diagram.fanRpmTop, diagram.fanGreen, diagram.labelDim).color, "center")
      }
      function paintFans() {
        // Blade colour fades with each group's Ranges-tab range like the
        // caption does (identity blue while no range is set).
        var topBlade = diagram.rangeStyle("aq-fan-3", diagram.fanRpmTop, diagram.fanBlade, diagram.fanBlade).color
        var botBlade = diagram.rangeStyle("aq-fan-1", diagram.fanRpmBottom, diagram.fanBlade, diagram.fanBlade).color
        for (var i = 0; i < L.fanXs.length; i++)
          fan(L.fanXs[i], L.topFanY, L.fanR, diagram.fanAngleTop, topBlade)
        for (var j = 0; j < L.fanXs.length; j++)
          fan(L.fanXs[j], L.botFanY, L.fanR, diagram.fanAngleBottom, botBlade)
      }
      function paintBottomRad() {
        radSlab(L.botRadY)
        // See the GPU caption note: same 10px visible-gap rule, mirrored above
        // the bottom slab. Colour follows the bottom fans' Ranges-tab range.
        // Hidden until the user assigns the channel in the Case tab.
        if (diagram.selSensor("aq-fan-1"))
          label("CPU RAD FANS " + Math.round(diagram.fanRpmBottom) + "rpm", W / 2, L.botRadY + L.cpuCaptionDy,
                diagram.rangeStyle("aq-fan-1", diagram.fanRpmBottom, diagram.fanGreen, diagram.labelDim).color, "center")
      }

      // ---- motherboard + CPU/RAM/GPU blocks -------------------------------
      function paintBoard() {
        roundRect(L.mbX, L.mbY, L.mbW, L.mbH, L.mbRadius)
        fillStroke(diagram.partFill, diagram.partLine, 1.5)
        label("MOTHERBOARD", L.mbX + L.mbW / 2, L.mbY + L.mbH + L.mbLabelDy, diagram.labelDim, "center")

        // CPU (water block) on the board. Outline follows the cpu-temp target's
        // Ranges-tab range when one is set, else the 30–90°C die gradient.
        roundRect(L.cpuX, L.cpuY, L.cpuSize, L.cpuSize, L.cpuRadius)
        fillStroke(diagram.radFill, diagram.rangeStyle("cpu-temp", R.cpuT, diagram.coolBlue, diagram.dieColor(R.cpuT), 30, 90).color, 2)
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
        fillStroke(diagram.radFill, diagram.rangeStyle("gpu-temp", R.gpuT, diagram.coolBlue, diagram.dieColor(R.gpuT), 30, 90).color, 2)
        label("GPU", L.gpuX + L.gpuW / 2, L.gpuY + L.gpuH / 2, diagram.label, "center")
        // Small VRAM reading in the GPU's top-left corner (vram-temp target).
        // Pick-your-own: hidden until assigned in the Case tab.
        if (diagram.selSensor("vram-temp"))
          label("VRAM " + fmtT(R.vramT), L.gpuX + 8, L.gpuY + 12,
                diagram.rangeStyle("vram-temp", R.vramT, diagram.coolBlue, diagram.dieColor(R.vramT), 30, 90).color, "left")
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
          [L.gpuX, L.gpuSideY],                                   // GPU block left side
          [L.gpuRiseX, L.gpuSideY],                              // left, stopping short of the CPU lane
          [L.gpuRiseX, L.topRadY + 13],                          // straight up through the top slab centre
          [L.gpuRiseXr, L.topRadY + 13],                         // across the slab to the right riser
          [L.gpuRiseXr, L.gpuRunY],                                // down, clearing the CPU pump (casing top 363)
          [440, L.gpuRunY],                                        // left above the GPU block
          [440, L.gpuY]                                          // down into the GPU block's top
        ]
        // CPU circuit — closed loop via the bottom radiator; colour = CPUrad
        // heat (its Ranges-tab range when one is set, else the 20–40°C band).
        ctx.lineWidth = L.loopWidth
        ctx.strokeStyle = diagram.rangeStyle("aq-temp-1", R.cpuRadT, diagram.coolBlue, diagram.coolantColor(R.cpuRadT), 20, 40).color
        strokePath(cpuLoop)
        // GPU circuit — closed loop via the top radiator, into both ends;
        // colour = GPUrad heat (its Ranges-tab range when one is set, else
        // the 30–40°C band).
        ctx.strokeStyle = diagram.rangeStyle("aq-temp-2", R.gpuRadT, diagram.coolBlue, diagram.coolantColor(R.gpuRadT, 30, 40), 30, 40).color
        strokePath(gpuLoop)
      }

      // ---- pumps -----------------------------------------------------------
      // Each pump sits on its own loop's front (right-lane) riser. The casing is
      // filled with the loop's coolant colour — the same fluid as the tubing —
      // so the pump reads as a fluid-filled chamber the line runs into.
      function paintPumps() {
        // Casing colour = the loop's coolant heat, same range-driven colour as
        // the tubing (Ranges-tab range when set, else the hardcoded band).
        pump(L.pumpCpuX, L.pumpCpuY, diagram.pumpAngleCpu,
             diagram.rangeStyle("aq-temp-1", R.cpuRadT, diagram.coolBlue, diagram.coolantColor(R.cpuRadT), 20, 40).color)
        pump(L.pumpGpuX, L.pumpGpuY, diagram.pumpAngleGpu,
             diagram.rangeStyle("aq-temp-2", R.gpuRadT, diagram.coolBlue, diagram.coolantColor(R.gpuRadT, 30, 40), 30, 40).color)
      }

      // ---- live readings overlay ----------------------------------------
      // Drawn last so the thermometers and readouts sit on top of the tubing.
      // Every reading goes through rangeStyle(): with a Ranges-tab range set
      // for its sensor, the fill scales to that range and the colour fades
      // base→red across it (same curve as the panel's readouts); without one
      // each element keeps its own hardcoded heat scale — the radiator
      // thermometers on their loop's band, CPU/GPU thermometers on their
      // block's die window (R2-17 harmonisation), RAM on DIMM heat, the case
      // reading neutral.
      function paintThermometers() {
        // Block thermometers — one unified size (bar h=34), each sitting 18px to
        // the right of its block; the temp is centred below the bulb (matching the
        // margin readouts). CPU and RAM are vertically centred on their block; the
        // GPU one sits 10px above its block centre by request. Windows match the
        // element each thermometer belongs to (R2-17): CPU/GPU use their block's
        // 30–90 die window, so block and thermometer read the same colour at the
        // same temperature.
        var cpuS = diagram.rangeStyle("cpu-temp", R.cpuT, diagram.coolBlue, diagram.dieColor(R.cpuT), 30, 90)
        thermometer(372, 206, L.thermoBarH, R.cpuT, cpuS.color, cpuS.lo, cpuS.hi)
        tempTextCentred(fmtT(R.cpuT), 372, 266, cpuS.color)
        var gpuS = diagram.rangeStyle("gpu-temp", R.gpuT, diagram.coolBlue, diagram.dieColor(R.gpuT), 30, 90)
        thermometer(488, 326, L.thermoBarH, R.gpuT, gpuS.color, gpuS.lo, gpuS.hi)
        tempTextCentred(fmtT(R.gpuT), 488, 386, gpuS.color)
        // RAM thermometer — pick-your-own: hidden until assigned in the Case tab.
        if (diagram.selSensor("ram-temp")) {
          var ramS = diagram.rangeStyle("ram-temp", R.ramTemp, diagram.coolBlue, diagram.coolantColor(R.ramTemp, 30, 70), 30, 70)
          thermometer(480, 219, L.thermoBarH, R.ramTemp, ramS.color, ramS.lo, ramS.hi)
          tempTextCentred(fmtT(R.ramTemp), 480, 279, ramS.color)
        }
        // Margin readouts (x=42) — one unified bar size (h=34), evenly spaced:
        // TOP RAD near the top, CASE centred on the case midline (y=300), BOT RAD
        // near the bottom. Each temp sits centred 14px below its bulb. All three
        // are pick-your-own aquaero channels: bar + label + readout stay hidden
        // until the channel is assigned in the Case tab.
        // Top radiator (GPU loop) coolant — window matches the GPU loop's
        // 30–40 band so tubing, pump and thermometer agree (R2-17).
        if (diagram.selSensor("aq-temp-2")) {
          var topS = diagram.rangeStyle("aq-temp-2", R.gpuRadT, diagram.coolBlue, diagram.coolantColor(R.gpuRadT, 30, 40), 30, 40)
          thermometer(L.marginX, L.topRadY + L.topRadThermoDy, L.marginBarH, R.gpuRadT, topS.color, topS.lo, topS.hi)
          tempTextCentred(fmtT(R.gpuRadT), L.marginX, L.topRadY + L.topRadThermoTextDy, topS.color)
        }
        // Case temperature — rear of the case (left wall), centred. Keeps its
        // "CASE" label above the bar; neutral until a range is set for it.
        if (diagram.selSensor("aq-temp-3")) {
          var caseS = diagram.rangeStyle("aq-temp-3", R.caseT, diagram.label, diagram.label, 0, 50)
          thermometer(L.marginX, L.caseThermoY, L.marginBarH, R.caseT, caseS.color, caseS.lo, caseS.hi)
          label("CASE", L.marginX, L.caseThermoY + L.caseLabelDy, diagram.labelDim, "center")
          tempTextCentred(fmtT(R.caseT), L.marginX, L.caseThermoY + L.caseTextDy, caseS.color)
        }
        // Bottom radiator (CPU loop) coolant. Bar tracks the bottom rad slab;
        // the bar top derives from the slab (botRadY - 38). Window matches the
        // CPU loop's 20–40 band (R2-17).
        if (diagram.selSensor("aq-temp-1")) {
          var botS = diagram.rangeStyle("aq-temp-1", R.cpuRadT, diagram.coolBlue, diagram.coolantColor(R.cpuRadT), 20, 40)
          thermometer(L.marginX, L.botRadThermoY, L.marginBarH, R.cpuRadT, botS.color, botS.lo, botS.hi)
          tempTextCentred(fmtT(R.cpuRadT), L.marginX, L.botRadThermoY + L.botRadThermoTextDy, botS.color)
        }
        // Pump RPM readouts beside each impeller, colour-matched to the pump/loop
        // they belong to (fan green fade when their channel has a range); just
        // the RPM value, no label. Hidden until the pump channel is assigned.
        if (diagram.selSensor("aq-fan-2"))
          tempTextRight(Math.round(diagram.pumpRpmCpu) + " RPM", L.cpuPumpTextX, L.cpuPumpTextY,
                        diagram.rangeStyle("aq-fan-2", diagram.pumpRpmCpu, diagram.fanGreen, diagram.label).color)
        if (diagram.selSensor("aq-fan-4"))
          tempText(Math.round(diagram.pumpRpmGpu) + " RPM", L.gpuPumpTextX, L.gpuPumpTextY,
                   diagram.rangeStyle("aq-fan-4", diagram.pumpRpmGpu, diagram.fanGreen, diagram.label).color)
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