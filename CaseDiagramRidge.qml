pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// Fractal Ridge variant of CaseDiagram.qml — same schematic style, palette and
// live-binding plumbing, drawn for the Ridge's sandwich layout:
//
//   * console case, side cutaway face-on to the side panel (the perforated one
//     the GPU + CPU fans show through), standing vertical.
//   * ITX motherboard in the LOWER half, mounted flat against the panel
//     (components facing the viewer), low-profile CPU cooler (70 mm clearance)
//     blowing across the board.
//   * GPU in the UPPER half on a riser card, parallel to the board but in its
//     own compartment, its two axial fans facing the panel — drawn as two
//     independently spinning fan groups (GPU fan 1 / GPU fan 2 are separately
//     controlled channels; neither drives the other).
//   * two 80 mm bottom intake fans; the GPU's fans and the top 2x80 mm fans
//     exhaust — air flows bottom → top. SFX PSU bottom-right.
//
// Air-cooled build: no pumps, no coolant loops — the CPU loop/pump sections of
// CaseDiagram.qml are replaced by the air-cooler fan.
//
// Live wiring (host.metrics, bound targets, Ranges-tab colours) is identical in
// mechanism to CaseDiagram.qml, but the targets here are generic catalog keys
// (no aquaero dependency): cpu-temp, gpu-temp, ram-temp, case-temp, plus the
// fan channels gpu-fan-1 / gpu-fan-2 / exhaust-fan / intake-fan / cpu-fan.
// Rebind them in the panel and every readout, colour and spin rate follows.
Item {
  id: diagram

  // Fan blade rotation — one angle per channel so each fan group spins at its
  // own live RPM (they are controlled separately). A timer advances all five
  // each tick.
  property real fanAngleGpu1: 0
  property real fanAngleGpu2: 0
  property real fanAngleExhaust: 0
  property real fanAngleIntake: 0
  property real fanAngleCpuFan: 0
  onFanAngleGpu1Changed: canvas.requestPaint()
  onFanAngleGpu2Changed: canvas.requestPaint()
  onFanAngleExhaustChanged: canvas.requestPaint()
  onFanAngleIntakeChanged: canvas.requestPaint()
  onFanAngleCpuFanChanged: canvas.requestPaint()

  // Panel.qml root — live sensor values are read from host.metrics each
  // repaint. (Wired in Panel.qml; null until then, so the diagram draws its
  // static form.)
  property var host: null

  // Latest sampler document (host.metrics), re-read so the Canvas repaints on
  // every sample. Drives the thermometers and the fan RPM/spin readouts.
  property var doc: host && host.metrics ? host.metrics : null
  onDocChanged: canvas.requestPaint()
  // Ranges-tab changes bump the host's paintRevision and the diagram reads
  // ranges/colours each repaint — request one when that happens.
  Connections {
    target: diagram.host
    function onPaintRevisionChanged() { canvas.requestPaint() }
  }

  // Resolve a catalog target ("gpu-fan-1", "case-temp", …) to its live sensor
  // through the panel's own binding + label system, so the diagram always shows
  // the same channel the panel labels instead of hardcoded indices.
  function sensorVal(target) {
    if (!host) return null
    var key = host.boundKey(target)
    if (!key) return null
    var s = host.sensorByKey(key)
    return s && s.value !== null && s.value !== undefined ? s.value : null
  }
  // Value for a target via its bound sensor, falling back to the raw sampler
  // field when the bound key has no catalog entry.
  function boundVal(target, fallback) {
    var v = sensorVal(target)
    return v !== null && v !== undefined ? v : fallback
  }
  // Opt-in resolution for the RAM temp and case temp: these resolve ONLY
  // through the sensor picked in the Case tab (no sampler defaults, no raw
  // fallback), so an unassigned channel reads null and its readout stays
  // hidden. selSensor() doubles as the "is it assigned?" check for the draw
  // code (fan captions, thermometers).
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
  // Display name for a target (the user's panel label), falling back to a role
  // name when the panel hasn't labelled it.
  function targetName(target, fallback) {
    if (host) {
      var n = host.targetName(target)
      if (n) return n
    }
    return fallback
  }

  // Component (die) heat → colour, for the CPU/GPU block outlines. Die temps
  // run hotter than ambient, so this maps ~30°C (idle → cool blue) to ~90°C
  // (max → hot red), linear between and clamped at both ends.
  function dieColor(t) {
    var f = Math.max(0, Math.min(1, ((t || 0) - 30) / (90 - 30)))
    var r = Math.round(0x7d + (0xf7 - 0x7d) * f)
    var g = Math.round(0xcf + (0x76 - 0xcf) * f)
    var b = Math.round(0xff + (0x8e - 0xff) * f)
    return "#" + ((1 << 24) | (r << 16) | (g << 8) | b).toString(16).slice(1)
  }

  // Ranges-tab integration: one helper every live-coloured element goes
  // through (same contract as CaseDiagram.qml). With a manual range set for
  // the sensor, the element takes that range — thermometer fills scale to
  // [min, max] and the colour fades base→red across it. With no range set the
  // element keeps its own default scale, but a picked swatch or gradual-off
  // still applies. Returns { color, lo, hi }.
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
    if (rng)
      out.color = diagram.host.fadeColor(base, value, rng)
    else if (defLo !== undefined && defHi !== undefined)
      out.color = diagram.host.fadeColor(base, value, { min: defLo, max: defHi })
    else
      out.color = diagram.host.hexColor(base)
    return out
  }

  // Fan channels. The two GPU fans are SEPARATE channels — each has its own
  // angle, RPM, caption and spin rate, so one can ramp while the other stays
  // put (zero-RPM / stop mode shows a stationary blade set). Top exhaust,
  // bottom intake and the CPU cooler fan are each their own channel too. All
  // are pick-your-own: unassigned, they read 0 and stay still.
  readonly property real fanRpmGpu1: selVal("gpu-fan-1") || 0
  readonly property real fanRpmGpu2: selVal("gpu-fan-2") || 0
  readonly property real fanRpmExhaust: selVal("exhaust-fan") || 0
  readonly property real fanRpmIntake: selVal("intake-fan") || 0
  readonly property real fanRpmCpuFan: selVal("cpu-fan") || 0

  // Spin rate (radians per 50 ms tick) for a rotating element, normalised to
  // its channel's Ranges-tab range when one is set: range-min spins at
  // `minSpin`, range-max at `maxSpin`, linear between and clamped at both
  // ends. With no range set the element keeps its own fallback scale.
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

  // Advance the blades on a fixed cadence. Runs only while the CASE tab is
  // actually showing (host.mainTab === 2); a child item's own `visible` stays
  // true when its parent tab is hidden, so we gate on the tab condition.
  Timer {
    id: fanSpin
    interval: 50
    running: diagram.host && diagram.host.opened && diagram.host.mainTab === 2
    repeat: true
    onTriggered: {
      var twoPi = 2 * Math.PI
      // Fans: 0–2500 RPM fallback window, 0–0.5 rad/tick envelope. Each GPU
      // fan steps on its own channel's RPM; unassigned channels don't spin.
      if (diagram.selSensor("gpu-fan-1"))
        diagram.fanAngleGpu1 = (diagram.fanAngleGpu1
            + diagram.rangeSpin("gpu-fan-1", diagram.fanRpmGpu1, 0, 2500, 0, 0.5)) % twoPi
      if (diagram.selSensor("gpu-fan-2"))
        diagram.fanAngleGpu2 = (diagram.fanAngleGpu2
            + diagram.rangeSpin("gpu-fan-2", diagram.fanRpmGpu2, 0, 2500, 0, 0.5)) % twoPi
      if (diagram.selSensor("exhaust-fan"))
        diagram.fanAngleExhaust = (diagram.fanAngleExhaust
            + diagram.rangeSpin("exhaust-fan", diagram.fanRpmExhaust, 0, 2500, 0, 0.5)) % twoPi
      if (diagram.selSensor("intake-fan"))
        diagram.fanAngleIntake = (diagram.fanAngleIntake
            + diagram.rangeSpin("intake-fan", diagram.fanRpmIntake, 0, 2500, 0, 0.5)) % twoPi
      if (diagram.selSensor("cpu-fan"))
        diagram.fanAngleCpuFan = (diagram.fanAngleCpuFan
            + diagram.rangeSpin("cpu-fan", diagram.fanRpmCpuFan, 0, 2500, 0, 0.5)) % twoPi
    }
  }

  readonly property real logicalWidth: 760
  readonly property real logicalHeight: 616

  // Palette: the plugin's hardcoded Tokyo Night tokens (same as CaseDiagram).
  readonly property color bg: "#1a1b26"
  readonly property color caseLine: "#414868"
  readonly property color partFill: "#24283b"
  readonly property color partLine: "#565f89"
  readonly property color coolBlue: "#7dcfff"
  readonly property color fanGreen: "#9ece6a"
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
        // Case shell: the Ridge stands vertical — a tall rounded slab. The
        // cutaway looks face-on at the perforated side panel.
        shellInsetX: 110, shellInsetTop: 2, shellInsetBottom: 2, shellRadius: 10,
        // Front side-panel line: solid line 3px inside the case's right (front)
        // edge, same style as CaseDiagram.qml's glass edge. frontLineX =
        // W - shellInsetX - 3 = 760 - 110 - 3.
        frontLineX: 647, frontLineY0: 30, frontLineY1: H - 30,

        // Compartment divider: the GPU sits in its own compartment above the
        // board, separated by a slab (the case's internal shroud floor).
        divY: 300, divH: 8, divX: 130, divW: 500,

        // GPU compartment (upper half): GPU parallel to the panel, its two
        // axial fans facing the viewer and exhausting through the top.
        gpuX: 210, gpuY: 90, gpuW: 330, gpuH: 150, gpuRadius: 4,
        gpuFanR: 56,
        gpuFan1Dx: 95,           // fan 1 centre = gpuX + gpuFan1Dx, mid-height
        gpuFan2Dx: 235,          // fan 2 centre = gpuX + gpuFan2Dx
        // Bottom intake fans (2x80 mm, same size as the top exhaust): air
        // enters low and leaves through the top exhaust + GPU fans.
        inFanR: 20, inFanY: 560, inFan1X: 520, inFan2X: 590,
        // Top exhaust fans (2x80 mm; middle position empty in this build).
        topFanR: 20, topFanY: 34, topFanXs: [250, 550],

        // Motherboard compartment (lower half): ITX board flat against the
        // panel, components facing the viewer. Low-profile CPU cooler left of
        // centre, RAM sticks right of it, SFX PSU bottom-right.
        mbX: 180, mbY: 340, mbW: 240, mbH: 240, mbRadius: 4,   // square ITX board
        mbLabelDy: 14,   // board title sits inside the board's top edge
        // Low-profile CPU cooler: square fin stack with its fan centred on the
        // stack's top edge (fan blows down through the fins).
        lpCpuDx: 20, lpCpuDy: 44, lpCpuW: 88, lpCpuH: 88, lpCpuRadius: 3,  // square cooler block
        lpFanR: 30, lpFanDy: 44,   // fan centred on the CPU block (see derived)
        // RAM: two vertical sticks right of the cooler.
        ramDx: 155, ramDy: 44, ramW: 44, ramH: 0,  // ramH set below
        ramRadius: 3, ramStickInsetX: 14, ramStickStep: 16, ramStickInsetY: 8,
        ramLabelDy: 12,
        // SFX PSU: bracket-mounted box, bottom-right of the compartment.
        psuX: 490, psuY: 395, psuW: 130, psuH: 120, psuRadius: 3,

        // Thermometers: glass tube width 7, bulb radius 6, bar h=34. Block
        // thermometers sit 18px to the right of their block; the temp is
        // centred below the bulb.
        thermoTubeW: 7, thermoBulbR: 6, thermoBarH: 34,
        blockThermoDx: 18, blockThermoTextDy: 60,
        // Case thermometer lives inside the case, in the empty strip left of
        // the motherboard (lower compartment).
        caseThermoX: 145, caseThermoY: 400, caseThermoBarH: 34, caseThermoTextDy: 60,

        // Orientation hint: the case front (I/O + power button) is the RIGHT
        // side in this face-on cutaway. Label right-aligns 14px inside the
        // case's right edge (x = W - shellInsetX - 14).
        frontLabelInset: 124
      }

      // Derived values that reference other constants.
      L.ramH = L.lpCpuH + 24
      L.ramX = L.mbX + L.ramDx
      L.ramY = L.mbY + L.ramDy
      L.gpuFan1X = L.gpuX + L.gpuFan1Dx
      L.gpuFan2X = L.gpuX + L.gpuFan2Dx
      L.gpuFanY = L.gpuY + L.gpuH / 2
      L.lpCpuX = L.mbX + L.lpCpuDx
      L.lpCpuY = L.mbY + L.lpCpuDy
      // Cooler fan: centred on the CPU block, both axes.
      L.lpFanX = L.lpCpuX + L.lpCpuW / 2
      L.lpFanY = L.lpCpuY + L.lpCpuH / 2

      // ---- live readings -------------------------------------------------
      // CPU/GPU/RAM temps resolve through the panel's targets like the rest,
      // so rebinding a target moves its number together with its colour/scale;
      // the raw sampler field is the fallback when the bound key has no
      // catalog entry.
      var d = diagram.doc
      var R = {
        cpuT: diagram.boundVal("cpu-temp", d && d.cpu ? d.cpu.temp_c : null),
        gpuT: diagram.boundVal("gpu-temp", d && d.gpu ? d.gpu.temp_c : null),
        ramTemp: diagram.selVal("ram-temp"),   // pick-your-own: hidden until assigned
        caseT: diagram.selVal("case-temp"),     // pick-your-own: hidden until assigned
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
      // Centred variant that measures only the numeric part (text before a
      // trailing "°"), so the degree symbol doesn't push the digits left of
      // the thermometer's centre.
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
      // rising from the bulb, scaled to [tMin, tMax] °C.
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
      // Front side-panel line: solid, 3px inside the case's right edge, same
      // style as CaseDiagram.qml's glass edge.
      function paintFrontLine() {
        ctx.strokeStyle = diagram.partLine
        ctx.lineWidth = 3
        ctx.beginPath()
        ctx.moveTo(L.frontLineX, L.frontLineY0)
        ctx.lineTo(L.frontLineX, L.frontLineY1)
        ctx.stroke()
      }
      // ---- case shell ----------------------------------------------------
      function paintCaseShell() {
        roundRect(L.shellInsetX, L.shellInsetTop, W - 2 * L.shellInsetX,
                  H - L.shellInsetTop - L.shellInsetBottom, L.shellRadius)
        fillStroke(diagram.bg, diagram.caseLine, 2)
        paintFrontLine()
      }

      // ---- GPU compartment ------------------------------------------------
      // Divider slab, GPU block with its two independent fans, the two bottom
      // intake fans, and the top exhaust fans.
      function paintGpuCompartment() {
        // Compartment divider (shroud floor between GPU and board) — drawn in
        // the case line colour so it reads as part of the shell.
        roundRect(L.divX, L.divY, L.divW, L.divH, 2)
        fillStroke(diagram.caseLine, diagram.caseLine, 1.5)

        // GPU block: parallel to the panel, its two axial fans facing the
        // viewer. Outline follows the gpu-temp target's Ranges-tab range.
        roundRect(L.gpuX, L.gpuY, L.gpuW, L.gpuH, L.gpuRadius)
        fillStroke(diagram.partFill, diagram.rangeStyle("gpu-temp", R.gpuT, diagram.coolBlue, diagram.dieColor(R.gpuT), 30, 90).color, 2)
        label("GPU", L.gpuX + L.gpuW / 2, L.gpuY + 16, diagram.label, "center")
        // Small VRAM reading in the GPU's top-left corner (vram-temp target).
        // Pick-your-own: hidden until assigned in the Case tab.
        if (diagram.selSensor("vram-temp"))
          label("VRAM " + fmtT(R.vramT), L.gpuX + 10, L.gpuY + 16,
                diagram.rangeStyle("vram-temp", R.vramT, diagram.coolBlue, diagram.dieColor(R.vramT), 30, 90).color, "left")

        // The two GPU fans — separately controlled channels, each spinning on
        // its own RPM. Captions show each fan's live speed + panel label.
        var g1 = diagram.rangeStyle("gpu-fan-1", diagram.fanRpmGpu1, diagram.fanBlade, diagram.fanBlade).color
        var g2 = diagram.rangeStyle("gpu-fan-2", diagram.fanRpmGpu2, diagram.fanBlade, diagram.fanBlade).color
        fan(L.gpuFan1X, L.gpuFanY, L.gpuFanR, diagram.fanAngleGpu1, g1)
        fan(L.gpuFan2X, L.gpuFanY, L.gpuFanR, diagram.fanAngleGpu2, g2)
        // Captions hidden until each fan channel is assigned in the Case tab.
        if (diagram.selSensor("gpu-fan-1"))
          label("GPU FAN 1 " + Math.round(diagram.fanRpmGpu1) + "rpm",
                L.gpuFan1X, L.gpuY + L.gpuH + 16,
                diagram.rangeStyle("gpu-fan-1", diagram.fanRpmGpu1, diagram.fanGreen, diagram.labelDim).color, "center")
        if (diagram.selSensor("gpu-fan-2"))
          label("GPU FAN 2 " + Math.round(diagram.fanRpmGpu2) + "rpm",
                L.gpuFan2X, L.gpuY + L.gpuH + 16,
                diagram.rangeStyle("gpu-fan-2", diagram.fanRpmGpu2, diagram.fanGreen, diagram.labelDim).color, "center")

        // Front-bottom intake fans (2), spinning with the intake-fan channel.
        var ic = diagram.rangeStyle("intake-fan", diagram.fanRpmIntake, diagram.fanBlade, diagram.fanBlade).color
        fan(L.inFan1X, L.inFanY, L.inFanR, diagram.fanAngleIntake, ic)
        fan(L.inFan2X, L.inFanY, L.inFanR, diagram.fanAngleIntake, ic)
        label("BOTTOM INTAKE", (L.inFan1X + L.inFan2X) / 2, L.inFanY + L.inFanR + 17,
              diagram.rangeStyle("intake-fan", diagram.fanRpmIntake, diagram.fanGreen, diagram.labelDim).color, "center")

        // Top exhaust fans (2x80 mm, middle position empty) — spinning with
        // the exhaust-fan channel.
        var tc = diagram.rangeStyle("exhaust-fan", diagram.fanRpmExhaust, diagram.fanBlade, diagram.fanBlade).color
        for (var i = 0; i < L.topFanXs.length; i++)
          fan(L.topFanXs[i], L.topFanY, L.topFanR, diagram.fanAngleExhaust, tc)
        label("80mm EXHAUST", W / 2, L.shellInsetTop + 20,
              diagram.rangeStyle("exhaust-fan", diagram.fanRpmExhaust, diagram.fanGreen, diagram.labelDim).color, "center")
      }

      // ---- motherboard compartment ---------------------------------------
      function paintBoard() {
        roundRect(L.mbX, L.mbY, L.mbW, L.mbH, L.mbRadius)
        fillStroke(diagram.partFill, diagram.partLine, 1.5)
        label("ITX MOTHERBOARD", L.mbX + L.mbW / 2, L.mbY + L.mbLabelDy, diagram.labelDim, "center")

        // Low-profile CPU cooler: fin stack + horizontal fan. Outline follows
        // the cpu-temp target's Ranges-tab range.
        roundRect(L.lpCpuX, L.lpCpuY, L.lpCpuW, L.lpCpuH, L.lpCpuRadius)
        fillStroke(diagram.partFill, diagram.rangeStyle("cpu-temp", R.cpuT, diagram.coolBlue, diagram.dieColor(R.cpuT), 30, 90).color, 2)
        // Label sits below the block so the centred fan doesn't cover it.
        label("CPU", L.lpCpuX + L.lpCpuW / 2, L.lpCpuY + L.lpCpuH + 14, diagram.label, "center")
        // Cooler fan — its own cpu-fan channel, centred on the cooler
        // block, both axes.
        fan(L.lpFanX, L.lpFanY, L.lpFanR, diagram.fanAngleCpuFan,
            diagram.rangeStyle("cpu-fan", diagram.fanRpmCpuFan, diagram.fanBlade, diagram.fanBlade).color)

        // RAM modules (vertical sticks) right of the cooler.
        roundRect(L.ramX, L.ramY, L.ramW, L.ramH, L.ramRadius)
        fillStroke(diagram.partFill, diagram.partLine, 1.5)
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

        // SFX PSU: bracket-mounted box, bottom-right.
        roundRect(L.psuX, L.psuY, L.psuW, L.psuH, L.psuRadius)
        fillStroke(diagram.partFill, diagram.partLine, 1.5)
        label("SFX PSU", L.psuX + L.psuW / 2, L.psuY + L.psuH / 2, diagram.label, "center")
      }

      // ---- live readings overlay ----------------------------------------
      // Drawn last so the thermometers and readouts sit on top. Every reading
      // goes through rangeStyle(): with a Ranges-tab range set, the fill scales
      // to that range and the colour fades base→red across it; without one each
      // element keeps its own hardcoded heat scale.
      function paintThermometers() {
        // GPU block thermometer — right of the GPU box, vertically centred on
        // it; temp centred below the bulb. 30–90 die window.
        var gpuS = diagram.rangeStyle("gpu-temp", R.gpuT, diagram.coolBlue, diagram.dieColor(R.gpuT), 30, 90)
        var gpuThermoY = L.gpuY + L.gpuH / 2 - 23   // centres the tube+bulb on the GPU
        thermometer(560, gpuThermoY, L.thermoBarH, R.gpuT, gpuS.color, gpuS.lo, gpuS.hi)
        tempTextCentred(fmtT(R.gpuT), 560, gpuThermoY + L.blockThermoTextDy, gpuS.color)

        // CPU thermometer — right of the low-profile cooler.
        var cpuS = diagram.rangeStyle("cpu-temp", R.cpuT, diagram.coolBlue, diagram.dieColor(R.cpuT), 30, 90)
        thermometer(L.lpCpuX + L.lpCpuW + L.blockThermoDx, L.lpCpuY, L.thermoBarH, R.cpuT, cpuS.color, cpuS.lo, cpuS.hi)
        tempTextCentred(fmtT(R.cpuT), L.lpCpuX + L.lpCpuW + L.blockThermoDx, L.lpCpuY + L.blockThermoTextDy, cpuS.color)

        // RAM thermometer — right of the RAM sticks. Pick-your-own: hidden
        // until a sensor is assigned in the Case tab.
        if (diagram.selSensor("ram-temp")) {
          var ramS = diagram.rangeStyle("ram-temp", R.ramTemp, diagram.coolBlue, diagram.dieColor(R.ramTemp), 30, 80)
          thermometer(L.ramX + L.ramW + L.blockThermoDx, L.ramY, L.thermoBarH, R.ramTemp, ramS.color, ramS.lo, ramS.hi)
          tempTextCentred(fmtT(R.ramTemp), L.ramX + L.ramW + L.blockThermoDx, L.ramY + L.blockThermoTextDy, ramS.color)
        }

        // Case thermometer — inside the case, left of the board; neutral until
        // a range is set. Pick-your-own: hidden until assigned in the Case tab.
        if (diagram.selSensor("case-temp")) {
          var caseS = diagram.rangeStyle("case-temp", R.caseT, diagram.label, diagram.label, 0, 50)
          thermometer(L.caseThermoX, L.caseThermoY, L.caseThermoBarH, R.caseT, caseS.color, caseS.lo, caseS.hi)
          label("CASE", L.caseThermoX, L.caseThermoY - 12, diagram.labelDim, "center")
          tempTextCentred(fmtT(R.caseT), L.caseThermoX, L.caseThermoY + L.caseThermoTextDy, caseS.color)
        }
      }

      // ---- orientation hint ---------------------------------------------
      function paintOrientationHint() {
        // Below the divider (which crosses mid-height) so it never overlaps it.
        label("FRONT", W - L.frontLabelInset, L.divY + L.divH + 16, diagram.labelDim, "right")
      }

      // ---- paint order (z-order: later calls draw on top) ----------------
      paintCaseShell()
      paintGpuCompartment()
      paintBoard()
      paintThermometers()
      paintOrientationHint()

      ctx.restore()
    }
  }
}