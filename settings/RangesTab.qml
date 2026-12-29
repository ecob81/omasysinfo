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

  // Sensor labels carry their unit ("CPU load %", "RAM used GiB"); the
  // rows show the unit once, after the max field, so strip the
  // trailing unit word here. RAM/VRAM "used" range in % of total,
  // so their "GiB" suffix goes too — the % unit says it all.
  function rowLabel(name) {
    return String(name || "").replace(/\s+(GiB|%|°C|W|RPM|MB\/s|GHz|MHz|V|A)$/, "")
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
          color: subTab.active ? host.uiForeground : host.blendColor(host.uiMuted, host.uiForeground, 0.5)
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
      color: host.uiAccent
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
        foreground: host.uiForeground
        accent: host.uiAccent
        tooltipBackground: host.uiBackground
        tooltipForeground: host.uiForeground
        tooltipBorder: host.uiBorder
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
        color: host.autoRangeAll ? host.uiAccent : "transparent"
        border.width: 1.5
        border.color: host.autoRangeAll ? host.uiAccent : host.uiMuted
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
        color: host.uiForeground
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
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
            color: host.uiMuted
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
                color: host.uiMuted
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              Text {
                width: Style.space(54)
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: "MAX"
                color: host.uiMuted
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
            color: host.uiAccent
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
                color: host.gradualOff(rangeRow.sensorKey) ? "transparent" : host.uiAccent
                border.width: 1.5
                border.color: host.gradualOff(rangeRow.sensorKey) ? host.uiMuted : host.uiAccent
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
                color: host.uiForeground
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              TextField {
                foreground: host.uiForeground
                accent: host.uiAccent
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
                foreground: host.uiForeground
                accent: host.uiAccent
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
                color: host.uiForeground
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
      color: host.uiAccent
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
    }

    // C5: All/None for the Gradual tick column.
    Row {
      width: parent.width
      spacing: Style.space(14)
      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: "Gradual:"
        color: host.uiMuted
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Repeater {
        model: ["All", "None"]
        delegate: Button {
          text: modelData
          fontFamily: host.bar.fontFamily
          fontSize: Style.font.bodySmall
          foreground: host.uiForeground
          accent: host.uiAccent
          tooltipText: modelData === "All"
                       ? "Gradual colouring on for every sensor"
                       : "Gradual colouring off for every sensor"
          onClicked: host.setAllGradual(modelData === "All")
        }
      }
    }

    // Fill fade toggle: the area under each graph line fades from the line
    // colour at the trace down to transparent at the baseline (off = the
    // flat 13% band). Same two-button pattern as Gradual above.
    Row {
      width: parent.width
      spacing: Style.space(14)
      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: "Fill fade:"
        color: host.uiMuted
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Repeater {
        model: ["On", "Off"]
        delegate: Button {
          text: modelData
          fontFamily: host.bar.fontFamily
          fontSize: Style.font.bodySmall
          foreground: host.uiForeground
          accent: host.uiAccent
          tooltipText: modelData === "On"
                       ? "Fade the graph fill from the line colour at the trace to transparent at the baseline"
                       : "Flat translucent fill band under the graph line"
          onClicked: host.setFillFade(modelData === "On")
        }
      }
    }

    // Global gradient band positions (one setting for every section and
    // surface): the base colour is held 0-band1 %, colour 1 runs to band2 %,
    // colour 2 to band3 % and colour 3 to 100 %, with each colour change
    // centred inside its band. Invalid or out-of-order values fall back to
    // the 70/80/90 defaults.
    Row {
      width: parent.width
      spacing: Style.space(6)
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "BANDS:"
        color: host.uiMuted
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      TextField {
        id: bandF1
        foreground: host.uiForeground
        accent: host.uiAccent
        width: Style.space(46)
        verticalPadding: Style.space(1)
        anchors.verticalCenter: parent.verticalCenter
        text: String(host.rangeGradientBands[0])
        onEditingFinished: rangesTab.commitBands()
      }
      TextField {
        id: bandF2
        foreground: host.uiForeground
        accent: host.uiAccent
        width: Style.space(46)
        verticalPadding: Style.space(1)
        anchors.verticalCenter: parent.verticalCenter
        text: String(host.rangeGradientBands[1])
        onEditingFinished: rangesTab.commitBands()
      }
      TextField {
        id: bandF3
        foreground: host.uiForeground
        accent: host.uiAccent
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
        color: host.uiMuted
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

    // Per-section RANGE COLOURS: each section's three configurable stops
    // (70-80 / 80-90 / 90-100 % of each sensor's range). An empty swatch
    // means the theme default (amber, then alarm red). The 0 % stop is the
    // sensor's base colour and is not selector-driven.
    Text {
      textFormat: Text.PlainText
      topPadding: Style.space(8)
      text: "RANGE COLOURS"
      color: host.uiAccent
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
    // All-sections row: the same three stops, applied to every section at
    // once. The swatch shows the stop when every section agrees on it, and
    // the theme default when they differ.
    Row {
      width: parent.width
      height: Style.space(16)
      spacing: Style.space(8)
      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: "ALL SECTIONS"
        color: host.uiAccent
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
    }
    Row {
      width: parent.width
      height: Style.space(26)
      spacing: Style.space(6)
      Repeater {
        model: 3
        delegate: RangeColorPicker {
          anchors.verticalCenter: parent.verticalCenter
          value: {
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
          defaultValue: [host.palUsageWarn, host.palUrgent, host.palUrgent][index]
          foreground: host.uiForeground
          muted: host.uiMuted
          background: host.uiBackground
          popupBorder: host.uiBorder
          accent: host.uiAccent
          onChanged: function(hex) { host.setAllRangeGradientStops(index, hex) }
        }
      }
    }
    // Global flat override: one colour for EVERY sensor, replacing the
    // gradient everywhere. Section and individual swatches below win over
    // it; empty swatch = the gradient system applies.
    Row {
      width: parent.width
      height: Style.space(26)
      spacing: Style.space(8)
      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: "ALL"
        color: host.uiAccent
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          PanelToolTip {
            visible: parent.containsMouse && host.hintsEnabled
            text: "Flat colour for every sensor — overrides all range colours. Section and individual swatches still win over it. Empty = gradient colours."
            width: Math.min(implicitWidth, Style.space(320))
          }
        }
      }
      RangeColorPicker {
        anchors.verticalCenter: parent.verticalCenter
        value: host.allColor
        defaultValue: ""
        foreground: host.uiForeground
        muted: host.uiMuted
        background: host.uiBackground
        popupBorder: host.uiBorder
        accent: host.uiAccent
        onChanged: function(hex) { host.setAllColor(hex) }
      }
    }
    Repeater {
      model: host.rangesGroups || []
      delegate: Column {
        readonly property string secName: modelData.name
        width: parent.width
        spacing: Style.space(2)
        Row {
          width: parent.width
          height: Style.space(22)
          spacing: Style.space(8)
          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: host.sectionTitle(modelData.name)
            color: host.uiAccent
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }
          // Section ALL: flat colour for every sensor in this section —
          // overrides the range colours; individual swatches below win.
          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: "ALL"
            color: host.uiMuted
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              PanelToolTip {
                visible: parent.containsMouse && host.hintsEnabled
                text: "Flat colour for every sensor in this section — overrides the range colours. Individual swatches below still win. Empty = gradient colours."
                width: Math.min(implicitWidth, Style.space(320))
              }
            }
          }
          RangeColorPicker {
            anchors.verticalCenter: parent.verticalCenter
            value: host.sectionColors[secName] || ""
            defaultValue: ""
            foreground: host.uiForeground
            muted: host.uiMuted
            background: host.uiBackground
            popupBorder: host.uiBorder
            accent: host.uiAccent
            onChanged: function(hex) { host.setSectionColor(secName, hex) }
          }
        }
        Row {
          width: parent.width
          height: Style.space(26)
          spacing: Style.space(6)
          Repeater {
            model: 3
            delegate: RangeColorPicker {
              anchors.verticalCenter: parent.verticalCenter
              value: ((host.rangeGradientStops[secName] || [])[index]) || ""
              defaultValue: [host.palUsageWarn, host.palUrgent, host.palUrgent][index]
              foreground: host.uiForeground
              muted: host.uiMuted
              background: host.uiBackground
              popupBorder: host.uiBorder
              accent: host.uiAccent
              onChanged: function(hex) { host.setRangeGradientStop(secName, index, hex) }
            }
          }
        }
        // Per-sensor range colours: every element of the Min/Max list gets
        // its own three gradient stops here (same band system as the section
        // row above). A set stop replaces the section's stop for this sensor;
        // an empty stop falls back to the section's. Sensor stops win over
        // the section ALL and the global ALL flat pickers.
        Repeater {
          model: modelData.sensors || []
          delegate: Row {
            readonly property string sKey: modelData.key
            width: parent.width
            height: Style.space(22)
            spacing: Style.space(8)
            Text {
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - Style.space(76)
              elide: Text.ElideRight
              text: rowLabel(modelData.name || modelData.short)
              color: host.uiForeground
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            Repeater {
              model: 3
              delegate: RangeColorPicker {
                anchors.verticalCenter: parent.verticalCenter
                value: ((host.sensorStops[sKey] || [])[index]) || ""
                defaultValue: ((host.rangeGradientStops[secName] || [])[index]) || ""
                foreground: host.uiForeground
                muted: host.uiMuted
                background: host.uiBackground
                popupBorder: host.uiBorder
                accent: host.uiAccent
                onChanged: function(hex) { host.setSensorStop(sKey, index, hex) }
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