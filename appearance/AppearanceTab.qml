import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import ".."
import "AppearanceTheme.js" as AT

// Appearance tab content for the settings popup (host = Panel.qml root).
// Base palettes (plugin default, an Omarchy theme, white/grey) plus
// per-role overrides (RangeColorPicker) and the per-sensor colour pickers
// moved here from the Ranges tab. Wiring: docs/IMPROVEMENTS.md C8.
//
// Panel-side API this tab expects:
//   host.appearanceMode          string  "plugin" | "omarchy" | "grey"
//   host.setAppearanceMode(m)    persists { appearanceMode: m }
//   host.appearanceOverrides     object  role -> "#hex" (copyObj of the
//                                setting, so reactive)
//   host.setAppearanceColor(role, hex)   persists the override ("" clears)
//   host.appearanceTheme         string  "": follow OS; name: pinned theme
//   host.setAppearanceTheme(t)   persists { appearanceTheme: t }
//   host.omarchyThemes           installed theme folder names (dropdown)
//   host.omarchyThemeColors      object|null  parsed theme colors.toml
//   host.rangesSensors           the bound-sensor rows (existing)
//   host.sensorColors / setSensorColor / resetSensorColors (existing)
Column {
  id: root

  property var host: null

  width: parent ? parent.width : 0
  spacing: Style.space(8)

  readonly property string followValue: "__follow__"

  // ---- base palette mode ---------------------------------------------------
  Text {
    width: parent.width
    textFormat: Text.PlainText
    text: "Base palette. Per-component overrides below apply on top of any mode (except White / grey)."
    color: Commons.Color.muted
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    wrapMode: Text.WordWrap
  }

  Repeater {
    model: [
      { id: "plugin", label: "Plugin default (Tokyo Night)" },
      { id: "omarchy", label: "Omarchy theme" },
      { id: "grey", label: "White / grey" }
    ]

    delegate: Item {
      required property var modelData
      width: parent.width
      height: Style.space(20)

      Row {
        anchors.fill: parent
        spacing: Style.space(8)

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(14)
          height: Style.space(14)
          radius: Style.space(3)
          color: host.appearanceMode === modelData.id ? Commons.Color.accent : "transparent"
          border.width: 1.5
          border.color: host.appearanceMode === modelData.id ? Commons.Color.accent : Commons.Color.muted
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
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.setAppearanceMode(modelData.id)
      }
    }
  }

  // ---- Omarchy theme picker ------------------------------------------------
  // Always visible: picks any installed Omarchy theme regardless of what the
  // OS is set to (selecting one also switches the base palette to Omarchy
  // theme mode). The follow option uses a non-empty sentinel so FlatDropdown
  // treats it as a real selection (value "" renders the placeholder colour).
  Row {
    width: parent.width
    spacing: Style.space(8)

    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "Theme"
      color: Commons.Color.foreground
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
    }
    FlatDropdown {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(240)
      value: host.appearanceTheme === "" ? root.followValue : host.appearanceTheme
      options: {
        var out = [{ value: root.followValue, label: "Follow current OS theme" }]
        var names = host.omarchyThemes || []
        for (var i = 0; i < names.length; i++)
          out.push({ value: names[i], label: AT.themeLabel(names[i]) })
        return out
      }
      onChanged: function(v) {
        host.setAppearanceTheme(v === root.followValue ? "" : v)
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
      ? (host.appearanceTheme === ""
         ? "Following the active Omarchy theme's colors.toml."
         : "Pinned to the \"" + AT.themeLabel(host.appearanceTheme) + "\" theme's colors.toml.")
      : "Theme colors not loaded yet — they appear after the next sample."
  }

  // ---- per-component colour overrides --------------------------------------
  Text {
    width: parent.width
    topPadding: Style.space(6)
    textFormat: Text.PlainText
    text: "Colour overrides"
    color: Commons.Color.foreground
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.body
    font.bold: true
  }
  Text {
    width: parent.width
    textFormat: Text.PlainText
    wrapMode: Text.WordWrap
    color: Commons.Color.muted
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    text: host.appearanceMode === "grey"
      ? "Ignored while White / grey is selected; stored picks return in the other modes."
      : "Leave a swatch empty to use the base colour shown on the right."
  }

  Repeater {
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
        // The resolved base colour (what the picker falls back to in the
        // current mode, before any override).
        text: host.appearanceMode === "grey"
          ? AT.greyPalette()[modelData.id]
          : (host.appearanceMode === "omarchy" && host.omarchyThemeColors
             ? AT.derivePalette(host.omarchyThemeColors, {})[modelData.id]
             : modelData.fallback)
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
      text: host.appearanceMode === "grey"
        ? "(ignored in White / grey)"
        : "(override the base palette per sensor)"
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
