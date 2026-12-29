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
// single COLOURS list grouped by dashboard area (every role in AT.ROLES
// appears once, in the group named by its `section`).
// Wiring: docs/IMPROVEMENTS.md C8.
//
// Panel-side API this tab expects:
//   host.appearanceMode          string  "plugin" | "omarchy" | "grey"
//                                (all base palettes are chosen from the Theme
//                                 dropdown; "plugin" and "grey" are base palettes)
//   host.setAppearanceMode(m)    persists { appearanceMode: m }
//   host.appearanceOverrides     object  role -> "#hex" (copyObj of the
//                                setting, so reactive)
//   host.setAppearanceColor(role, hex)   persists the override ("" clears)
//   host.resetAppearanceOverrides()      clears every override
//   host.appearanceTheme         string  "": follow OS; name: pinned theme
//   host.setAppearanceTheme(t)   persists { appearanceTheme: t, appearanceMode: "omarchy" }
//   host.omarchyThemes           installed theme folder names (dropdown)
//   host.omarchyThemeColors      object|null  parsed theme colors.toml
//   host.sectionTitle(name)      dashboard section title (renames applied)
Column {
  id: root

  property var host: null

  width: parent ? parent.width : 0
  spacing: Style.space(4)

  readonly property string pluginValue: "__plugin__"
  readonly property string followValue: "__follow__"
  readonly property string greyValue: "__grey__"
  readonly property real cellWidth: (width - Style.space(16)) / 2
  // The dropdown's current entry: mode sentinels first, else the theme name
  // ("" = follow OS). Individual colours on top swap the entry's label to
  // "Custom" (see the options builder below).
  readonly property string themeDisplayValue: {
    if (host.customThemes[host.appearanceTheme]) return host.appearanceTheme
    return host.appearanceMode === "plugin" ? root.pluginValue
      : (host.appearanceMode === "grey" ? root.greyValue
         : (host.appearanceTheme === "" ? root.followValue : host.appearanceTheme))
  }
  // "Save as theme…" reveals the name field (2026-12-29).
  property bool savingTheme: false

  // Resolved base colour per role for the selected palette (before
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
    var single = host.appearanceSingle !== "" && !AT.SINGLE_SKIP[id]
    return host.appearanceOverrides[id]
      || (single ? host.appearanceSingle : root.basePalette[id])
  }
  function countKeys(obj) {
    return obj ? Object.keys(obj).length : 0
  }

  // One COLOURS list grouped by dashboard area: roles assigned to the
  // section via AT.ROLES[].section, in a stable display order.
  readonly property var colourGroups: root.buildColourGroups()
  function buildColourGroups() {
    var order = ["CPU", "RAM", "GPU", "VRAM", "Extra Sensors", "WiFi",
                 "Disks", "AI", "Processes", "Shared", "Chrome"]
    var out = []
    for (var oi = 0; oi < order.length; oi++) {
      var name = order[oi]
      var roles = []
      for (var r = 0; r < AT.ROLES.length; r++)
        if (AT.ROLES[r].section === name) roles.push(AT.ROLES[r])
      if (!roles.length) continue
      out.push({
        name: name,
        title: name === "Shared" ? "SHARED" : host.sectionTitle(name),
        roles: roles
      })
    }
    return out
  }

  // ---- base palette --------------------------------------------------------
  Text {
    textFormat: Text.PlainText
    text: "BASE PALETTE"
    color: host.uiAccent
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
  }

  // All base palettes live in this one dropdown: plugin default, follow or
  // pin an Omarchy theme, or the white/grey monochrome base. Non-empty
  // sentinels keep FlatDropdown's trigger out of the muted placeholder state.
  FlatDropdown {
    width: Style.space(260)
    foreground: host.uiForeground
    muted: host.uiMuted
    background: host.uiBackground
    popupBorder: host.uiBorder
    accent: host.uiAccent
    value: root.themeDisplayValue
    options: {
      var out = [
        { value: root.pluginValue, label: "Plugin default (Tokyo Night)" },
        { value: root.followValue, label: "Follow current OS theme" },
        { value: root.greyValue, label: "White / grey (monochrome)" }
      ]
      var names = host.omarchyThemes || []
      for (var i = 0; i < names.length; i++)
        out.push({ value: names[i], label: AT.themeLabel(names[i]) })
      var customs = Object.keys(host.customThemes)
      for (var c = 0; c < customs.length; c++)
        out.push({ value: customs[c], label: customs[c] })
      if (host.colorsModified) {
        // Individual colours on top of the theme: show "Custom" for the
        // currently selected entry instead of its name.
        var dv = root.themeDisplayValue
        var found = false
        for (var j = 0; j < out.length; j++) {
          if (out[j].value === dv) { out[j] = { value: dv, label: "Custom" }; found = true; break }
        }
        if (!found) out.push({ value: dv, label: "Custom" })
      }
      return out
    }
    onChanged: function(v) {
      if (v === root.themeDisplayValue) return   // re-pick of the current entry: no-op
      if (v === root.pluginValue) host.setAppearanceMode("plugin")
      else if (v === root.greyValue) host.setAppearanceMode("grey")
      else host.setAppearanceTheme(v === root.followValue ? "" : v)
    }
  }

  Text {
    width: parent.width
    visible: host.appearanceMode === "omarchy"
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    color: host.omarchyThemeColors ? host.uiMuted : host.uiAccent
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    text: host.omarchyThemeColors
      ? (host.colorsModified
         ? "Custom colours on top of "
           + (host.appearanceMode === "plugin" ? "the plugin default"
              : (host.appearanceMode === "grey" ? "the white/grey base"
                 : (host.effectiveThemeName === "" ? "the OS theme"
                    : "\"" + AT.themeLabel(host.appearanceTheme) + "\"")))
           + " — save them via \"Save as theme\"."
         : (host.appearanceTheme === "" ? "Following the active OS theme."
            : "Pinned to \"" + AT.themeLabel(host.appearanceTheme) + "\"."))
      : "Theme colours not loaded yet — they appear after the next sample."
  }

  // One-colour mode: a single swatch paints every element the same colour;
  // clear the swatch to return to the per-role colours below.
  Row {
    width: parent.width
    spacing: Style.space(8)
    RangeColorPicker {
      id: singleSwatch
      anchors.verticalCenter: parent.verticalCenter
      value: host.appearanceSingle || ""
      defaultValue: ""
      foreground: host.uiForeground
      muted: host.uiMuted
      background: host.uiBackground
      popupBorder: host.uiBorder
      accent: host.uiAccent
      onChanged: function(hex) { host.setAppearanceSingle(hex) }
    }
    Text {
      id: oneColourTitle
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "One colour for everything"
      color: host.uiForeground
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: true
    }
    Text {
      textFormat: Text.PlainText
      elide: Text.ElideRight
      width: parent.width - singleSwatch.width
        - oneColourTitle.width - 2 * parent.spacing
      anchors.verticalCenter: parent.verticalCenter
      text: host.appearanceSingle !== "" ? "(not backgrounds; picks win)" : "(empty = base palette)"
      color: host.uiMuted
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
  }

  // ---- colours list --------------------------------------------------------
  Item {
    width: parent.width
    height: Style.space(18)

    Text {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "COLOURS"
      color: host.uiAccent
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
    }
    Text {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      visible: root.countKeys(host.appearanceOverrides) > 0
      textFormat: Text.PlainText
      text: "Reset colours"
      color: host.uiAccent
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.resetAppearanceOverrides()
      }
    }
  }

  // Save the current individual colours as a named theme (re-saving an
  // existing name overwrites it). Shown while custom colours exist.
  Row {
    width: parent.width
    spacing: Style.space(8)
    visible: host.colorsModified || root.savingTheme
    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: !root.savingTheme
      textFormat: Text.PlainText
      text: "Save as theme…"
      color: host.uiAccent
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.savingTheme = true
      }
    }
    TextField {
      id: themeNameField
      anchors.verticalCenter: parent.verticalCenter
      visible: root.savingTheme
      width: Style.space(180)
      verticalPadding: Style.space(1)
      foreground: host.uiForeground
      accent: host.uiAccent
      text: ""
      onEditingFinished: {
        if (text.trim() !== "") {
          host.saveCustomTheme(text)
          root.savingTheme = false
        }
      }
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.savingTheme
      textFormat: Text.PlainText
      text: "Save"
      color: host.uiAccent
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          if (themeNameField.text.trim() !== "") {
            host.saveCustomTheme(themeNameField.text)
            root.savingTheme = false
          }
        }
      }
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.savingTheme
      textFormat: Text.PlainText
      text: "Cancel"
      color: host.uiMuted
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.savingTheme = false
      }
    }
  }

  Text {
    width: parent.width
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    color: host.uiMuted
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    text: "Empty swatch = base palette · hex shows the colour in use."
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
        height: index > 0 ? Style.space(10) : 0
        Rectangle {
          y: Style.space(5)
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

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: modelData.title
          color: host.uiMuted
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
          model: modelData.roles

          delegate: Row {
            required property var modelData
            width: root.cellWidth
            height: Style.space(18)
            spacing: Style.space(6)

            Text {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - roleSwatch.width - roleHex.width - Style.space(12)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: modelData.label
              color: host.uiForeground
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            RangeColorPicker {
              id: roleSwatch
              anchors.verticalCenter: parent.verticalCenter
              value: host.appearanceOverrides[modelData.id] || ""
              // Seed/shown colour: the colour in use — the one-colour
              // swatch's colour when it is set, else the base palette.
              defaultValue: root.effectiveHex(modelData.id)
              foreground: host.uiForeground
              muted: host.uiMuted
              background: host.uiBackground
              popupBorder: host.uiBorder
              accent: host.uiAccent
              onChanged: function(hex) { host.setAppearanceColor(modelData.id, hex) }
            }
            Text {
              id: roleHex
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(52)
              textFormat: Text.PlainText
              text: root.effectiveHex(modelData.id)
              color: host.uiMuted
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }
        }
      }
    }
  }
}
