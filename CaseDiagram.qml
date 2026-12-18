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

  // Pump impeller rotation in radians. The impellers are drawn at this angle;
  // animate this property later (e.g. a NumberAnimation or a Timer stepping it)
  // and the Canvas repaints via onPumpAngleChanged, so the pumps appear to spin.
  property real pumpAngle: 0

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

  function readFan(i) {
    var a = doc && doc.aquaero
    return a && a.fans && a.fans[i] !== null && a.fans[i] !== undefined
      ? a.fans[i] : 0
  }
  readonly property real fanRpmBottom: readFan(0)
  readonly property real fanRpmTop: readFan(1)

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

  // Repaint whenever the impeller angle changes, so animating pumpAngle spins them.
  onPumpAngleChanged: canvas.requestPaint()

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
      // Pull the current values out of the sampler document. Aquaero hwmon
      // channels carry no labels, so the loop/case mapping below is a deliberate
      // assumption for this build (sensor 2 = CPU loop, sensor 3 = GPU loop,
      // sensor 1 = case); adjust the indices if the probes are wired differently.
      var d = diagram.doc
      var cpuT = d && d.cpu ? d.cpu.temp_c : null
      var gpuT = d && d.gpu ? d.gpu.temp_c : null
      var vramT = d && d.vram ? d.vram.temp_c : null
      var aqT = d && d.aquaero && d.aquaero.temps ? d.aquaero.temps : []
      var cpuRadT = aqT.length > 1 ? aqT[1] : null   // CPU-loop coolant
      var gpuRadT = aqT.length > 2 ? aqT[2] : null   // GPU-loop coolant
      var caseT = aqT.length > 0 ? aqT[0] : null     // case / rear

      function fmtT(v) {
        return (v === null || v === undefined) ? "—" : Math.round(v) + "°"
      }
      // Small vertical thermometer: glass tube + round bulb, coloured fill
      // rising from the bulb on a 15–95 °C scale.
      function thermometer(cx, topY, h, value, color) {
        var tw = 7, br = 6
        var bulbCy = topY + h + br
        var frac = 0
        if (value !== null && value !== undefined) {
          frac = (value - 15) / 80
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

      // ---- pumps: front of the case, above the front-most bottom fan ----
      // Two pump/reservoir units stacked vertically, red-accented, just
      // above the front-most (right) bottom fan, between the board and the
      // front panel. Each pump shows its impeller (swept-back vanes + hub)
      // turned by diagram.pumpAngle, so animating that property spins them.
      function pump(cx, cy) {
        // Outer casing.
        ctx.beginPath()
        ctx.arc(cx, cy, 17, 0, 2 * Math.PI)
        fillStroke(diagram.partFill, diagram.accent, 2)
        // Impeller vanes: curved, swept back in the direction of rotation.
        var hubR = 5, rimR = 14, n = 6, sweep = 0.7
        ctx.strokeStyle = diagram.accent
        ctx.lineWidth = 1.5
        for (var b = 0; b < n; b++) {
          var a = diagram.pumpAngle + b * (2 * Math.PI / n)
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
        ctx.strokeStyle = diagram.accent
        ctx.lineWidth = 1.5
        ctx.stroke()
      }
      pump(580, bFanY - 62)
      pump(580, bFanY - 96)
      label("PUMPS", 580, bFanY - 122, diagram.accent, "center")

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
      // cross their radiator into both ends:
      // CPU loop (red):  CPU block -> left lane -> across the bottom radiator
      //                  -> right lane -> back to the CPU.
      // GPU loop (cyan): GPU block -> up, splay out in the clear band above
      //                  the board -> up both outer lanes -> across the top
      //                  radiator (into both ends) -> down -> back to the GPU.
      // The loops cross twice, which is normal for a 2D cutaway. Drawn last
      // so the tubing sits on top of the parts.
      ctx.lineJoin = "round"
      ctx.lineWidth = 2.5

      // CPU circuit (accent red) — closed loop via the bottom radiator.
      ctx.strokeStyle = diagram.accent
      ctx.beginPath()
      ctx.moveTo(322, 274)                 // CPU block, bottom port
      ctx.lineTo(322, 286)
      ctx.lineTo(110, 286)                 // out to the left lane (above the GPU)
      ctx.lineTo(110, 475)                 // down to the bottom radiator
      ctx.lineTo(650, 475)                 // across the bottom radiator
      ctx.lineTo(650, 242)                 // up the right lane
      ctx.lineTo(354, 242)                 // back to the CPU, right port
      ctx.stroke()

      // GPU circuit (cyan) — closed loop via the top radiator, into both ends.
      ctx.strokeStyle = diagram.loopGpu
      ctx.beginPath()
      ctx.moveTo(280, 308)                 // GPU block, left port
      ctx.lineTo(280, 166)                 // up into the clear band above the board
      ctx.lineTo(110, 166)                 // splay out to the left lane
      ctx.lineTo(110, 47)                  // up to the top radiator, left end
      ctx.lineTo(650, 47)                  // across the top radiator, right end
      ctx.lineTo(650, 166)                 // down the right lane
      ctx.lineTo(460, 166)                 // back in toward the board
      ctx.lineTo(460, 308)                 // down to the GPU, right port
      ctx.stroke()

      // ---- live readings overlay ----------------------------------------
      // Drawn last so the thermometers and readouts sit on top of the tubing.
      // Thermometer colours follow the loop they belong to: red = CPU loop,
      // cyan = GPU loop, neutral = case. The three rear (left-margin) readouts
      // sit in the empty strip between the case wall and the loop lanes.
      // CPU block thermometer (right of the block).
      thermometer(372, 212, 40, cpuT, diagram.accent)
      tempText(fmtT(cpuT), 383, 232, diagram.accent)
      // GPU block thermometer (right of the block), VRAM below it.
      thermometer(488, 306, 30, gpuT, diagram.loopGpu)
      tempText(fmtT(gpuT), 499, 320, diagram.loopGpu)
      thermometer(488, 352, 16, vramT, diagram.loopGpu)
      tempText("VRAM " + fmtT(vramT), 499, 362, diagram.labelDim)
      // Top radiator (GPU loop) coolant — rear margin, upper.
      thermometer(42, 32, 34, gpuRadT, diagram.loopGpu)
      label("TOP RAD", 55, 80, diagram.labelDim, "center")
      tempText(fmtT(gpuRadT), 55, 94, diagram.loopGpu)
      // Bottom radiator (CPU loop) coolant — rear margin, lower.
      thermometer(42, 388, 34, cpuRadT, diagram.accent)
      label("BOT RAD", 55, 436, diagram.labelDim, "center")
      tempText(fmtT(cpuRadT), 55, 450, diagram.accent)
      // Case temperature — rear of the case (left wall), centre.
      thermometer(42, 200, 50, caseT, diagram.label)
      label("CASE", 55, 190, diagram.labelDim, "center")
      tempText(fmtT(caseT), 55, 262, diagram.label)
      // Fan group RPM readouts (text only; the blades spin with these values).
      // Each label sits by its own fan group: FAN2 (top rad) below the top
      // fans, FAN1 (bottom rad) above the bottom fans.
      label("FAN2 " + diagram.fanRpmTop + " RPM", 180, 152, diagram.labelDim, "center")
      label("FAN1 " + diagram.fanRpmBottom + " RPM", 180, H - 156, diagram.labelDim, "center")

      // ---- orientation hint ---------------------------------------------
      // Front of the case is the RIGHT side — where the pumps live.
      label("FRONT", W - 34, H / 2, diagram.labelDim, "right")

      ctx.restore()
    }
  }
}