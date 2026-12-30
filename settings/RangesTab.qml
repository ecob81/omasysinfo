import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import ".."
import "../appearance"

// Ranges tab content for the settings popup (host = Panel.qml root).
// Three sub-tabs (2026-12-29): Min/Max (per-sensor min/max ranges +
// auto-range), Colours (gradual colouring, gradient bands, per-section
// stop pickers) and Alerts (thresholds + behaviour, moved in from its
// own top-level tab).
Column {
  id: rangesTab
  property var host: null
  property int subTab: 0
  width: parent.width
  spacing: Style.space(6)

  // Persist the three band fields together (one global setting).
  function commitBands() {
    var b1 = parseFloat(bandF1.text), b2 = parseFloat(bandF2.text), b3 = parseFloat(bandF3.text)
    if (!isFinite(b1) || !isFinite(b2) || !isFinite(b3)) return
    host.setRangeGradientBands(b1, b2, b3)
  }

  // Persist the three case-diagram band fields (separate setting).
  function commitDiagramBands() {
    var b1 = parseFloat(dbandF1.text), b2 = parseFloat(dbandF2.text), b3 = parseFloat(dbandF3.text)
    if (!isFinite(b1) || !isFinite(b2) || !isFinite(b3)) return
    host.setDiagramGradientBands(b1, b2, b3)
  }

  // Sensor labels carry their unit ("CPU load %", "RAM used GiB"); the
  // rows show the unit once, after the max field, so strip the
  // trailing unit word here. RAM/VRAM "used" range in % of total,
  // so their "GiB" suffix goes too — the % unit says it all.
  function rowLabel(name) {
    return String(name || "").replace(/\s+(GiB|%|°C|W|RPM|MB\/s|GHz|MHz|V|A)$/, "")
  }

  // --- Stop-picker wiring (Colours tab) ------------------------------
  // Every picker row in this tab — the global ALL SECTIONS row, each
  // section's ALL override, and every per-sensor cell — is three
  // bindings into these three functions, so the value cascade and the
  // setters live in exactly one place. kind: "sections" (ALL SECTIONS),
  // "secall" (section ALL), "sensor" (per-element).
  function stopValue(kind, section, key, index) {
    if (kind === "sections") {
      // The ALL SECTIONS swatch shows the stop only while every
      // section's base gradient agrees on it; mixed sections show "".
      var gs = host.rangesGroups || []
      if (!gs.length) return ""
      var first = ""
      for (var i = 0; i < gs.length; i++) {
        var v = (host.rangeGradientStops[gs[i].name] || [])[index] || ""
        if (i === 0) first = v
        else if (v !== first) return ""
      }
      return first
    }
    if (kind === "secall") return ((host.sectionAllStops[section] || [])[index]) || ""
    return ((host.sensorStops[key] || [])[index]) || ""
  }
  function stopDefault(kind, section, key, index) {
    if (kind === "sections")
      return [host.palUsageWarn, host.palUrgent, host.palUrgent][index]
    if (kind === "secall")
      return ((host.rangeGradientStops[section] || [])[index]) || ""
    if (kind === "sensor")
      return ((host.sectionAllStops[section] || [])[index])
          || ((host.rangeGradientStops[section] || [])[index]) || ""
    return ""
  }
  function commitStop(kind, section, key, index, hex) {
    if (kind === "sections") host.setAllRangeGradientStops(index, hex)
    else if (kind === "secall") host.setSectionAllStops(section, index, hex)
    else host.setSensorStop(key, index, hex)
  }

  // --- Sub-tab bar: Min/Max / Colours / Alerts (matches the main tab band) ---
  Row {
    spacing: Style.space(2)
    Repeater {
      model: ["Min/Max", "Colours", "Alerts"]
      delegate: Rectangle {
        id: subTab
        readonly property bool active: index === rangesTab.subTab
        width: subTabText.implicitWidth + Style.space(20)
        height: Style.space(28)
        topLeftRadius: Style.space(7)
        topRightRadius: Style.space(7)
        bottomLeftRadius: 0
        bottomRightRadius: 0
        color: subTab.active ? host.uiBackground : "transparent"
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: rangesTab.subTab = index
        }
        Text {
          id: subTabText
          anchors.centerIn: parent
          text: modelData
          color: subTab.active ? host.uiForegroundSafe : host.blendColor(host.uiMutedSafe, host.uiForegroundSafe, 0.5)
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.body
          font.bold: subTab.active
        }
      }
    }
  }

  // ================= Sub-tab 0: MIN/MAX (sensor ranges) =================
  Column {
    visible: rangesTab.subTab === 0
    width: parent.width
    spacing: Style.space(6)

    Text {
      textFormat: Text.PlainText
      topPadding: Style.space(10)
      text: "SENSOR RANGES"
      color: host.uiAccentSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        PanelToolTip {
          visible: parent.containsMouse && host.hintsEnabled
          text: "Min/max per sensor — graphs and colours follow it. Empty fields use the default range (placeholders)."
          width: Math.min(implicitWidth, Style.space(320))
        }
      }
    }
    Row {
      spacing: Style.space(10)
      Button {
        text: "Reset ranges"
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        tooltipBackground: host.uiBackground
        tooltipForeground: host.uiForegroundSafe
        tooltipBorder: host.uiBorderSafe
        tooltipText: "Reset all ranges to defaults"
        onClicked: host.resetSensorRanges()
      }
    }

    // Master auto-range switch (replaces the per-sensor Auto ticks,
    // 2026-12-29): every sensor's max chases the session peak while on.
    Row {
      width: parent.width
      spacing: Style.space(8)
      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(14)
        height: Style.space(14)
        radius: Style.space(3)
        color: host.autoRangeAll ? host.uiAccentSafe : "transparent"
        border.width: 1.5
        border.color: host.autoRangeAll ? host.uiAccentSafe : host.uiMutedSafe
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: host.setAutoRangeAll(!host.autoRangeAll)
        }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Auto-range everything — max chases the highest value seen"
        color: host.uiForegroundSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "On: each sensor's graph max follows the highest value seen this session, so the scale adapts on its own. Turn off to pin a fixed max by typing it."
        }
      }
    }

    // Section groups: separator + MIN/MAX captions + section title +
    // sensor grid. RANGE COLOURS moved to the Colours sub-tab.
    Repeater {
      model: host.rangesGroups || []
      delegate: Column {
        id: rangeGroup
        readonly property string secName: modelData.name
        readonly property real cellW: (width - Style.space(16)) / 2
        width: parent.width
        spacing: Style.space(1)
        // Section header, compact: a tight rule above every section
        // but the first, then the section title with the user's
        // rename applied (sectionTitle).
        Item {
          visible: index > 0
          width: parent.width
          height: index > 0 ? Style.space(12) : 0
          Rectangle {
            y: Style.space(6)
            width: parent.width - Style.space(10)
            height: Style.space(2)
            anchors.horizontalCenter: parent.horizontalCenter
            color: host.uiMutedSafe
            opacity: 0.4
          }
        }
        // MIN/MAX column captions above the first section's grid. The
        // cells reuse rangeGroup.cellW — the exact width source the sensor
        // rows use — so MIN/MAX sit over the fields by construction.
        Row {
          visible: index === 0
          spacing: Style.space(16)
          Repeater {
            model: 2
            delegate: Row {
              width: rangeGroup.cellW
              spacing: Style.space(6)
              // The row's min field starts at cellW-146 (tick 14 + 6 +
              // label + 6); MIN follows this spacer with one 6px gap, so
              // the spacer is cellW-152. The explicit height is required:
              // a zero-height Item in a Row reserves no width and the
              // spacer collapses, piling MIN/MAX at the cell's left edge.
              Item { width: rangeGroup.cellW - Style.space(152); height: Style.space(18) }
              Text {
                width: Style.space(54)
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: "MIN"
                color: host.uiMutedSafe
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              Text {
                width: Style.space(54)
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: "MAX"
                color: host.uiMutedSafe
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              Item { width: Style.space(26) }
            }
          }
        }
        Row {
          width: parent.width
          height: Style.space(16)
          spacing: Style.space(8)
          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: host.sectionTitle(modelData.name)
            color: host.uiAccentSafe
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }
        }
        // Two-column grid, like the other settings tabs: each row
        // keeps gradual tick, name, min/max and unit, at half the
        // card width.
        GridLayout {
          width: parent.width
          columns: 2
          columnSpacing: Style.space(16)
          rowSpacing: Style.space(2)
          Repeater {
            model: modelData.sensors
            delegate: Row {
              id: rangeRow
              property string sensorKey: modelData.key
              width: rangeGroup.cellW
              spacing: Style.space(6)
              // Typing destroys the fields' one-way text bindings, so a
              // Reset (or any settings persist) must refresh them
              // explicitly — otherwise stale values linger and a blur
              // re-saves them (CODE-REVIEW R2-5).
              Connections {
                target: host
                function onPaintRevisionChanged() {
                  // R3-6: never overwrite a field the user is typing in.
                  if (rangeMinF.activeFocus || rangeMaxF.activeFocus) return
                  var r = host.rangeOf(rangeRow.sensorKey)
                  rangeMinF.text = r ? String(r.min) : ""
                  rangeMaxF.text = r ? String(r.max) : ""
                }
              }
              // Gradual-colouring tick first, like the Window-tab rows.
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(14)
                height: Style.space(14)
                radius: Style.space(3)
                color: host.gradualOff(rangeRow.sensorKey) ? "transparent" : host.uiAccentSafe
                border.width: 1.5
                border.color: host.gradualOff(rangeRow.sensorKey) ? host.uiMutedSafe : host.uiAccentSafe
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: host.setGradualColorOff(rangeRow.sensorKey, !host.gradualOff(rangeRow.sensorKey))
                }
              }
              Text {
                // Row fixed parts: gradual tick, min/max, unit and the
                // row spacings (the Auto ticks became the master switch).
                width: parent.width - Style.space(172)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: rowLabel(modelData.name || modelData.short)
                color: host.uiForegroundSafe
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              TextField {
                foreground: host.uiForegroundSafe
                accent: host.uiAccentSafe
                id: rangeMinF
                // Wide enough for five-digit values (fan RPM etc.) plus the
                // control's 10px side paddings without clipping; tight
                // vertical padding keeps the grouped list scroll-free.
                width: Style.space(54)
                verticalPadding: Style.space(1)
                anchors.verticalCenter: parent.verticalCenter
                text: { var r = host.rangeOf(modelData.key); return r ? String(r.min) : "" }
                placeholderText: String(host.defaultRangeOf(modelData.key).min)
                // Only apply on a REAL edit: onEditingFinished also
                // fires when the popup closes and the field loses focus.
                // Empty text = "use the default": drop the saved range.
                onEditingFinished: {
                  var cur = host.rangeOf(modelData.key)
                  // R3-5: the suppress check compares against the SAVED
                  // range, not the effective one — under Auto the
                  // effective max is the live session peak, so retyping
                  // the displayed peak was suppressed and couldn't pin.
                  var saved = host.sensorRanges[modelData.key] || null
                  if (rangeMinF.text.trim() === "") {
                    if (cur !== null) host.clearSensorRange(modelData.key)
                    return
                  }
                  var v = parseFloat(rangeMinF.text)
                  // Only suppress when a SAVED range already holds this
                  // value (R2-6) — comparing against the default silently
                  // dropped edits equal to it.
                  if (!isNaN(v) && !(saved !== null && v === saved.min)) {
                    // A blank Max field means "use the default", not NaN:
                    // fall back to the current (or default) max so editing
                    // only Min saves a range instead of deleting it via
                    // setSensorRange's !(hi > lo) branch. Mirrors the Max
                    // field's fallback.
                    var maxV = parseFloat(rangeMaxF.text)
                    if (isNaN(maxV)) maxV = cur ? cur.max : host.defaultRangeOf(modelData.key).max
                    host.setSensorRange(modelData.key, v, maxV)
                  }
                }
              }
              TextField {
                foreground: host.uiForegroundSafe
                accent: host.uiAccentSafe
                id: rangeMaxF
                width: Style.space(54)
                verticalPadding: Style.space(1)
                anchors.verticalCenter: parent.verticalCenter
                text: { var r = host.rangeOf(modelData.key); return r ? String(r.max) : "" }
                placeholderText: String(host.defaultRangeOf(modelData.key).max)
                // Only apply on a REAL edit (see rangeMinF above);
                // empty text drops the saved range back to default.
                onEditingFinished: {
                  var cur = host.rangeOf(modelData.key)
                  // R3-5: saved range for the suppress check (see Min).
                  var saved = host.sensorRanges[modelData.key] || null
                  if (rangeMaxF.text.trim() === "") {
                    if (cur !== null) host.clearSensorRange(modelData.key)
                    return
                  }
                  var v = parseFloat(rangeMaxF.text)
                  // Same R2-6 rule as Min: a typed Max equal to the
                  // default max must still save, so the saved range is
                  // shown/kept and can be edited later.
                  if (!isNaN(v) && !(saved !== null && v === saved.max)) {
                    // Same as the Min field: a blank Min means "use the
                    // default", not 0 — fall back to the current (or
                    // default) min so editing only Max doesn't silently
                    // reset the lower bound to 0.
                    var minV = parseFloat(rangeMinF.text)
                    if (isNaN(minV)) minV = cur ? cur.min : host.defaultRangeOf(modelData.key).min
                    host.setSensorRange(modelData.key, minV, v)
                  }
                }
              }
              // Unit the fields are in (°C, %, RPM, MB/s, …) — fixed
              // width keeps the gradual ticks and fields aligned.
              Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(26)
                horizontalAlignment: Text.AlignLeft
                text: host.rangeUnitOf(modelData.key)
                color: host.uiForegroundSafe
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
            }
          }
        }
      }
    }
  }

  // ================= Sub-tab 1: COLOURS =================
  Column {
    visible: rangesTab.subTab === 1
    width: parent.width
    spacing: Style.space(6)

    Text {
      textFormat: Text.PlainText
      topPadding: Style.space(10)
      text: "GRADUAL COLOURING"
      color: host.uiAccentSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
      HintArea {
        hintsEnabled: host.hintsEnabled
        hintText: "Colour each sensor's graph by where it sits in its range, using the section's gradient stops. The tick in each Min/Max row toggles a sensor; All/None here flips them all."
      }
    }

    // C5: All/None for the Gradual tick column.
    Row {
      width: parent.width
      spacing: Style.space(14)
      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: "Gradual:"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Repeater {
        model: ["All", "None"]
        delegate: Button {
          text: modelData
          fontFamily: host.bar.fontFamily
          fontSize: Style.font.bodySmall
          foreground: host.uiForegroundSafe
          accent: host.uiAccentSafe
          tooltipText: modelData === "All"
                       ? "Gradual colouring on for every sensor"
                       : "Gradual colouring off for every sensor"
          onClicked: host.setAllGradual(modelData === "All")
        }
      }
    }

    // Fill fade checkbox (2026-12-29): the area under each graph line fades
    // from the line colour at the trace down to transparent at the baseline
    // (off = the flat 13% band). Same tick pattern as the master auto-range
    // switch in the Min/Max tab.
    Row {
      width: parent.width
      spacing: Style.space(8)
      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(14)
        height: Style.space(14)
        radius: Style.space(3)
        color: host.fillFade ? host.uiAccentSafe : "transparent"
        border.width: 1.5
        border.color: host.fillFade ? host.uiAccentSafe : host.uiMutedSafe
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: host.setFillFade(!host.fillFade)
        }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Fill fade"
        color: host.uiForegroundSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "The area under each graph line fades from the line colour down to transparent at the baseline. Off draws a flat 13% fill instead."
        }
      }
    }

    // Line fade checkbox (2026-12-29): whether the graph LINE follows the
    // range-gradient colours. Off keeps the line flat while Fill fade can
    // still show the gradient in the fill.
    Row {
      width: parent.width
      spacing: Style.space(8)
      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(14)
        height: Style.space(14)
        radius: Style.space(3)
        color: host.lineFade ? host.uiAccentSafe : "transparent"
        border.width: 1.5
        border.color: host.lineFade ? host.uiAccentSafe : host.uiMutedSafe
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: host.setLineFade(!host.lineFade)
        }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Line fade"
        color: host.uiForegroundSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "The graph line itself follows the range-gradient colours. Off keeps the line a flat colour — Fill fade can still gradient the fill."
        }
      }
    }

    // Global gradient band positions (one setting for every section and
    // surface except the case diagram, which has its own row below): the
    // base colour is held 0-band1 %, colour 1 runs to band2 %, colour 2 to
    // band3 % and colour 3 to 100 %, with each colour change centred inside
    // its band. Invalid or out-of-order values fall back to 70/80/90.
    Row {
      width: parent.width
      spacing: Style.space(6)
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "BANDS:"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "Where the gradient colours switch over each sensor's 0–100 % range: base colour holds to band 1, colour 1 to band 2, colour 2 to band 3, colour 3 to 100 %. Invalid or out-of-order values snap back to 70/80/90."
        }
      }
      TextField {
        id: bandF1
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        width: Style.space(46)
        verticalPadding: Style.space(1)
        anchors.verticalCenter: parent.verticalCenter
        text: String(host.rangeGradientBands[0])
        onEditingFinished: rangesTab.commitBands()
      }
      TextField {
        id: bandF2
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        width: Style.space(46)
        verticalPadding: Style.space(1)
        anchors.verticalCenter: parent.verticalCenter
        text: String(host.rangeGradientBands[1])
        onEditingFinished: rangesTab.commitBands()
      }
      TextField {
        id: bandF3
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        width: Style.space(46)
        verticalPadding: Style.space(1)
        anchors.verticalCenter: parent.verticalCenter
        text: String(host.rangeGradientBands[2])
        onEditingFinished: rangesTab.commitBands()
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "% — colour 1/2/3 band starts"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      // Typing destroys the fields' one-way text bindings, so a commit (or
      // any settings persist) refreshes them explicitly — including snapping
      // back to the effective defaults after an out-of-order entry (R3-6).
      Connections {
        target: host
        function onPaintRevisionChanged() {
          if (bandF1.activeFocus || bandF2.activeFocus || bandF3.activeFocus) return
          bandF1.text = String(host.rangeGradientBands[0])
          bandF2.text = String(host.rangeGradientBands[1])
          bandF3.text = String(host.rangeGradientBands[2])
        }
      }
    }

    // Case-diagram band positions: the diagram's range fades use these
    // instead of the global BANDS. Same three fields, same validation and
    // refresh-on-persist pattern (diagramGradientBands).
    Row {
      width: parent.width
      spacing: Style.space(6)
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "DIAGRAM:"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "The same band positions, but used by the case diagram's range fades instead of the global ones above."
        }
      }
      TextField {
        id: dbandF1
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        width: Style.space(46)
        verticalPadding: Style.space(1)
        anchors.verticalCenter: parent.verticalCenter
        text: String(host.diagramGradientBands[0])
        onEditingFinished: rangesTab.commitDiagramBands()
      }
      TextField {
        id: dbandF2
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        width: Style.space(46)
        verticalPadding: Style.space(1)
        anchors.verticalCenter: parent.verticalCenter
        text: String(host.diagramGradientBands[1])
        onEditingFinished: rangesTab.commitDiagramBands()
      }
      TextField {
        id: dbandF3
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        width: Style.space(46)
        verticalPadding: Style.space(1)
        anchors.verticalCenter: parent.verticalCenter
        text: String(host.diagramGradientBands[2])
        onEditingFinished: rangesTab.commitDiagramBands()
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "% — case-diagram band starts"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Connections {
        target: host
        function onPaintRevisionChanged() {
          if (dbandF1.activeFocus || dbandF2.activeFocus || dbandF3.activeFocus) return
          dbandF1.text = String(host.diagramGradientBands[0])
          dbandF2.text = String(host.diagramGradientBands[1])
          dbandF3.text = String(host.diagramGradientBands[2])
        }
      }
    }

    // Per-section RANGE COLOURS: each section's three configurable stops
    // (centred within the band positions set above — the global BANDS row
    // drives the dashboard/graphs/bars, the DIAGRAM row the case diagram —
    // over each sensor's range). An empty swatch means the theme default
    // (amber, then alarm red). The 0 % stop is the sensor's base colour and
    // is not selector-driven.
    Text {
      textFormat: Text.PlainText
      topPadding: Style.space(8)
      text: "RANGE COLOURS"
      color: host.uiAccentSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        PanelToolTip {
          visible: parent.containsMouse && host.hintsEnabled
          text: "Swatches = the section's gradient stops, low → high: amber, then alarm red (the top end stays the unified alarm red). Empty swatch = theme default."
          width: Math.min(implicitWidth, Style.space(320))
        }
      }
    }
    // Per-section RANGE COLOURS, organised exactly like the Min/Max tab:
    // a tight rule above every section but the first, the section title,
    // then the section's rows. The global ALL SECTIONS / ALL override rows
    // sit above the sections; each section shows its ALL override and base
    // stops full width, then its sensors in the same two-column grid as
    // Min/Max. Every picker is three bindings into stopValue /
    // stopDefault / commitStop (top of this file), so the value cascade
    // and the setters live in one place. Picker row kinds: sections (ALL
    // SECTIONS), all (global ALL), secall (section ALL), stops (section
    // base), sensor (per-element).
    // Global override rows (full width, 150px label + three pickers).
    Row {
      width: parent.width
      height: Style.space(24)
      spacing: Style.space(6)
      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        // Match the sensor grid's label column (cellW - 66) so these
        // pickers line up with the per-sensor pickers below.
        width: rangesTab.width / 2 - Style.space(8) - Style.space(66)
        elide: Text.ElideRight
        text: "ALL SECTIONS"
        color: host.uiAccentSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          PanelToolTip {
            visible: parent.containsMouse && host.hintsEnabled
            text: "Sets this stop for every section at once."
            width: Math.min(implicitWidth, Style.space(320))
          }
        }
      }
      Repeater {
        model: 3
        delegate: RangeColorPicker {
          anchors.verticalCenter: parent.verticalCenter
          value: rangesTab.stopValue("sections", "", "", index)
          defaultValue: rangesTab.stopDefault("sections", "", "", index)
          foreground: host.uiForegroundSafe
          muted: host.uiMutedSafe
          background: host.uiBackground
          popupBorder: host.uiBorderSafe
          accent: host.uiAccentSafe
          onChanged: function(hex) { rangesTab.commitStop("sections", "", "", index, hex) }
        }
      }
    }
    // Section groups: separator + stop captions (first section) + section
    // title + the section's ALL row + the two-column sensor grid —
    // the Min/Max tab's header recipe, item for item.
    Repeater {
      model: host.rangesGroups || []
      delegate: Column {
        id: colourGroup
        readonly property string secName: modelData.name
        readonly property real cellW: (width - Style.space(16)) / 2
        width: parent.width
        spacing: Style.space(1)
        // Section header, compact: a tight rule above every section
        // but the first, then the section title with the user's
        // rename applied (sectionTitle).
        Item {
          visible: index > 0
          width: parent.width
          height: index > 0 ? Style.space(12) : 0
          Rectangle {
            y: Style.space(6)
            width: parent.width - Style.space(10)
            height: Style.space(2)
            anchors.horizontalCenter: parent.horizontalCenter
            color: host.uiMutedSafe
            opacity: 0.4
          }
        }
        // Stop captions over the first section's grid, mirroring the
        // MIN/MAX captions: the spacer is the cell's label column, so
        // 1/2/3 sit over the pickers by construction (cell label width
        // = cellW - space(66): three swatches + three gaps).
        Row {
          visible: index === 0
          spacing: Style.space(16)
          Repeater {
            model: 2
            delegate: Row {
              width: colourGroup.cellW
              spacing: Style.space(6)
              Item { width: colourGroup.cellW - Style.space(66); height: Style.space(18) }
              Repeater {
                model: 3
                delegate: Text {
                  width: Style.space(16)
                  horizontalAlignment: Text.AlignHCenter
                  textFormat: Text.PlainText
                  text: String(index + 1)
                  color: host.uiMutedSafe
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
              }
            }
          }
        }
        Row {
          width: parent.width
          height: Style.space(16)
          spacing: Style.space(8)
          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: host.sectionTitle(colourGroup.secName)
            color: host.uiAccentSafe
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }
        }
        // Section-wide row (full width): the ALL override.
        Row {
          width: parent.width
          height: Style.space(24)
          spacing: Style.space(6)
          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            // Match the sensor grid's label column (cellW - 66) so these
            // pickers line up with the per-sensor pickers below.
            width: colourGroup.cellW - Style.space(66)
            elide: Text.ElideRight
            text: "ALL"
            color: host.uiMutedSafe
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              PanelToolTip {
                visible: parent.containsMouse && host.hintsEnabled
                text: "Section override — these stops win over this section's range colours; individual stops below still win. Empty stop falls through."
                width: Math.min(implicitWidth, Style.space(320))
              }
            }
          }
          Repeater {
            model: 3
            delegate: RangeColorPicker {
              anchors.verticalCenter: parent.verticalCenter
              value: rangesTab.stopValue("secall", colourGroup.secName, "", index)
              defaultValue: rangesTab.stopDefault("secall", colourGroup.secName, "", index)
              foreground: host.uiForegroundSafe
              muted: host.uiMutedSafe
              background: host.uiBackground
              popupBorder: host.uiBorderSafe
              accent: host.uiAccentSafe
              onChanged: function(hex) { rangesTab.commitStop("secall", colourGroup.secName, "", index, hex) }
            }
          }
        }
        // Two-column sensor grid, like Min/Max: each cell keeps the
        // sensor name and its three stop pickers at half the card
        // width, so the pickers line up in columns down the tab.
        GridLayout {
          width: parent.width
          columns: 2
          columnSpacing: Style.space(16)
          rowSpacing: Style.space(2)
          Repeater {
            model: modelData.sensors
            delegate: Row {
              id: colourCell
              readonly property var sensor: modelData
              width: colourGroup.cellW
              spacing: Style.space(6)
              Text {
                width: parent.width - Style.space(66)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: rowLabel(colourCell.sensor.name || colourCell.sensor.short)
                color: host.uiForegroundSafe
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              Repeater {
                model: 3
                delegate: RangeColorPicker {
                  anchors.verticalCenter: parent.verticalCenter
                  value: rangesTab.stopValue("sensor", colourGroup.secName, colourCell.sensor.key, index)
                  defaultValue: rangesTab.stopDefault("sensor", colourGroup.secName, colourCell.sensor.key, index)
                  foreground: host.uiForegroundSafe
                  muted: host.uiMutedSafe
                  background: host.uiBackground
                  popupBorder: host.uiBorderSafe
                  accent: host.uiAccentSafe
                  onChanged: function(hex) { rangesTab.commitStop("sensor", colourGroup.secName, colourCell.sensor.key, index, hex) }
                }
              }
            }
          }
        }
      }
    }
  }

  // ================= Sub-tab 2: ALERTS =================
  // Thresholds + behaviour, moved in from its own top-level tab.
  AlertsTab {
    host: rangesTab.host
    visible: rangesTab.subTab === 2
    width: parent.width
  }
}