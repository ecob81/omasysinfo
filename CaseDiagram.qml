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

  // Coolant flow: a scroll offset (px) for the dashed flow overlay on each loop
  // plus a 0..1 phase for tracer droplets that ride the tubing. Advanced by a
  // timer scaled to the pump RPM, so the fluid streams faster when the pumps
  // spin faster.
  property real flowOffset: 0
  property real flowPhase: 0
  onFlowOffsetChanged: canvas.requestPaint()
  onFlowPhaseChanged: canvas.requestPaint()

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
  // temperature is the rad reading. Maps 0°C → cool blue (#7dcfff), 50°C → hot
  // red (#f7768e), linearly between and clamped at both ends. Returns an
  // "#rrggbb" string the Canvas can stroke with.
  function coolantColor(t) {
    var f = Math.max(0, Math.min(1, (t || 0) / 50))
    var r = Math.round(0x7d + (0xf7 - 0x7d) * f)
    var g = Math.round(0xcf + (0x76 - 0xcf) * f)
    var b = Math.round(0xff + (0x8e - 0xff) * f)
    return "#" + ((1 << 24) | (r << 16) | (g << 8) | b).toString(16).slice(1)
  }

  // Brighter tint of the coolant colour for the moving flow overlay drawn on
  // top of the tubing, so the streaming fluid reads as lighter than the hose.
  function flowColor(t) {
    var f = Math.max(0, Math.min(1, (t || 0) / 50))
    var r0 = 0x7d + (0xf7 - 0x7d) * f
    var g0 = 0xcf + (0x76 - 0xcf) * f
    var b0 = 0xff + (0x8e - 0xff) * f
    var r = Math.round(r0 + (255 - r0) * 0.55)
    var g = Math.round(g0 + (255 - g0) * 0.55)
    var b = Math.round(b0 + (255 - b0) * 0.55)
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
      // Pump impellers use the same RPM-proportional step.
      var pc = Math.min(0.5, diagram.pumpRpmCpu * 0.0002)
      var pg = Math.min(0.5, diagram.pumpRpmGpu * 0.0002)
      diagram.pumpAngleCpu = (diagram.pumpAngleCpu + pc) % twoPi
      diagram.pumpAngleGpu = (diagram.pumpAngleGpu + pg) % twoPi
      // Coolant flow: scroll the dash overlay and advance the tracer droplets,
      // scaled to the pump RPM so the fluid streams faster as the pumps spin up.
      var flow = Math.min(3, (diagram.pumpRpmCpu + diagram.pumpRpmGpu) * 0.0004)
      diagram.flowOffset = (diagram.flowOffset + flow) % 100000
      diagram.flowPhase = (diagram.flowPhase + flow * 0.012) % 1
    }
  }

  readonly property real logicalWidth: 760
  readonly property real logicalHeight: 540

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
        ctx.font = "13px monospace"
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
      var vramT = d && d.vram ? d.vram.temp_c : null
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
        ctx.font = "11px monospace"
        ctx.textAlign = "left"
        ctx.textBaseline = "middle"
        ctx.fillText(text, x, y)
      }
      // Right-aligned variant of tempText (same 11px mono), for readouts that
      // must end at a fixed x regardless of the label's length.
      function tempTextRight(text, x, y, color) {
        ctx.fillStyle = color
        ctx.font = "11px monospace"
        ctx.textAlign = "right"
        ctx.textBaseline = "middle"
        ctx.fillText(text, x, y)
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
      // Radiator slab across the top, fans hung below it.
      roundRect(70, 34, W - 140, 26, 4)
      fillStroke(diagram.radFill, diagram.partLine, 1.5)
      // Fin hatch on the radiator.
      ctx.strokeStyle = diagram.partLine
      ctx.lineWidth = 1
      for (var fx = 80; fx < W - 80; fx += 10) {
        ctx.beginPath()
        ctx.moveTo(fx, 38)
        ctx.lineTo(fx, 56)
        ctx.stroke()
      }
      label("TOP RADIATOR · EXHAUST", W / 2, 76, diagram.labelDim, "center")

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
      var fanY = 116
      var fanR = 26
      fan(180, fanY, fanR, diagram.fanAngleTop)
      fan(380, fanY, fanR, diagram.fanAngleTop)
      fan(580, fanY, fanR, diagram.fanAngleTop)

      // ---- bottom radiator + 3 fans (intake) ----------------------------
      // Fans above the slab; the slab sits at the very bottom of the case.
      var bFanY = H - 118
      fan(180, bFanY, fanR, diagram.fanAngleBottom)
      fan(380, bFanY, fanR, diagram.fanAngleBottom)
      fan(580, bFanY, fanR, diagram.fanAngleBottom)
      roundRect(70, H - 78, W - 140, 26, 4)
      fillStroke(diagram.radFill, diagram.partLine, 1.5)
      ctx.strokeStyle = diagram.partLine
      ctx.lineWidth = 1
      for (var bx = 80; bx < W - 80; bx += 10) {
        ctx.beginPath()
        ctx.moveTo(bx, H - 74)
        ctx.lineTo(bx, H - 56)
        ctx.stroke()
      }
      label("BOTTOM RADIATOR · INTAKE", W / 2, H - 96, diagram.labelDim, "center")

      // ---- motherboard (vertical, centre-right of the cutaway) ----------
      // Positioned low but clear of the middle bottom fan (fan top at y=396).
      var mbX = 250, mbY = 176, mbW = 260, mbH = 210
      roundRect(mbX, mbY, mbW, mbH, 4)
      fillStroke(diagram.partFill, diagram.partLine, 1.5)
      label("MOTHERBOARD", mbX + mbW / 2, mbY + mbH - 16, diagram.labelDim, "center")

      // ---- CPU (water block) on the board -------------------------------
      var cpuX = mbX + 40, cpuY = mbY + 34, cpuS = 64
      roundRect(cpuX, cpuY, cpuS, cpuS, 3)
      fillStroke(diagram.radFill, diagram.accent, 2)
      label("CPU", cpuX + cpuS / 2, cpuY + cpuS / 2, diagram.label, "center")

      // ---- GPU (water block) below the CPU ------------------------------
      var gpuX = mbX + 20, gpuY = cpuY + cpuS + 34, gpuW = mbW - 60, gpuH = 44
      roundRect(gpuX, gpuY, gpuW, gpuH, 3)
      fillStroke(diagram.radFill, diagram.accent, 2)
      label("GPU", gpuX + gpuW / 2, gpuY + gpuH / 2, diagram.label, "center")

      // ---- cooling loops: two independent closed circuits ----------------
      // Both circuits run out to the same outer lanes (x=110 and x=650) and
      // cross their radiator into both ends. The tubing colour is the live
      // coolant heat — blue when cool, red when hot — from each loop's own
      // radiator reading. On top of the hose a brighter dashed overlay scrolls
      // and tracer droplets ride the path (both advanced by the pump-RPM-scaled
      // flow timer), so the fluid reads as actually streaming. The pumps are
      // drawn after this, so the stream passes through their casings.
      ctx.lineJoin = "round"

      // Point lists for each circuit (also used to place the flow tracers).
      var cpuLoop = [[322, 274], [322, 286], [110, 286], [110, 475], [650, 475], [650, 242], [354, 242]]
      var gpuLoop = [[280, 308], [280, 166], [110, 166], [110, 47], [650, 47], [650, 166], [460, 166], [460, 308]]

      // Stroke a polyline through a point list.
      function strokePath(pts) {
        ctx.beginPath()
        ctx.moveTo(pts[0][0], pts[0][1])
        for (var i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1])
        ctx.stroke()
      }
      // Position at `dist` px along a polyline (for the tracer droplets).
      function pathPoint(pts, dist) {
        var acc = 0
        for (var i = 0; i < pts.length - 1; i++) {
          var dx = pts[i + 1][0] - pts[i][0], dy = pts[i + 1][1] - pts[i][1]
          var len = Math.sqrt(dx * dx + dy * dy)
          if (acc + len >= dist) {
            var u = len > 0 ? (dist - acc) / len : 0
            return [pts[i][0] + dx * u, pts[i][1] + dy * u]
          }
          acc += len
        }
        return pts[pts.length - 1]
      }
      // Moving-fluid overlay for one loop: a lighter dashed line whose offset
      // scrolls with time, plus bright tracer droplets riding the path.
      function drawFlow(pts, t) {
        var col = diagram.flowColor(t)
        var total = 0, i
        for (i = 0; i < pts.length - 1; i++)
          total += Math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1])
        ctx.strokeStyle = col
        ctx.lineWidth = 1.5
        ctx.setLineDash([7, 6])
        ctx.lineDashOffset = -diagram.flowOffset
        strokePath(pts)
        ctx.setLineDash([])
        // Tracer droplets, evenly spaced around the circuit.
        ctx.fillStyle = col
        for (var k = 0; k < 4; k++) {
          var p = pathPoint(pts, ((diagram.flowPhase + k / 4) % 1) * total)
          ctx.beginPath()
          ctx.arc(p[0], p[1], 2, 0, 2 * Math.PI)
          ctx.fill()
        }
      }

      // CPU circuit — closed loop via the bottom radiator; colour = CPUrad heat.
      ctx.lineWidth = 2.5
      ctx.strokeStyle = diagram.coolantColor(cpuRadT)
      strokePath(cpuLoop)
      drawFlow(cpuLoop, cpuRadT)

      // GPU circuit — closed loop via the top radiator, into both ends;
      // colour = GPUrad heat.
      ctx.strokeStyle = diagram.coolantColor(gpuRadT)
      strokePath(gpuLoop)
      drawFlow(gpuLoop, gpuRadT)

      // ---- pumps: seated in the loop runs at the front of the case -------
      // Each pump sits on its own loop's front (right-lane) riser and is drawn
      // after the tubing, so the opaque casing reads as the line flowing
      // through it. The impeller (swept-back vanes + hub) turns by that pump's
      // own live angle; the casing/impeller colour matches the loop it serves
      // (CPU = red accent, GPU = cyan), which also ties it to its RPM readout.
      function pump(cx, cy, angle, color) {
        // Outer casing.
        ctx.beginPath()
        ctx.arc(cx, cy, 17, 0, 2 * Math.PI)
        fillStroke(diagram.partFill, color, 2)
        // Impeller vanes: curved, swept back in the direction of rotation.
        var hubR = 5, rimR = 14, n = 6, sweep = 0.7
        ctx.strokeStyle = color
        ctx.lineWidth = 1.5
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
        // Hub.
        ctx.beginPath()
        ctx.arc(cx, cy, hubR, 0, 2 * Math.PI)
        ctx.fillStyle = diagram.partFill
        ctx.fill()
        ctx.strokeStyle = color
        ctx.lineWidth = 1.5
        ctx.stroke()
      }
      // CPU pump on the CPU loop's front riser; GPU pump on the GPU loop's.
      pump(650, 358, diagram.pumpAngleCpu, diagram.accent)
      pump(650, 106, diagram.pumpAngleGpu, diagram.loopGpu)

      // ---- live readings overlay ----------------------------------------
      // Drawn last so the thermometers and readouts sit on top of the tubing.
      // Thermometer colours follow the loop they belong to: red = CPU loop,
      // cyan = GPU loop, neutral = case. The three rear (left-margin) readouts
      // sit in the empty strip between the case wall and the loop lanes.
      // CPU block thermometer (right of the block). CPU/GPU scale 0–90 °C.
      thermometer(372, 212, 40, cpuT, diagram.accent, 0, 90)
      tempText(fmtT(cpuT), 383, 232, diagram.accent)
      // GPU block thermometer (right of the block), VRAM below it.
      thermometer(488, 306, 30, gpuT, diagram.loopGpu, 0, 90)
      tempText(fmtT(gpuT), 499, 320, diagram.loopGpu)
      thermometer(488, 352, 16, vramT, diagram.loopGpu, 0, 90)
      tempText("VRAM " + fmtT(vramT), 499, 362, diagram.labelDim)
      // Top radiator (GPU loop) coolant — rear margin, upper. Rads scale 0–50 °C.
      thermometer(42, 32, 34, gpuRadT, diagram.loopGpu, 0, 50)
      label("TOP RAD", 55, 80, diagram.labelDim, "center")
      tempText(fmtT(gpuRadT), 55, 94, diagram.loopGpu)
      // Bottom radiator (CPU loop) coolant — rear margin, lower.
      thermometer(42, 388, 34, cpuRadT, diagram.accent, 0, 50)
      label("BOT RAD", 55, 436, diagram.labelDim, "center")
      tempText(fmtT(cpuRadT), 55, 450, diagram.accent)
      // Case temperature — rear of the case (left wall), centre. 0–50 °C scale.
      thermometer(42, 200, 50, caseT, diagram.label, 0, 50)
      label("CASE", 55, 190, diagram.labelDim, "center")
      tempText(fmtT(caseT), 55, 262, diagram.label)
      // Fan group RPM readouts (text only; the blades spin with these values).
      // Labels come from the panel (aqName) so they match the user's fan names
      // — GPUfan by the top group, CPUfan by the bottom group.
      label(diagram.aqName("aq-fan-3", "GPUfan") + " " + Math.round(diagram.fanRpmTop) + " RPM", 180, 152, diagram.labelDim, "center")
      label(diagram.aqName("aq-fan-1", "CPUfan") + " " + Math.round(diagram.fanRpmBottom) + " RPM", 180, H - 156, diagram.labelDim, "center")
      // Pump RPM readouts beside each impeller, colour-matched to the pump/loop
      // they belong to. The CPU pump sits in the front riser, so its readout is
      // right-aligned to end just clear of the impeller (robust to any label
      // length); the GPU pump's readout sits in the clear front margin above it.
      // Labels come from the panel (CPUpump / GPUpump).
      tempTextRight(diagram.aqName("aq-fan-2", "CPUpump") + " " + Math.round(diagram.pumpRpmCpu) + " RPM", 626, 358, diagram.accent)
      tempText(diagram.aqName("aq-fan-4", "GPUpump") + " " + Math.round(diagram.pumpRpmGpu) + " RPM", 586, 82, diagram.loopGpu)

      // ---- orientation hint ---------------------------------------------
      // Front of the case is the RIGHT side — where the pumps live.
      label("FRONT", W - 34, H / 2, diagram.labelDim, "right")

      ctx.restore()
    }
  }
}