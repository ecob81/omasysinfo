import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import ".."
import "AppearanceTheme.js" as AT

// Appearance tab content for the settings popup (host = Panel.qml root).
// Same layout language as the other settings tabs: one description line,
// ALL-CAPS accent section headings, muted bold group headers, tight rules
// between groups and two-column lists. Three sections: base palette, custom
// part colours (grouped via AT.ROLE_GROUPS), and sensor colours (same
// sections as the Ranges tab). Wiring: docs/IMPROVEMENTS.md C8.
//
// Panel-side API this tab expects:
//   host.appearanceMode          string  "plugin" | "omarchy" | "grey"
//   host.setAppearanceMode(m)    persists { appearanceMode: m }
//   host.appearanceOverrides     object  role -> "#hex" (copyObj of the
//                                setting, so reactive)
//   host.setAppearanceColor(role, hex)   persists the override ("" clears)
//   host.resetAppearanceOverrides()       clears every part override
//   host.appearanceTheme         string  "": follow OS; name: pinned theme
//   host.setAppearanceTheme(t)   persists { appearanceTheme: t, appearanceMode: "omarchy" }
//   host.omarchyThemes           installed theme folder names (dropdown)
//   host.omarchyThemeColors      object|null  parsed theme colors.toml
//   host.rangesGroups            Ranges-tab sensor groups (same sections)
//   host.rangesSensors           every bound sensor row (fallback group)
//   host.sensorColors / setSensorColor / resetSensorColors (existing)
Column {
  id: root

  property var host: null

  width: parent ? parent.width : 0
  spacing: Style.space(6)

  readonly property string followValue: "__follow__"
  readonly property real cellWidth: (width - Style.space(16)) / 2

  // Resolved base colour per role for the selected palette (before part
  // overrides): grey in White / grey mode, theme-derived in Omarchy mode,
  // plugin fallback otherwise.
  readonly property var basePalette: root.computeBasePalette()
  function computeBasePalette() {
    if (host.appearanceMode === "grey") return AT.greyPalette()
    if (host.appearanceMode === "omarchy" && host.omarchyThemeColors)
      return AT.derivePalette(host.omarchyThemeColors, {})
    var out = {}
    for (var i = 0; i < AT.ROLES.length; i++)
      out[AT.ROLES[i].id] = AT.ROLES[i].fallback
    return out
  }
  function effectiveHex(id) {
    if (host.appearanceMode === "grey") return root.basePalette[id]
    return host.appearanceOverrides[id] || root.basePalette[id]
  }
  function countKeys(obj) {
    return obj ? Object.keys(obj).length : 0
  }

  // Sensor colour groups: the Ranges-tab sections (same names and order),
  // then any remaining bound sensor (e.g. bar-only) as OTHER.
  readonly property var sensorGroups: root.buildSensorGroups()
  function buildSensorGroups() {
    var out = []
    var seen = {}
    var rg = host.rangesGroups || []
    for (var i = 0; i < rg.length; i++) {
      var sensors = []
      var list = rg[i].sensors || []
      for (var j = 0; j < list.length; j++) {
        if (seen[list[j].key]) continue
        seen[list[j].key] = true
        sensors.push(list[j])
      }
      if (sensors.length)
        out.push({ name: rg[i].name, title: host.sectionTitle(rg[i].name), sensors: sensors })
    }
    var extra = []
    var rs = host.rangesSensors || []
    for (var k = 0; k < rs.length; k++) {
      if (seen[rs[k].key]) continue
      seen[rs[k].key] = true
      extra.push(rs[k])
    }
    if (extra.length) out.push({ name: "other", title: "OTHER", sensors: extra })
    return out
  }

  // ---- intro ---------------------------------------------------------------
  Text {
    width: parent.width
    topPadding: Style.space(10)
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    text: "Choose how the dashboard and bar are coloured — pick a base palette, then override individual parts or sensors if needed."
    color: Commons.Color.muted
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  // ---- base palette --------------------------------------------------------
  Text {
    textFormat: Text.PlainText
    text: "BASE PALETTE"
    color: Commons.Color.accent
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
  }

  Repeater {
    model: [
      { id: "plugin", label: "Plugin default (Tokyo Night)" },
      { id: "omarchy", label: "Omarchy theme" },
      { id: "grey", label: "White / grey (monochrome)" }
    ]

    delegate: Column {
      required property var modelData
      width: parent.width
      spacing: Style.space(4)

      Item {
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

      // Theme picker lives under the Omarchy theme option (always visible,
      // even in the other modes — picking one switches to Omarchy theme).
      // The follow option uses a non-empty sentinel so FlatDropdown treats
      // it as a real selection (value "" renders the placeholder colour).
      Column {
        visible: modelData.id === "omarchy"
        x: Style.space(22)
        width: parent.width - Style.space(22)
        spacing: Style.space(3)

        Row {
          width: parent.width
          spacing: Style.space(8)

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "Theme"
            color: Commons.Color.muted
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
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
               ? "Following the active OS theme's colors.toml."
               : "Pinned to \"" + AT.themeLabel(host.appearanceTheme) + "\" — the active OS theme is ignored.")
            : "Theme colours not loaded yet — they appear after the next sample."
        }
      }
    }
  }

  Text {
    width: parent.width
    visible: host.appearanceMode !== "omarchy"
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    color: Commons.Color.muted
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    text: host.appearanceMode === "grey"
      ? "Everything is drawn in white and grey; custom colours below are ignored."
      : "Built-in Tokyo Night palette; custom colours below apply on top of it."
  }

  // ---- custom part colours -------------------------------------------------
  Item {
    width: parent.width
    height: Style.space(18)

    Text {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "CUSTOM COLOURS"
      color: Commons.Color.accent
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
    }
    Text {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      visible: root.countKeys(host.appearanceOverrides) > 0
      textFormat: Text.PlainText
      text: "Reset part colours"
      color: Commons.Color.accent
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.resetAppearanceOverrides()
      }
    }
  }

  Text {
    width: parent.width
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    color: Commons.Color.muted
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    text: host.appearanceMode === "grey"
      ? "Ignored while White / grey is selected — saved picks return with another palette."
      : "Click a swatch to pick a custom colour; an empty swatch follows the base palette. The hex shows the colour in use."
  }

  Repeater {
    model: AT.ROLE_GROUPS

    delegate: Column {
      required property var modelData
      required property int index
      width: parent.width
      spacing: Style.space(1)

      Item {
        visible: index > 0
        width: parent.width
        height: index > 0 ? Style.space(14) : 0
        Rectangle {
          y: Style.space(7)
          width: parent.width - Style.space(10)
          height: Style.space(2)
          anchors.horizontalCenter: parent.horizontalCenter
          color: Commons.Color.muted
          opacity: 0.4
        }
      }
      Row {
        width: parent.width
        height: Style.space(16)

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: modelData.name.toUpperCase()
          color: Commons.Color.muted
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
      }
      Grid {
        width: parent.width
        columns: 2
        columnSpacing: Style.space(16)
        rowSpacing: Style.space(2)

        Repeater {
          model: AT.rolesInGroup(modelData)

          delegate: Row {
            id: roleRow
            required property var modelData
            width: root.cellWidth
            height: Style.space(20)
            spacing: Style.space(6)
            opacity: host.appearanceMode === "grey" ? 0.5 : 1.0

            Text {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - rolePicker.width - roleHex.width - Style.space(12)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: modelData.label
              color: Commons.Color.foreground
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            RangeColorPicker {
              id: rolePicker
              anchors.verticalCenter: parent.verticalCenter
              value: host.appearanceOverrides[modelData.id] || ""
              onChanged: function(hex) { host.setAppearanceColor(modelData.id, hex) }
            }
            Text {
              id: roleHex
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(52)
              textFormat: Text.PlainText
              text: root.effectiveHex(modelData.id)
              color: Commons.Color.muted
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }
        }
      }
    }
  }

  // ---- per-sensor colours --------------------------------------------------
  Item {
    width: parent.width
    height: Style.space(18)

    Text {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "SENSOR COLOURS"
      color: Commons.Color.accent
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
    }
    Text {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      visible: root.countKeys(host.sensorColors) > 0
      textFormat: Text.PlainText
      text: "Reset sensor colours"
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

  Text {
    width: parent.width
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    color: Commons.Color.muted
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    text: host.appearanceMode === "grey"
      ? "Ignored while White / grey is selected — saved picks return with another palette."
      : "Click a swatch to override a sensor's line and value colour; an empty swatch uses its default colour."
  }

  Repeater {
    model: root.sensorGroups

    delegate: Column {
      required property var modelData
      required property int index
      width: parent.width
      spacing: Style.space(1)

      Item {
        visible: index > 0
        width: parent.width
        height: index > 0 ? Style.space(14) : 0
        Rectangle {
          y: Style.space(7)
          width: parent.width - Style.space(10)
          height: Style.space(2)
          anchors.horizontalCenter: parent.horizontalCenter
          color: Commons.Color.muted
          opacity: 0.4
        }
      }
      Row {
        width: parent.width
        height: Style.space(16)

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: modelData.title
          color: Commons.Color.muted
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
      }
      Grid {
        width: parent.width
        columns: 2
        columnSpacing: Style.space(16)
        rowSpacing: Style.space(2)

        Repeater {
          model: modelData.sensors

          delegate: Row {
            id: sensorRow
            required property var modelData
            width: root.cellWidth
            height: Style.space(20)
            spacing: Style.space(6)
            opacity: host.appearanceMode === "grey" ? 0.5 : 1.0

            Text {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - sensorPicker.width - Style.space(6)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: modelData.name || modelData.short
              color: Commons.Color.foreground
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            RangeColorPicker {
              id: sensorPicker
              anchors.verticalCenter: parent.verticalCenter
              value: host.sensorColors[modelData.key] || ""
              onChanged: function(hex) { host.setSensorColor(modelData.key, hex) }
            }
          }
        }
      }
    }
  }
}
