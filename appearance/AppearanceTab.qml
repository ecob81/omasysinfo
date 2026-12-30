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
  // The theme dropdown's current entry: a selected custom theme always reads
  // "Custom"; otherwise mode sentinels first, else the theme name ("" =
  // follow OS). (Its name lives in the My Themes dropdown.)
  readonly property string themeDisplayValue: {
    if (host.customThemes[host.appearanceTheme]) return "Custom"
    var mode = host.appearanceMode
    var theme = host.appearanceTheme
    return mode === "plugin" ? root.pluginValue
      : (mode === "grey" ? root.greyValue
         : (theme === "" ? root.followValue : theme))
  }
  // MY THEMES: the save row is always visible. Saving over an existing
  // custom theme asks first; built-in theme names are refused.
  property string saveError: ""
  property string confirmOverwrite: ""   // custom theme name pending overwrite confirm
  property string renamingTheme: ""      // custom theme name being renamed
  property string renameText: ""
  property string renameError: ""
  property string confirmDelete: ""      // custom theme name pending delete confirm
  // The custom theme selected in the My Themes dropdown ("" = none): rename
  // and delete act on it, so no per-theme list is needed.
  readonly property string selectedCustom:
    host.customThemes[host.appearanceTheme] ? host.appearanceTheme : ""
  readonly property bool renamingSelected:
    root.renamingTheme !== "" && root.renamingTheme === root.selectedCustom

  // Save-stage validation: empty / built-in names refused, existing custom
  // names go to the overwrite confirmation instead of saving directly.
  function trySaveTheme(name) {
    var n = String(name || "").trim()
    root.saveError = ""
    if (n === "") { root.saveError = "Enter a theme name."; return }
    if (host.isBuiltInThemeName(n)) {
      root.saveError = "\"" + n + "\" is a built-in theme — pick another name."
      return
    }
    if (host.customThemes[n]) { root.confirmOverwrite = n; return }
    host.saveCustomTheme(n)
    themeNameField.text = ""
  }
  function commitRename(fieldText) {
    if (host.renameCustomTheme(root.renamingTheme, fieldText)) {
      root.renamingTheme = ""
      root.renameError = ""
    } else {
      root.renameError = "Name empty, taken by another theme, or built-in."
    }
  }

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

  Item { width: parent.width; height: Style.space(8) }

  // ---- base palette + my themes -------------------------------------------
  // Two labelled dropdowns side by side: the base palette (plugin default,
  // follow or pin an Omarchy theme, white/grey monochrome — non-empty
  // sentinels keep the trigger out of the muted placeholder state) and the
  // saved custom themes (selecting one applies its base + colours).
  Row {
    width: parent.width
    spacing: Style.space(8)

    Column {
      width: Style.space(260)
      spacing: Style.space(4)
      Text {
        textFormat: Text.PlainText
        text: "BASE PALETTE"
        color: host.uiAccentSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.subtitle
        font.bold: true
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "The plugin's colour scheme: its default palette, follow the OS theme, a white/grey monochrome base, or any installed Omarchy theme."
        }
      }
      FlatDropdown {
        width: parent.width
        foreground: host.uiForegroundSafe
        muted: host.uiMutedSafe
        background: host.uiBackground
        popupBorder: host.uiBorderSafe
        accent: host.uiAccentSafe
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
    }

    Column {
      width: parent.width - Style.space(260) - Style.space(8)
      spacing: Style.space(4)
      Text {
        textFormat: Text.PlainText
        text: "MY THEMES"
        color: host.uiAccentSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.subtitle
        font.bold: true
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "Your saved custom themes. Selecting one applies its base palette and colours."
        }
      }
      FlatDropdown {
        width: parent.width
        foreground: host.uiForegroundSafe
        muted: host.uiMutedSafe
        background: host.uiBackground
        popupBorder: host.uiBorderSafe
        accent: host.uiAccentSafe
        placeholderText: "No saved themes"
        value: host.customThemes[host.appearanceTheme] ? host.appearanceTheme : ""
        options: Object.keys(host.customThemes)
        onChanged: function(v) {
          if (v === "" || v === host.appearanceTheme) return
          host.setAppearanceTheme(v)
        }
      }
    }
  }

  Text {
    width: parent.width
    visible: host.appearanceMode === "omarchy"
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    color: host.omarchyThemeColors ? host.uiMutedSafe : host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    text: host.omarchyThemeColors
      ? (host.colorsModified
         ? "Custom colours on top of "
           + (host.appearanceMode === "plugin" ? "the plugin default"
              : (host.appearanceMode === "grey" ? "the white/grey base"
                 : (host.effectiveThemeName === "" ? "the OS theme"
                    : "\"" + AT.themeLabel(host.appearanceTheme) + "\"")))
           + " — save them under MY THEMES."
         : (host.appearanceTheme === "" ? "Following the active OS theme."
            : "Pinned to \"" + AT.themeLabel(host.appearanceTheme) + "\"."))
      : "Theme colours not loaded yet — they appear after the next sample."
  }

  // ---- my themes ----------------------------------------------------------
  // Saved custom themes with rename/delete. Renaming edits the name in place;
  // deleting asks first and keeps the current colours as unsaved "Custom"
  // overrides when the deleted theme was the selected one.
  Column {
    width: parent.width
    spacing: Style.space(4)

    // Save + rename/delete in one row: save controls, then rename and delete
    // (acting on the selected theme) right after them. Saving over an
    // existing theme asks first; the overwrite stage replaces the row.
    Row {
      width: parent.width
      spacing: Style.space(8)
      visible: root.confirmOverwrite === ""

      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Save current colours as:"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      TextField {
        anchors.verticalCenter: parent.verticalCenter
        id: themeNameField
        width: Style.space(180)
        verticalPadding: Style.space(1)
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        text: ""
        onTextChanged: root.saveError = ""
        onEditingFinished: root.trySaveTheme(text)
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Save"
        color: host.uiAccentSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.trySaveTheme(themeNameField.text)
        }
      }

      Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: root.selectedCustom !== ""
        textFormat: Text.PlainText
        text: "Rename"
        color: host.uiAccentSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.renamingTheme = root.selectedCustom
            root.renameText = root.selectedCustom
            root.renameError = ""
          }
        }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: root.selectedCustom !== ""
        textFormat: Text.PlainText
        text: "Delete"
        color: host.uiAccentSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.confirmDelete = root.selectedCustom
        }
      }
      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        visible: root.selectedCustom !== ""
                 && root.countKeys(host.appearanceOverrides) > 0
        width: Style.space(2)
        height: Style.space(12)
        radius: Style.space(1)
        color: host.uiMutedSafe
        opacity: 0.5
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: root.countKeys(host.appearanceOverrides) > 0
        textFormat: Text.PlainText
        text: "Reset colours"
        // Deliberately NOT host.uiAccentSafe: the escape hatch must stay visible
        // even when the user's own Accent override makes it unreadable
        // (review2 A2). uiChrome.accent is the theme/default accent, immune
        // to appearanceOverrides.
        color: Qt.color(host.uiChrome.accent)
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: host.resetAppearanceOverrides()
        }
      }
    }
    // Rename stage (replaces the row while renaming the selected theme)
    Row {
      width: parent.width
      spacing: Style.space(8)
      visible: root.renamingSelected
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Rename to:"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      TextField {
        id: renameField
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(180)
        verticalPadding: Style.space(1)
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        text: root.renameText
        onTextChanged: root.renameError = ""
        onEditingFinished: root.renameText = text
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Save"
        color: host.uiAccentSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.commitRename(renameField.text)
        }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Cancel"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: { root.renamingTheme = ""; root.renameError = "" }
        }
      }
      Text {
        visible: root.renameError !== ""
        textFormat: Text.PlainText
        text: root.renameError
        color: host.palUrgent
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }
    // Overwrite confirmation (name already a custom theme)
    Row {
      width: parent.width
      spacing: Style.space(8)
      visible: root.confirmOverwrite !== ""
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Overwrite \"" + root.confirmOverwrite + "\"?"
        color: host.uiForegroundSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Overwrite"
        color: host.uiAccentSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            host.saveCustomTheme(root.confirmOverwrite)
            root.confirmOverwrite = ""
          }
        }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Cancel"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: { root.confirmOverwrite = ""; root.saveError = "" }
        }
      }
    }
    Text {
      width: parent.width
      visible: root.saveError !== ""
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: root.saveError
      color: host.palUrgent
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
    Text {
      width: parent.width
      visible: Object.keys(host.customThemes).length === 0
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: "No saved themes yet — save the current colours above, or tweak a colour and save it."
      color: host.uiMutedSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }

    Text {
      width: parent.width
      visible: Object.keys(host.customThemes).length > 0 && root.selectedCustom === ""
               && root.confirmDelete === ""
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: "Pick one of your themes in the dropdown above to rename or delete it."
      color: host.uiMutedSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }

    Row {
      width: parent.width
      spacing: Style.space(8)
      visible: root.confirmDelete !== ""
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Delete \"" + root.confirmDelete + "\"? Colours stay as Custom."
        color: host.uiForegroundSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Delete"
        color: host.palUrgent
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            host.deleteCustomTheme(root.confirmDelete)
            root.confirmDelete = ""
          }
        }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Cancel"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.confirmDelete = ""
        }
      }
    }
  }

  Item { width: parent.width; height: Style.space(8) }

  // ---- the colours list ---------------------------------------------
  Item {
    width: parent.width
    height: Style.space(18)

    Text {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "COLOURS"
      color: host.uiAccentSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
      HintArea {
        hintsEnabled: host.hintsEnabled
        hintText: "Pick a colour for each dashboard element. An empty swatch uses the base palette's colour; picking one overrides it for that element."
      }
    }
  }

  Item { width: parent.width; height: Style.space(6) }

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
      foreground: host.uiForegroundSafe
      muted: host.uiMutedSafe
      background: host.uiBackground
      popupBorder: host.uiBorderSafe
      accent: host.uiAccentSafe
      onChanged: function(hex) { host.setAppearanceSingle(hex) }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "One colour for everything"
      color: host.uiForegroundSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: true
      HintArea {
        hintsEnabled: host.hintsEnabled
        hintText: "Paint every element with this single colour. Clear the swatch to go back to the per-role colours below."
      }
    }
  }

  Item { width: parent.width; height: Style.space(6) }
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
          color: host.uiMutedSafe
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
          color: host.uiMutedSafe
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
              color: host.uiForegroundSafe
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
              foreground: host.uiForegroundSafe
              muted: host.uiMutedSafe
              background: host.uiBackground
              popupBorder: host.uiBorderSafe
              accent: host.uiAccentSafe
              onChanged: function(hex) { host.setAppearanceColor(modelData.id, hex) }
            }
            Text {
              id: roleHex
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(52)
              textFormat: Text.PlainText
              text: root.effectiveHex(modelData.id)
              color: host.uiMutedSafe
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }
        }
      }
    }
  }
}
