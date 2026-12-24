import QtQuick
// AppearanceTab v2 (font fix)

import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "AppearanceTheme.js" as AT

// Appearance tab content for the settings popup (host = Panel.qml root).
// Three base modes — plugin default, follow the Omarchy theme, custom —
// plus per-role overrides (RangeColorPicker) and the per-sensor colour
// pickers moved here from the Ranges tab. Wiring: docs/IMPROVEMENTS.md C8.
//
// Panel-side API this tab expects (added by the C8 wiring):
//   host.appearanceMode          string  "plugin" | "omarchy" | "custom"
//   host.setAppearanceMode(m)    persists { appearanceMode: m }
//   host.appearanceOverrides     object  role -> "#hex" (copyObj of the
//                                setting, so reactive)
//   host.setAppearanceColor(role, hex)   persists the override ("" clears)
//   host.omarchyThemeColors      object|null  parsed theme colors.toml
//   host.rangesSensors           the bound-sensor rows (existing)
//   host.sensorColors / setSensorColor / resetSensorColors (existing)
Column {
  id: root

  property var host: null

  width: parent ? parent.width : 0
  spacing: Style.space(8)

  // ---- mode ---------------------------------------------------------------
  Text {
    width: parent.width
    textFormat: Text.PlainText
    text: "Base palette. Custom colour overrides below apply on top of any mode."
    color: Commons.Color.muted
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    wrapMode: Text.WordWrap
  }

  Repeater {
    model: [
      { id: "plugin", label: "Plugin default (Tokyo Night)" },
      { id: "omarchy", label: "Follow Omarchy theme" },
      { id: "custom", label: "Custom base palette" }
    ]

    delegate: Row {
      required property var modelData
      width: parent.width
      height: Style.space(20)
      spacing: Style.space(8)

      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(14)
        height: Style.space(14)
        radius: Style.space(3)
        color: host.appearanceMode === modelData.id ? Commons.Color.accent : "transparent"
        border.width: 1.5
        border.color: host.appearanceMode === modelData.id ? Commons.Color.accent : Commons.Color.muted
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: host.setAppearanceMode(modelData.id)
        }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: modelData.label
        color: Commons.Color.foreground
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
      }
    }
  }

  Text {
    width: parent.width
    visible: host.appearanceMode === "omarchy"
    textFormat: Text.PlainText
    wrapMode: Text.WordWrap
    color: host.omarchyThemeColors ? Commons.Color.muted : Commons.Color.accent
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    text: host.omarchyThemeColors
      ? "Following the active Omarchy theme's colors.toml."
      : "Theme colors not loaded yet — they appear after the next sample."
  }

  // ---- custom base palette -------------------------------------------------
  Text {
    width: parent.width
    visible: host.appearanceMode === "custom"
    topPadding: Style.space(6)
    textFormat: Text.PlainText
    text: "Custom base palette"
    color: Commons.Color.foreground
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.body
    font.bold: true
  }

  Repeater {
    visible: host.appearanceMode === "custom"
    model: AT.ROLES

    delegate: Row {
      required property var modelData
      width: parent.width
      height: Style.space(20)
      spacing: Style.space(6)

      Text {
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(190)
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: modelData.label
        color: Commons.Color.foreground
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      RangeColorPicker {
        anchors.verticalCenter: parent.verticalCenter
        value: host.appearanceOverrides[modelData.id] || ""
        onChanged: function(hex) { host.setAppearanceColor(modelData.id, hex) }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        // Show the resolved base (what the value would be without the override).
        text: (host.appearanceMode === "omarchy" && host.omarchyThemeColors)
          ? AT.derivePalette(host.omarchyThemeColors, {})[modelData.id]
          : modelData.fallback
        color: Commons.Color.muted
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }
  }

  // ---- per-sensor colours (moved from the Ranges tab) ----------------------
  Row {
    width: parent.width
    topPadding: Style.space(8)
    spacing: Style.space(6)

    Text {
      textFormat: Text.PlainText
      text: "Per-sensor colours"
      color: Commons.Color.foreground
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
    }
    Item { width: Style.space(6); height: 1 }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "(was on the Ranges tab)"
      color: Commons.Color.muted
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
  }

  Repeater {
    model: host.rangesSensors || []

    delegate: Row {
      required property var modelData
      width: parent.width
      height: Style.space(20)
      spacing: Style.space(6)

      Text {
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(190)
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: modelData.name || modelData.short
        color: Commons.Color.foreground
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      RangeColorPicker {
        anchors.verticalCenter: parent.verticalCenter
        value: host.sensorColors[modelData.key] || ""
        onChanged: function(hex) { host.setSensorColor(modelData.key, hex) }
      }
    }
  }

  // Text-styled button (qs.Ui.Button has no `font` property here).
  Text {
    text: "Reset all per-sensor colours"
    textFormat: Text.PlainText
    color: Commons.Color.accent
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: host.resetSensorColors()
    }
  }
}
