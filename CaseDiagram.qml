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

      // ---- live readings -------------------------------------------------
      // CPU/GPU/VRAM come straight from the sampler document. The Aquaero
      // coolant/case temps are resolved through the panel's targets
      // (aq-temp-1/2/3), so they always match the channels the user labelled
      // (CPUrad / GPUrad / Case) — no hardcoded hwmon indices.
      var d = diagram.doc
      var cpuT = d && d.cpu ? d.cpu.temp_c : null
      var gpuT = d && d.gpu ? d.gpu.temp_c : null
      var ramTemp = d && d.ram ? d.ram.ram_temp_c : null
      var cpuRadT = diagram.aqVal("aq-temp-1")   // CPUrad — bottom (CPU-loop) rad
      var gpuRadT = diagram.aqVal("aq-temp-2")   // GPUrad — top (GPU-loop) rad
      var caseT = diagram.aqVal("aq-temp-3")     // Case — rear of the case

      function fmtT(v) {
        return (v === null || v === undefined) ? "—" : Math.round(v) + "°"
      }
      // Small vertical thermometer: glass tube + round bulb, coloured fill
      // rising from the bulb. The fill is scaled to [tMin, tMax] °C (default
      // 0–90) so each reading sits at a meaningful height instead of bunching
      // up near the bottom.
      function thermometer(cx, topY, h, value, color, tMin, tMax) {
        var tw = 7, br = 6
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

      // ---- case shell ----------------------------------------------------
      // Outer chassis with a slight rounded corner; front (right) and top are
      // the glass panels of the KING 95 PRO, drawn as a brighter edge.
      roundRect(20, 16, W - 40, H - 32, 10)
      fillStroke(diagram.bg, diagram.caseLine, 2)
      // Glass front panel hint: brighter right edge (front = pump side).
      ctx.strokeStyle = diagram.partLine
      ctx.lineWidth = 3
      ctx.beginPath()
      ctx.moveTo(W - 23, 30)
      ctx.lineTo(W - 23, H - 30)
      ctx.stroke()

      // ---- top radiator + 3 fans (exhaust) ------------------------------
      // Radiator slab across the top, fans mounted 20px clear of it; the
      // caption sits in the gap between the fan row and the motherboard.
      var radGap = 30   // clearance between each fan row and its radiator
      var topRadY = 20  // slab spans 20..46; fans 76..128 -> 30px gap below it
      roundRect(70, topRadY, W - 140, 26, 4)
      fillStroke(diagram.radFill, diagram.partLine, 1.5)
      // Fin hatch on the radiator.
      ctx.strokeStyle = diagram.partLine
      ctx.lineWidth = 1
      for (var fx = 80; fx < W - 80; fx += 10) {
        ctx.beginPath()
        ctx.moveTo(fx, topRadY + 4)
        ctx.lineTo(fx, topRadY + 22)
        ctx.stroke()
      }
      // Radiator captions: 10px visible gap to the slab, both sides.
      // Measured on the live render (grim + row-ink scan): 12px monospace with
      // textBaseline "middle" puts the dense ink ~6px above and ~1.5px below
      // the anchor, so offsets are slabEdge ± (10 + ink offset) -> +18 below
      // the top slab, -13 above the bottom slab. After any font/geometry
      // change, re-measure with a screenshot — don't re-guess.
      label("GPU RAD FANS " + Math.round(diagram.fanRpmTop) + "rpm", W / 2, topRadY + 26 + 18, diagram.labelDim, "center")

      function fan(cx, cy, r, angle) {
        // Fan ring + hub + 5 blades, rotated by `angle` so the group spins.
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
      var fanR = 26
      var fanY = topRadY + 26 + radGap + fanR   // fan centre: top edge radGap below the slab
      fan(180, fanY, fanR, diagram.fanAngleTop)
      fan(380, fanY, fanR, diagram.fanAngleTop)
      fan(580, fanY, fanR, diagram.fanAngleTop)

      // ---- bottom radiator + 3 fans (intake) ----------------------------
      // Mirrors the top: slab radGap clear of the fans, caption in the gap to
      // the board. The CPU loop's bottom run passes through the slab centre.
      var bFanY = H - 112
      fan(180, bFanY, fanR, diagram.fanAngleBottom)
      fan(380, bFanY, fanR, diagram.fanAngleBottom)
      fan(580, bFanY, fanR, diagram.fanAngleBottom)
      var botRadY = H - 86 + radGap   // slab top = fan bottom + radGap (slab 544..570)
      roundRect(70, botRadY, W - 140, 26, 4)
      fillStroke(diagram.radFill, diagram.partLine, 1.5)
      ctx.strokeStyle = diagram.partLine
      ctx.lineWidth = 1
      for (var bx = 80; bx < W - 80; bx += 10) {
        ctx.beginPath()
        ctx.moveTo(bx, botRadY + 4)
        ctx.lineTo(bx, botRadY + 22)
        ctx.stroke()
      }
      // See the GPU caption comment above: same 10px visible-gap rule,
      // mirrored above the bottom slab.
      label("CPU RAD FANS " + Math.round(diagram.fanRpmBottom) + "rpm", W / 2, botRadY - 13, diagram.labelDim, "center")

      // ---- motherboard (vertical, centre-right of the cutaway) ----------
      // Spans 148..442: 20px clear of the top fan row (bottom edge 128) and
      // 20px of the bottom fan row (top edge 462).
      var mbX = 250, mbY = 148, mbW = 260, mbH = 294
      roundRect(mbX, mbY, mbW, mbH, 4)
      fillStroke(diagram.partFill, diagram.partLine, 1.5)
      label("MOTHERBOARD", mbX + mbW / 2, mbY + mbH - 16, diagram.labelDim, "center")

      // ---- CPU (water block) on the board -------------------------------
      var cpuX = mbX + 40, cpuY = mbY + 43, cpuS = 64
      roundRect(cpuX, cpuY, cpuS, cpuS, 3)
      fillStroke(diagram.radFill, diagram.dieColor(cpuT), 2)
      label("CPU", cpuX + cpuS / 2, cpuY + cpuS / 2, diagram.label, "center")

      // ---- RAM modules (vertical sticks) right of the CPU ---------------
      // Two sticks (the board is 2×16 GiB DDR5).
      var ramX = cpuX + cpuS + 58, ramY = mbY + 44, ramW = 50, ramH = cpuS + 24
      roundRect(ramX, ramY, ramW, ramH, 3)
      fillStroke(diagram.radFill, diagram.partLine, 1.5)
      ctx.strokeStyle = diagram.partLine
      ctx.lineWidth = 2
      for (var rs = 0; rs < 2; rs++) {
        var rx = ramX + 16 + rs * 18
        ctx.beginPath()
        ctx.moveTo(rx, ramY + 8)
        ctx.lineTo(rx, ramY + ramH - 8)
        ctx.stroke()
      }
      label("RAM", ramX + ramW / 2, ramY + ramH + 12, diagram.labelDim, "center")

      // ---- GPU (water block) below the CPU ------------------------------
      var gpuX = mbX + 20, gpuY = cpuY + cpuS + 76, gpuW = mbW - 60, gpuH = 44
      roundRect(gpuX, gpuY, gpuW, gpuH, 3)
      fillStroke(diagram.radFill, diagram.dieColor(gpuT), 2)
      label("GPU", gpuX + gpuW / 2, gpuY + gpuH / 2, diagram.label, "center")

      // ---- cooling loops: two independent closed circuits ----------------
      // Both circuits run out to the same outer lanes (x=110 and x=650) and
      // cross their radiator into both ends. The CPU loop leaves the BOTTOM of
      // the CPU and runs down the left lane to the bottom rad (as originally),
      // then returns up the right lane, across ABOVE the CPU/RAM thermometer
      // bars (y=168), and back down into the TOP of the CPU. The GPU loop keeps
      // its side connections at y=347. The tubing colour is the live coolant
      // heat — blue when cool, red when hot — from each loop's own radiator
      // reading. Solid lines only; the pumps are drawn after this with open
      // (unfilled) casings so the line shows through the middle of each.
      ctx.lineJoin = "round"

      // Point lists for each circuit.
      var cpuLoop = [[322, 255], [322, 267], [110, 267], [110, botRadY + 13], [650, botRadY + 13], [650, 168], [322, 168], [322, 191]]
      var gpuLoop = [[280, 353], [280, 160], [110, 160], [110, topRadY + 13], [650, topRadY + 13], [650, 160], [530, 160], [530, 353], [470, 353]]

      // Stroke a polyline through a point list.
      function strokePath(pts) {
        ctx.beginPath()
        ctx.moveTo(pts[0][0], pts[0][1])
        for (var i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1])
        ctx.stroke()
      }

      // CPU circuit — closed loop via the bottom radiator; colour = CPUrad heat.
      ctx.lineWidth = 2.5
      ctx.strokeStyle = diagram.coolantColor(cpuRadT)
      strokePath(cpuLoop)

      // GPU circuit — closed loop via the top radiator, into both ends;
      // colour = GPUrad heat on its 30–40°C band.
      ctx.strokeStyle = diagram.coolantColor(gpuRadT, 30, 40)
      strokePath(gpuLoop)

      // ---- pumps: seated in the loop runs at the front of the case -------
      // Each pump sits on its own loop's front (right-lane) riser. The casing is
      // filled with the loop's coolant colour — the same fluid as the tubing —
      // so the pump reads as a fluid-filled chamber the line runs into, and the
      // impeller is drawn in a dark tone so the vanes stand out against the
      // fluid. The impeller (swept-back vanes + hub) turns by that pump's own
      // live angle.
      function pump(cx, cy, angle, fillColor) {
        // Casing filled with the coolant (same colour as the tubing).
        ctx.beginPath()
        ctx.arc(cx, cy, 17, 0, 2 * Math.PI)
        ctx.fillStyle = fillColor
        ctx.fill()
        // Impeller vanes: dark so they stand out against the fluid fill.
        var hubR = 4, rimR = 13, n = 6, sweep = 0.7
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
        // Hub: dark filled disc at the centre.
        ctx.beginPath()
        ctx.arc(cx, cy, hubR, 0, 2 * Math.PI)
        ctx.fillStyle = diagram.partFill
        ctx.fill()
        // Casing rim in the same coolant colour as the fill, so the pump's
        // outline matches its loop's tubing.
        ctx.beginPath()
        ctx.arc(cx, cy, 17, 0, 2 * Math.PI)
        ctx.strokeStyle = fillColor
        ctx.lineWidth = 2
        ctx.stroke()
      }
      // CPU pump on the CPU loop's front riser (CPU rad, 20–40 band); GPU pump
      // on the GPU loop (GPU rad, 30–40 band). Fill and outline both match each
      // loop's tubing colour.
      pump(650, 380, diagram.pumpAngleCpu, diagram.coolantColor(cpuRadT))
      pump(650, topRadY + 88, diagram.pumpAngleGpu, diagram.coolantColor(gpuRadT, 30, 40))

      // ---- live readings overlay ----------------------------------------
      // Drawn last so the thermometers and readouts sit on top of the tubing.
      // The two radiator thermometers are coloured by the fluid's heat (the
      // same blue→red scale as the tubing) so they match their loops; the CPU/
      // GPU/VRAM block thermometers keep their identity colours and the case
      // reading stays neutral. The rear (left-margin) readouts sit in the empty
      // strip between the case wall and the loop lanes.
      // Block thermometers — one unified size (bar h=34), each sitting 18px to
      // the right of its block; the temp is centred below the bulb (matching the
      // margin readouts). CPU and RAM are vertically centred on their block; the
      // GPU one sits 10px above its block centre by request. CPU/GPU coloured by
      // die heat (0–90°C), RAM by DIMM heat on its 30–70°C band.
      thermometer(372, 206, 34, cpuT, diagram.dieColor(cpuT), 0, 90)
      tempTextCentred(fmtT(cpuT), 372, 266, diagram.dieColor(cpuT))
      thermometer(488, 326, 34, gpuT, diagram.dieColor(gpuT), 0, 90)
      tempTextCentred(fmtT(gpuT), 488, 386, diagram.dieColor(gpuT))
      thermometer(480, 219, 34, ramTemp, diagram.coolantColor(ramTemp, 30, 70), 30, 70)
      tempTextCentred(fmtT(ramTemp), 480, 279, diagram.coolantColor(ramTemp, 30, 70))
      // Margin readouts (x=42) — one unified bar size (h=34), evenly spaced:
      // TOP RAD near the top, CASE centred on the case midline (y=300), BOT RAD
      // near the bottom. Each temp sits centred 14px below its bulb.
      // Top radiator (GPU loop) coolant, 30–40°C band.
      thermometer(42, topRadY - 2, 34, gpuRadT, diagram.coolantColor(gpuRadT, 30, 40), 0, 50)
      tempTextCentred(fmtT(gpuRadT), 42, topRadY + 58, diagram.coolantColor(gpuRadT, 30, 40))
      // Case temperature — rear of the case (left wall), centred. Keeps its
      // "CASE" label above the bar.
      thermometer(42, 283, 34, caseT, diagram.label, 0, 50)
      label("CASE", 42, 271, diagram.labelDim, "center")
      tempTextCentred(fmtT(caseT), 42, 343, diagram.label)
      // Bottom radiator (CPU loop) coolant, 20–40°C band. Bar tracks the
      // bottom rad slab (now y 544–570) as far as the case bottom allows.
      thermometer(42, 530, 34, cpuRadT, diagram.coolantColor(cpuRadT), 0, 50)
      tempTextCentred(fmtT(cpuRadT), 42, 580, diagram.coolantColor(cpuRadT))
      // Pump RPM readouts beside each impeller, colour-matched to the pump/loop
      // they belong to. The CPU pump sits in the front riser, so its readout is
      // right-aligned to end just clear of the impeller (robust to any label
      // length); the GPU pump's readout sits in the clear front margin above
      // it, right of the top-right fan. Labels come from panel (CPUpump/GPUpump).
      tempTextRight(Math.round(diagram.pumpRpmCpu) + " RPM", 626, 380, diagram.label)
      tempText(diagram.aqName("aq-fan-4", "GPUpump") + " " + Math.round(diagram.pumpRpmGpu) + " RPM", 612, 82, diagram.label)

      // ---- orientation hint ---------------------------------------------
      // Front of the case is the RIGHT side — where the pumps live.
      label("FRONT", W - 34, H / 2, diagram.labelDim, "right")

      ctx.restore()
    }
  }
}