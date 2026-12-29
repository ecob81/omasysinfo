import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import ".."
import "../appearance"

// Ranges tab content for the settings popup (host = Panel.qml root).
// Extracted from SettingsPopup.qml (A3, 2026-12-28).
Column {
  property var host: null
  width: parent.width
  spacing: Style.space(6)

  // Persist the three band fields together (one global setting).
  function commitBands() {
    host.setRangeGradientBands(parseFloat(bandF1.text),
                               parseFloat(bandF2.text),
                               parseFloat(bandF3.text))
  }

  Text {
    width: parent.width
    topPadding: Style.space(10)
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    text: "Choose a min and max per sensor — graphs and colours follow this range. Empty fields use the sensor's default range (shown as placeholders). The tick before each name keeps gradual hot-fade colouring on; Auto-range everything makes every sensor's max chase the highest value seen."
    color: host.uiMuted
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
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

  Text {
    textFormat: Text.PlainText
    text: "THRESHOLD ALERTS"
    color: host.uiAccent
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
  }
  Row {
    width: parent.width
    spacing: Style.space(16)
    Column {
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: "Disk alert (%)"
        color: host.uiMuted
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      TextField {
        foreground: host.uiForeground
        accent: host.uiAccent
        id: diskAlertField
        width: Style.space(64)
        verticalPadding: Style.space(1)
        text: String(host.alertDiskPct)
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        onEditingFinished: {
          var v = parseInt(diskAlertField.text)
          if (isNaN(v)) { diskAlertField.text = String(host.alertDiskPct); return }
          v = Math.max(0, Math.min(100, v))
          diskAlertField.text = String(v)
          host.persistSettings({ alertDiskPct: v })
        }
      }
    }
    Column {
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: "RAM alert (%)"
        color: host.uiMuted
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      TextField {
        foreground: host.uiForeground
        accent: host.uiAccent
        id: ramAlertField
        width: Style.space(64)
        verticalPadding: Style.space(1)
        text: String(host.alertRamPct)
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        onEditingFinished: {
          var v = parseInt(ramAlertField.text)
          if (isNaN(v)) { ramAlertField.text = String(host.alertRamPct); return }
          v = Math.max(0, Math.min(100, v))
          ramAlertField.text = String(v)
          host.persistSettings({ alertRamPct: v })
        }
      }
    }
    Column {
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: "Temp alarm (% of range)"
        color: host.uiMuted
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      TextField {
        foreground: host.uiForeground
        accent: host.uiAccent
        id: tempAlertField
        width: Style.space(64)
        verticalPadding: Style.space(1)
        text: String(host.alertTempPct)
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        onEditingFinished: {
          var v = parseInt(tempAlertField.text)
          if (isNaN(v)) { tempAlertField.text = String(host.alertTempPct); return }
          v = Math.max(0, Math.min(100, v))
          tempAlertField.text = String(v)
          host.persistSettings({ alertTempPct: v })
        }
      }
    }
    Column {
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: "Fan alarm (RPM, low)"
        color: host.uiMuted
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      TextField {
        foreground: host.uiForeground
        accent: host.uiAccent
        id: fanAlertField
        width: Style.space(64)
        verticalPadding: Style.space(1)
        text: String(host.alertFanRpm)
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        onEditingFinished: {
          var v = parseInt(fanAlertField.text)
          if (isNaN(v)) { fanAlertField.text = String(host.alertFanRpm); return }
          // R5-7: upper clamp — a typo like 50000 would arm a
          // low-speed alarm that fires for every spun fan.
          v = Math.max(0, Math.min(60000, v))
          fanAlertField.text = String(v)
          host.persistSettings({ alertFanRpm: v })
        }
      }
    }
  }
  Text {
    width: parent.width
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    text: "0 turns an alarm off. Temperature (CPU/GPU/RAM/Extra): alerts when the value rises above X% of the sensor's range maximum — an early warning below the 100% alert. Fan: alerts when a spinning fan drops below X RPM."
    color: host.uiMuted
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  Text {
    textFormat: Text.PlainText
    text: "ALERT BEHAVIOUR"
    color: host.uiAccent
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
  }
  Row {
    spacing: Style.space(8)
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      height: Style.space(14)
      radius: Style.space(3)
      color: host.alertRedText ? host.uiAccent : "transparent"
      border.width: 1.5
      border.color: host.alertRedText ? host.uiAccent : host.uiMuted
      MouseArea {
        anchors.fill: parent
        onClicked: host.persistSettings({ alertRedText: !host.alertRedText })
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Top bar text turns red during an alert"
      color: host.uiForeground
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
    }
  }
  Row {
    spacing: Style.space(8)
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      height: Style.space(14)
      radius: Style.space(3)
      color: host.alertNotify ? host.uiAccent : "transparent"
      border.width: 1.5
      border.color: host.alertNotify ? host.uiAccent : host.uiMuted
      MouseArea {
        anchors.fill: parent
        onClicked: host.persistSettings({ alertNotify: !host.alertNotify })
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Desktop notifications for alerts"
      color: host.uiForeground
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
    }
  }
  Row {
    spacing: Style.space(8)
    visible: host.alertNotify
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      height: Style.space(14)
      radius: Style.space(3)
      color: host.alertNotifyPersistent ? host.uiAccent : "transparent"
      border.width: 1.5
      border.color: host.alertNotifyPersistent ? host.uiAccent : host.uiMuted
      MouseArea {
        anchors.fill: parent
        onClicked: host.persistSettings({ alertNotifyPersistent: !host.alertNotifyPersistent })
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Notifications stay on screen until dismissed"
      color: host.uiForeground
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
    }
  }

  Text {
    textFormat: Text.PlainText
    text: "GRADUAL COLOURING"
    color: host.uiAccent
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
  }
  Row {
    width: parent.width
    spacing: Style.space(8)
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      height: Style.space(14)
      radius: Style.space(3)
      color: host.graphRedline ? host.uiAccent : "transparent"
      border.width: 1.5
      border.color: host.graphRedline ? host.uiAccent : host.uiMuted
      MouseArea {
        anchors.fill: parent
        onClicked: host.persistSettings({ graphRedline: !host.graphRedline })
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Red fade at graph top"
      color: host.uiForeground
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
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
      color: host.uiMuted
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
    Repeater {
      model: ["All", "None"]
      delegate: Text {
        textFormat: Text.PlainText
        text: modelData
        color: host.uiAccent
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: host.setAllGradual(modelData === "All")
        }
      }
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
      text: "Auto-range everything — every sensor's max chases the highest value seen"
      color: host.uiForeground
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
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
      onEditingFinished: host.commitBands()
    }
    TextField {
      id: bandF2
      foreground: host.uiForeground
      accent: host.uiAccent
      width: Style.space(46)
      verticalPadding: Style.space(1)
      anchors.verticalCenter: parent.verticalCenter
      text: String(host.rangeGradientBands[1])
      onEditingFinished: host.commitBands()
    }
    TextField {
      id: bandF3
      foreground: host.uiForeground
      accent: host.uiAccent
      width: Style.space(46)
      verticalPadding: Style.space(1)
      anchors.verticalCenter: parent.verticalCenter
      text: String(host.rangeGradientBands[2])
      onEditingFinished: host.commitBands()
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "% — colour 1 / 2 / 3 band starts (base held to the first)"
      color: host.uiMuted
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
  }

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
      // rename applied (sectionTitle). Kept small so the whole
      // list fits without scrolling.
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
      Row {
        width: parent.width
        height: Style.space(16)
        spacing: Style.space(8)
        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: host.sectionTitle(modelData.name)
          color: host.uiMuted
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
      }
      // Range gradient selectors: the section's three configurable stops
      // (70-80 / 80-90 / 90-100 % of each sensor's range). An empty swatch
      // means the theme default (amber, then alarm red). The 0 % stop is the
      // sensor's base colour and is not selector-driven.
      Row {
        width: parent.width
        height: Style.space(26)
        spacing: Style.space(6)
        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "RANGE COLOURS"
          color: host.uiMuted
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          opacity: 0.75
        }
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
          // Gradual-colouring tick first, like the Window-tab rows
          // (explained by the GRADUAL COLOURING heading above).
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
            text: modelData.name || modelData.short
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
          // width keeps the Auto ticks and swatches aligned.
          Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(26)
            horizontalAlignment: Text.AlignLeft
            text: host.rangeUnitOf(modelData.key)
            color: host.uiForeground
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
          // Colour pickers moved to the Appearance tab
          // (docs/IMPROVEMENTS.md C8) — this row keeps only the
          // gradual tick, min/max and unit (the per-sensor Auto
          // ticks became the master switch, 2026-12-29).
        }
      }
      }
    }
  }
}
