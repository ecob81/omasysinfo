import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import ".."

// Case tab content for the settings popup (host = Panel.qml root).
// Extracted from SettingsPopup.qml (A3, 2026-12-28).
Column {
  property var host: null

  // Case-tab sensor assignment rows, per diagram layout: label + catalog
  // target. Ridge has its own fan channels; the Montech uses the Extra
  // Sensors slots for rad fans/pumps and rad coolants.
  property var caseSensorRows: host.caseDiagramLayout === "ridge" ? [
    { label: "CPU temperature", target: "cpu-temp" },
    { label: "GPU temperature", target: "gpu-temp" },
    { label: "VRAM temperature", target: "vram-temp" },
    { label: "RAM temperature", target: "ram-temp" },
    { label: "Case temperature", target: "case-temp" },
    { label: "GPU fan 1", target: "gpu-fan-1" },
    { label: "GPU fan 2", target: "gpu-fan-2" },
    { label: "Top exhaust fan", target: "exhaust-fan" },
    { label: "Bottom intake fans", target: "intake-fan" },
    { label: "CPU fan", target: "cpu-fan" }
  ] : [
    { label: "CPU temperature", target: "cpu-temp" },
    { label: "GPU temperature", target: "gpu-temp" },
    { label: "VRAM temperature", target: "vram-temp" },
    { label: "RAM temperature", target: "ram-temp" },
    { label: "CPU rad coolant", target: "extra-sensor-1" },
    { label: "GPU rad coolant", target: "extra-sensor-2" },
    { label: "Case temperature", target: "extra-sensor-3" },
    { label: "CPU rad fans", target: "extra-sensor-7" },
    { label: "CPU pump", target: "extra-sensor-8" },
    { label: "GPU rad fans", target: "extra-sensor-9" },
    { label: "GPU pump", target: "extra-sensor-10" }
  ]
  width: parent.width
  spacing: Style.space(6)

  Text {
    textFormat: Text.PlainText
    topPadding: Style.space(10)
    text: "LAYOUT"
    color: host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      PanelToolTip {
        visible: parent.containsMouse && host.hintsEnabled
        text: "Which build the CASE tab draws. Both layouts follow your bindings and Ranges-tab colours."
        width: Math.min(implicitWidth, Style.space(320))
      }
    }
  }

  Row {
    width: parent.width
    spacing: Style.space(8)

    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      height: Style.space(14)
      radius: Style.space(3)
      color: host.showCaseDiagram ? host.uiAccentSafe : "transparent"
      border.width: 1.5
      border.color: host.showCaseDiagram ? host.uiAccentSafe : host.uiMutedSafe
      MouseArea {
        anchors.fill: parent
        onClicked: {
          var v = !host.showCaseDiagram
          // Turning the tab off while it is open drops back to
          // SYSTEM, so the window never sits on a hidden tab.
          var patch = { showCaseDiagram: v }
          if (!v && host.mainTab === 2) patch.mainTab = 0
          host.persistSettings(patch)
        }
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Show case diagram tab (CASE)"
      color: host.uiForegroundSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      HintArea {
        hintsEnabled: host.hintsEnabled
        hintText: "Adds the CASE tab to the dashboard window. Unticking hides it — and closes the tab if it's currently open."
      }
    }
  }
  Text {
    width: parent.width
    visible: !host.showCaseDiagram
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    text: "CASE tab hidden — tick the box above to show it."
    color: host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  Row {
    width: parent.width
    spacing: Style.space(8)
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      height: Style.space(14)
      radius: Style.space(3)
      color: host.caseDiagramLayout === "king95" ? host.uiAccentSafe : "transparent"
      border.width: 1.5
      border.color: host.caseDiagramLayout === "king95" ? host.uiAccentSafe : host.uiMutedSafe
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.persistSettings({ caseDiagramLayout: "king95" })
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Montech KING 95 PRO (water-cooled)"
      color: host.uiForegroundSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      HintArea {
        hintsEnabled: host.hintsEnabled
        hintText: "Draw the KING 95 PRO build: water-cooled, with rad coolant and pump readouts fed from the Extra Sensors slots."
      }
    }
  }
  Row {
    width: parent.width
    spacing: Style.space(8)
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      height: Style.space(14)
      radius: Style.space(3)
      color: host.caseDiagramLayout === "ridge" ? host.uiAccentSafe : "transparent"
      border.width: 1.5
      border.color: host.caseDiagramLayout === "ridge" ? host.uiAccentSafe : host.uiMutedSafe
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.persistSettings({ caseDiagramLayout: "ridge" })
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Fractal Ridge (air-cooled, GPU on top riser)"
      color: host.uiForegroundSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      HintArea {
        hintsEnabled: host.hintsEnabled
        hintText: "Draw the Fractal Ridge build: air-cooled with the GPU on a top riser, and its own fan channels for the bindings below."
      }
    }
  }

  Text {
    textFormat: Text.PlainText
    text: "SENSOR BINDINGS"
    color: host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      PanelToolTip {
        visible: parent.containsMouse && host.hintsEnabled
        text: "Pick the sensor feeding each readout. CPU/GPU temps default; choosing “no sensor” turns a readout off."
        width: Math.min(implicitWidth, Style.space(320))
      }
    }
  }

  Repeater {
    model: caseSensorRows
    Row {
      width: parent.width
      spacing: Style.space(8)
      Text {
        width: Style.space(170)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        // Hard-coded role label from caseSensorRows — the left
        // column never derives names from bindings or renames.
        text: modelData.label
        color: host.uiForegroundSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }
      FlatDropdown {
        foreground: host.uiForegroundSafe
        background: host.uiBackground
        popupBorder: host.uiBorderSafe
        accent: host.uiAccentSafe
        muted: host.uiMutedSafe
        width: parent.width - Style.space(170) - Style.space(8)
        rowHeight: Style.space(20)
        showLabel: false
        placeholderText: "select sensor"
        // R9-1: every Case row whose diagram element hides without
        // an explicit binding gets the "no sensor" escape hatch —
        // that's all rows except CPU/GPU temp, whose elements always
        // show via their default (boundVal).
        options: (modelData.target === "cpu-temp" || modelData.target === "gpu-temp")
                 ? host.caseSensorOptions
                 : host.caseSensorOptionsWithBlank
        // boundKey falls back to the target's automatic default, so
        // the trigger shows the effective sensor even before a pick.
        value: host.boundKey(modelData.target)
        onChanged: function(v) { host.setBinding(modelData.target, v) }
      }
    }
  }
}
