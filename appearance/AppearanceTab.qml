import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import ".."
import "AppearanceTheme.js" as AT

// Appearance tab content for the settings popup (host = Panel.qml root).
// Same layout language as the other settings tabs: one description line,
// ALL-CAPS accent section headings, muted bold group headers, tight rules
// between groups and two-column lists. Two sections: BASE PALETTE, then a
// single COLOURS section grouped by dashboard area where each group lists
// its part colours first and its per-sensor overrides after (sensor swatches
// win over part colours). Wiring: docs/IMPROVEMENTS.md C8.
//
// Panel-side API this tab expects:
//   host.appearanceMode          string  "plugin" | "omarchy" | "grey"
//   host.setAppearanceMode(m)    persists { appearanceMode: m }
//   host.appearanceOverrides     object  role -> "#hex" (copyObj of the
//                                setting, so reactive)
//   host.setAppearanceColor(role, hex)   persists the override ("" clears)
//   host.appearanceTheme         string  "": follow OS; name: pinned theme
//   host.setAppearanceTheme(t)   persists { appearanceTheme: t, appearanceMode: "omarchy" }
//   host.omarchyThemes           installed theme folder names (dropdown)
//   host.omarchyThemeColors      object|null  parsed theme colors.toml
//   host.rangesGroups            Ranges-tab sensor groups (same sections)
//   host.rangesSensors           every bound sensor row (fallback group)
//   host.sectionTitle(name)      dashboard section title (renames applied)
//   host.sensorColors / setSensorColor / resetAllAppearanceColors (existing)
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

  // One COLOURS list grouped by dashboard area: roles assigned to the
  // section (AT.ROLES[].section) plus the bound sensors from the same
  // Ranges-tab section; bar-only sensors get a final OTHER group.
  readonly property var colourGroups: root.buildColourGroups()
  function buildColourGroups() {
    var order = ["CPU", "RAM", "GPU", "VRAM", "Extra Sensors", "WiFi",
                 "Disks", "AI", "Shared"]
    var rg = host.rangesGroups || []
    var groupSensors = ({})
    var seen = ({})
    for (var i = 0; i < rg.length; i++) {
      var list = rg[i].sensors || []
      groupSensors[rg[i].name] = list
      for (var j = 0; j < list.length; j++) seen[list[j].key] = true
    }
    var extra = []
    var rs = host.rangesSensors || []
    for (var k = 0; k < rs.length; k++) {
      if (seen[rs[k].key]) continue
      seen[rs[k].key] = true
      extra.push(rs[k])
    }
    var out = []
    var used = ({})
    for (var oi = 0; oi < order.length; oi++) {
      var name = order[oi]
      used[name] = true
      var roles = []
      for (var r = 0; r < AT.ROLES.length; r++)
        if (AT.ROLES[r].section === name) roles.push(AT.ROLES[r])
      var sensors = groupSensors[name] || []
      if (!roles.length && !sensors.length) continue
      out.push({
        name: name,
        title: name === "Shared" ? "SHARED" : host.sectionTitle(name),
        roles: roles,
        sensors: sensors
      })
    }
    // Any sensor section not in the dashboard order above.
    for (var gi = 0; gi < rg.length; gi++) {
      if (used[rg[gi].name]) continue
      used[rg[gi].name] = true
      var s2 = groupSensors[rg[gi].name] || []
      if (!s2.length) continue
      out.push({ name: rg[gi].name, title: host.sectionTitle(rg[gi].name), roles: [], sensors: s2 })
    }
    if (extra.length)
      out.push({ name: "Other", title: "OTHER", roles: [], sensors: extra })
    return out
  }

  // ---- intro ---------------------------------------------------------------
  Text {
    width: parent.width
    topPadding: Style.space(10)
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    text: "Choose how the dashboard and bar are coloured — pick a base palette, then override individual colours if needed."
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

  // ---- combined colours list ----------------------------------------------
  Item {
    width: parent.width
    height: Style.space(18)

    Text {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "COLOURS"
      color: Commons.Color.accent
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
    }
    Text {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      visible: root.countKeys(host.appearanceOverrides) > 0
        || root.countKeys(host.sensorColors) > 0
      textFormat: Text.PlainText
      text: "Reset all colours"
      color: Commons.Color.accent
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.resetAllAppearanceColors()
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
      : "Click a swatch to pick a custom colour; an empty swatch follows the base palette. Each group lists part colours first, then per-sensor overrides — a sensor swatch wins over the part colour when both are set."
  }

  Repeater {
    model: root.colourGroups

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

      // Part colours (global roles).
      Grid {
        visible: modelData.roles.length > 0
        width: parent.width
        columns: 2
        columnSpacing: Style.space(16)
        rowSpacing: Style.space(2)

        Repeater {
          model: modelData.roles

          delegate: Row {
            required property var modelData
            width: root.cellWidth
            height: Style.space(20)
            spacing: Style.space(6)
            opacity: host.appearanceMode === "grey" ? 0.5 : 1.0

            Text {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - roleSwatch.width - roleHex.width - Style.space(12)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: modelData.label
              color: Commons.Color.foreground
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            RangeColorPicker {
              id: roleSwatch
              anchors.verticalCenter: parent.verticalCenter
              value: host.appearanceOverrides[modelData.id] || ""
              defaultValue: root.basePalette[modelData.id] || ""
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

      // Per-sensor overrides from the same dashboard section.
      Text {
        visible: modelData.roles.length > 0 && modelData.sensors.length > 0
        topPadding: Style.space(2)
        textFormat: Text.PlainText
        text: "Per-sensor overrides"
        color: Commons.Color.muted
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Grid {
        visible: modelData.sensors.length > 0
        width: parent.width
        columns: 2
        columnSpacing: Style.space(16)
        rowSpacing: Style.space(2)

        Repeater {
          model: modelData.sensors

          delegate: Row {
            required property var modelData
            width: root.cellWidth
            height: Style.space(20)
            spacing: Style.space(6)
            opacity: host.appearanceMode === "grey" ? 0.5 : 1.0

            Text {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - sensorSwatch.width - sensorHex.width - Style.space(12)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: modelData.name || modelData.short
              color: Commons.Color.foreground
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            RangeColorPicker {
              id: sensorSwatch
              anchors.verticalCenter: parent.verticalCenter
              value: host.sensorColors[modelData.key] || ""
              defaultValue: host.sensorBaseColor(modelData.key)
              onChanged: function(hex) { host.setSensorColor(modelData.key, hex) }
            }
            // Same 52px hex slot as part rows so swatches in a group line up;
            // shows the chosen hex only when the sensor is overridden.
            Text {
              id: sensorHex
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(52)
              textFormat: Text.PlainText
              text: host.sensorColors[modelData.key] || ""
              color: Commons.Color.muted
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }
        }
      }
    }
  }
}
