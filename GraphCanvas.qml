import QtQuick

// Shared graph canvas for the dashboard (B6). Owns the per-canvas
// boilerplate: the series-point bindings, the change→requestPaint wiring,
// and the paintGraph call. paintGraph() itself stays on the Panel root.
//
// Keys are RESOLVED buffer keys the caller passes in (root.boundKey(...),
// or a literal like "cpu.core0") — boundKey() is not idempotent for
// sensor keys, so this component must never apply it.
//
// Series bindings can be overridden per instance when a canvas needs extra
// logic (disk/wifi pick their active key and gate negPts on visibility).
// The colour defaults are transparent on purpose: paintGraph tests them with
// an explicit alpha check (root.colourSet() in Panel.qml — review2 A5), NOT
// truthiness — the values reach JS either as 0xAARRGGBB numbers or colour
// objects, transparent is 0 under both, and an opaque-black pick must not be
// mistaken for "unset". Unset colours fall back (bgFill -> palGraphBg,
// negLineColor -> lineColor, overlayColor/overlay2Color -> uiUrgent);
// lineColor is used as-is — canvases that need a flat line set it explicitly.
Canvas {
  id: canvas

  property var host: null          // Panel root: hist, paintGraph, targetMax
  property string key: ""          // resolved buffer key of the primary series
  property string section: ""      // Ranges section that colours this graph's
                                   // gradient. Delegates set it explicitly for
                                   // targets whose resolved buffer key
                                   // keySection() can't map (WiFi net:<iface>,
                                   // extra-sensor temp slots, k10temp CPU temp).
  property string negKey: ""       // two-way negative series (disk write / wifi up)
  property string overlayKey: ""   // overlay series (power on a load graph)
  property string overlay2Key: ""  // second overlay (Tj on the VRAM graph)
  property string rngKey: ""       // range override (per-core sparklines)
  property real maxValue: 0        // 0 = auto/hold scale; callers may set 100
  property color lineColor: "transparent"
  property color negLineColor: "transparent"
  property color overlayColor: "transparent"
  property color overlay2Color: "transparent"
  property color bgFill: "transparent"

  property var pts: (host && key !== "") ? (host.hist[key] || []) : []
  property var negPts: (host && negKey !== "") ? (host.hist[negKey] || []) : []
  property var overlayPts: (host && overlayKey !== "") ? (host.hist[overlayKey] || []) : []
  property var overlay2Pts: (host && overlay2Key !== "") ? (host.hist[overlay2Key] || []) : []
  // 0 = paintGraph's fallback (rangeOf/defaultRangeOf, then 100). Canvases
  // that held a held-max scale set overlayMax explicitly at the call site —
  // targetMax() takes a window TARGET, not a resolved sensor key.
  property real overlayMax: 0

  onPtsChanged: requestPaint()
  onNegPtsChanged: requestPaint()
  onOverlayPtsChanged: requestPaint()
  onOverlay2PtsChanged: requestPaint()

  renderStrategy: Canvas.Cooperative

  onPaint: host.paintGraph(canvas, key,
                           negKey !== "" ? negKey : overlayKey,
                           overlay2Key, rngKey)
}