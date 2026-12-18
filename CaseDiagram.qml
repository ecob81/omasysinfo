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

  // Panel.qml root — reserved for the future live-value bindings.
  property var host: null

  // Pump impeller rotation in radians. The impellers are drawn at this angle;
  // animate this property later (e.g. a NumberAnimation or a Timer stepping it)
  // and the Canvas repaints via onPumpAngleChanged, so the pumps appear to spin.
  property real pumpAngle: 0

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

      function fan(cx, cy, r) {
        // Fan ring + hub + 5 blades.
        ctx.beginPath()
        ctx.arc(cx, cy, r, 0, 2 * Math.PI)
        fillStroke(diagram.partFill, diagram.partLine, 1.5)
        ctx.strokeStyle = diagram.fanBlade
        ctx.lineWidth = 2
        for (var b = 0; b < 5; b++) {
          var a = b * (2 * Math.PI / 5) - Math.PI / 2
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
      fan(180, fanY, fanR)
      fan(380, fanY, fanR)
      fan(580, fanY, fanR)

      // ---- bottom radiator + 3 fans (intake) ----------------------------
      // Fans above the slab; the slab sits at the very bottom of the case.
      var bFanY = H - 118
      fan(180, bFanY, fanR)
      fan(380, bFanY, fanR)
      fan(580, bFanY, fanR)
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

      // ---- orientation hint ---------------------------------------------
      // Front of the case is the RIGHT side — where the pumps live.
      label("FRONT", W - 34, H / 2, diagram.labelDim, "right")

      ctx.restore()
    }
  }
}