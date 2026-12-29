import QtQuick
import QtQuick.Controls
import QtQuick.Window
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Full-spectrum colour picker used in the Appearance tab. The trigger is a
// 16x16 swatch showing the colour in use: the override when set, else the
// base colour from `defaultValue` (accent border marks an override). The popup offers a hue slider + a saturation/value square (any
// colour, live preview), the 12-colour palette grid as quick presets, a
// Default (clear) swatch, and a hex field for exact values. Emits
// changed(hex) — "" means "back to default"; the host's
// setAppearanceColor(role, "") already deletes the override. Wiring:
//
//   RangeColorPicker {
//     value: host.appearanceOverrides[role.id] || ""
//     defaultValue: basePalette[role.id] || ""
//     onChanged: function(hex) { host.setAppearanceColor(role.id, hex) }
//   }
//
// The component never assigns its own `value` (no binding destruction —
// CODE-REVIEW R8-19), it only emits. Picked colours commit on mouse
// release / Return, never per mouse-move, so dragging doesn't spam
// persistSettings.
Item {
  id: root

  // Current override colour as "#rrggbb", or "" for the default colour.
  property string value: ""
  // Base colour shown in the swatch (and used to seed the popup) when
  // `value` is empty — the palette/theme colour for this row.
  property string defaultValue: ""
  readonly property string shownColor: root.value !== "" ? root.value : root.defaultValue
  // Quick presets shown above the spectrum.
  property var palette: ["#7aa2f7", "#9ece6a", "#e0af68", "#bb9af7", "#7dcfff",
                         "#f7768e", "#ff9e64", "#2ac3de", "#c0caf5", "#9aa5ce",
                         "#565f89", "#e5c07b"]
  property color foreground: Commons.Color.foreground
  property color muted: Commons.Color.muted
  property color background: Commons.Color.popups.background
  property color popupBorder: Commons.Color.popups.border
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  property int swatchSize: Style.space(16)
  property int popupSwatchSize: Style.space(18)
  // Spectrum area size (the popup width adapts around it).
  property int spectrumWidth: Style.space(176)
  property int spectrumHeight: Style.space(110)

  readonly property bool popupOpen: popup.opened
  function open() { popup.open() }
  function close() { popup.close() }
  function toggle() { popup.opened ? popup.close() : popup.open() }

  signal changed(string hex)

  // Internal HSV state (0-360, 0-1, 0-1). Seeded from `value` when the
  // popup opens; kept across picks within one popup session.
  property real hue: 210
  property real sat: 0.65
  property real val: 0.9

  implicitWidth: swatchSize
  implicitHeight: swatchSize

  // ---- colour math ------------------------------------------------------
  function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v) }

  function hsvToHex(h, s, v) {
    var c = v * s
    var hp = ((h % 360) + 360) % 360 / 60
    var x = c * (1 - Math.abs(hp % 2 - 1))
    var m = v - c
    var r = 0, g = 0, b = 0
    if (hp < 1) { r = c; g = x } else if (hp < 2) { r = x; g = c }
    else if (hp < 3) { g = c; b = x } else if (hp < 4) { g = x; b = c }
    else if (hp < 5) { r = x; b = c } else { r = c; b = x }
    function ch(t) {
      var n = Math.round((t + m) * 255)
      var hx = clamp(n, 0, 255).toString(16)
      return hx.length < 2 ? "0" + hx : hx
    }
    return "#" + ch(r) + ch(g) + ch(b)
  }

  function hexToHsv(hex) {
    var s = String(hex || "").replace("#", "")
    if (s.length === 3) s = s[0] + s[0] + s[1] + s[1] + s[2] + s[2]
    if (s.length !== 6) return null
    var r = parseInt(s.slice(0, 2), 16) / 255
    var g = parseInt(s.slice(2, 4), 16) / 255
    var b = parseInt(s.slice(4, 6), 16) / 255
    var mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = mx - mn
    var h = 0
    if (d > 0) {
      if (mx === r) h = 60 * (((g - b) / d) % 6)
      else if (mx === g) h = 60 * ((b - r) / d + 2)
      else h = 60 * ((r - g) / d + 4)
    }
    if (h < 0) h += 360
    return { h: h, s: mx === 0 ? 0 : d / mx, v: mx }
  }

  function currentHex() { return hsvToHex(hue, sat, val) }

  function seedFromValue() {
    var hsv = hexToHsv(value !== "" ? value : defaultValue)
    if (hsv) { hue = hsv.h; sat = hsv.s; val = hsv.v }
  }

  function commit() { root.changed(currentHex()) }

  // ---- trigger ----------------------------------------------------------
  Rectangle {
    id: trigger
    anchors.fill: parent
    radius: Style.space(3)
    color: root.shownColor !== "" ? root.shownColor : "transparent"
    border.width: 1
    border.color: root.popupOpen || root.value !== ""
      ? root.accent : root.muted

    Rectangle {
      visible: root.shownColor === ""
      width: Math.SQRT2 * (parent.width - 4)
      height: 1.5
      anchors.centerIn: parent
      rotation: 45
      color: root.muted
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: root.toggle()
    }
  }

  // ---- popup ------------------------------------------------------------
  // Positioning: below the trigger by default, but flipped above it (and
  // clamped horizontally) whenever it would run off the settings window —
  // pickers in the tab's bottom rows would otherwise open half off-screen.
  function positionPopup() {
    var win = root.Window ? root.Window.window : null
    var scene = root.mapToItem(null, 0, 0)
    var winW = win ? win.width : 100000
    var winH = win ? win.height : 100000
    // A window narrower than the popup would clip both ends once the x
    // clamp runs (review2 A3): shrink the popup to fit; its contents
    // (contentItem/svArea/hueBar/Flow) are width-bound to the popup, so
    // they follow. Recomputed from spectrumWidth on every open, so
    // widening the window restores the full size next time.
    var fullW = root.spectrumWidth + 2 * popup.padding
    popup.width = Math.min(fullW, Math.max(winW, 60))
    var h = popup.implicitHeight + 2 * popup.padding
      + trigger.height + Style.spacing.xxs
    popup.y = (scene.y + h > winH)
      ? -(popup.implicitHeight + 2 * popup.padding + Style.spacing.xxs)
      : trigger.height + Style.spacing.xxs
    var maxX = winW - popup.width - scene.x
    var minX = -scene.x
    popup.x = Math.max(minX, Math.min(0, maxX))
  }

  Popup {
    id: popup
    x: 0
    y: trigger.height + Style.spacing.xxs
    closePolicy: Popup.CloseOnPressOutsideParent | Popup.CloseOnEscape
    width: root.spectrumWidth + 2 * Style.space(8)
    padding: Style.space(8)
    focus: true

    onAboutToShow: root.positionPopup()
    onOpened: root.seedFromValue()

    background: Rectangle {
      color: root.background
      border.width: 1
      border.color: root.popupBorder
      radius: Style.cornerRadius
    }

    contentItem: Column {
      width: popup.width - 2 * popup.padding
      spacing: Style.space(6)

      // Live preview swatch + hex readout of the internal state.
      Row {
        width: parent.width
        spacing: Style.space(6)

        Rectangle {
          width: root.popupSwatchSize
          height: root.popupSwatchSize
          radius: Style.space(3)
          color: root.currentHex()
          border.width: 1
          border.color: root.foreground
        }

        Column {
          width: parent.width - root.popupSwatchSize - parent.spacing
          anchors.verticalCenter: parent.verticalCenter
          spacing: 1

          Text {
            text: "Pick a colour"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }
          Text {
            width: parent.width
            text: root.currentHex()
            color: root.muted
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }
      }

      // Saturation / value square at the current hue.
      Item {
        id: svArea
        width: parent.width
        height: root.spectrumHeight

        Canvas {
          id: svCanvas
          anchors.fill: parent
          property real hue: root.hue
          onHueChanged: requestPaint()
          onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var hueGrad = ctx.createLinearGradient(0, 0, width, 0)
            hueGrad.addColorStop(0, "#ffffff")
            hueGrad.addColorStop(1, root.hsvToHex(root.hue, 1, 1))
            ctx.fillStyle = hueGrad
            ctx.fillRect(0, 0, width, height)
            var darkGrad = ctx.createLinearGradient(0, 0, 0, height)
            darkGrad.addColorStop(0, "rgba(0,0,0,0)")
            darkGrad.addColorStop(1, "rgba(0,0,0,1)")
            ctx.fillStyle = darkGrad
            ctx.fillRect(0, 0, width, height)
          }
        }

        Rectangle {
          // Cursor: ring at the current (s, 1-v) position.
          x: root.sat * (parent.width - 10)
          y: (1 - root.val) * (parent.height - 10)
          width: 10
          height: 10
          radius: 5
          color: "transparent"
          border.width: 2
          border.color: "#ffffff"
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.CrossCursor
          onPressed: function(mouse) { setSv(mouse.x, mouse.y) }
          onPositionChanged: function(mouse) { if (pressed) setSv(mouse.x, mouse.y) }
          onReleased: root.commit()
          function setSv(mx, my) {
            root.sat = root.clamp(mx / parent.width, 0, 1)
            root.val = root.clamp(1 - my / parent.height, 0, 1)
          }
        }
      }

      // Hue slider: full rainbow.
      Rectangle {
        id: hueBar
        width: parent.width
        height: Style.space(12)
        radius: Style.space(2)
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0.0; color: "#ff0000" }
          GradientStop { position: 0.17; color: "#ffff00" }
          GradientStop { position: 0.33; color: "#00ff00" }
          GradientStop { position: 0.5; color: "#00ffff" }
          GradientStop { position: 0.67; color: "#0000ff" }
          GradientStop { position: 0.83; color: "#ff00ff" }
          GradientStop { position: 1.0; color: "#ff0000" }
        }

        Rectangle {
          x: (root.hue / 360) * (hueBar.width - 4)
          width: 4
          height: parent.height
          radius: 2
          color: root.foreground
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onPressed: function(mouse) { setHue(mouse.x) }
          onPositionChanged: function(mouse) { if (pressed) setHue(mouse.x) }
          onReleased: root.commit()
          function setHue(mx) {
            root.hue = root.clamp(mx / hueBar.width, 0, 1) * 360
          }
        }
      }

      // Quick presets + Default (wraps inside the popup width).
      Flow {
        width: parent.width
        spacing: Style.space(4)

        Rectangle {
          width: root.popupSwatchSize
          height: root.popupSwatchSize
          radius: Style.space(3)
          color: "transparent"
          border.width: root.value === "" ? 2 : 1.5
          border.color: root.value === "" ? root.accent : root.muted

          Rectangle {
            width: Math.SQRT2 * (parent.width - 6)
            height: 1.5
            anchors.centerIn: parent
            rotation: 45
            color: root.muted
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: { root.changed(""); popup.close() }
          }
        }

        Repeater {
          model: root.palette

          delegate: Rectangle {
            required property string modelData
            property string hex: modelData
            width: root.popupSwatchSize
            height: root.popupSwatchSize
            radius: Style.space(3)
            color: hex
            border.width: root.value.toLowerCase() === hex.toLowerCase() ? 2 : 0
            border.color: root.foreground

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                var hsv = root.hexToHsv(hex)
                if (hsv) { root.hue = hsv.h; root.sat = hsv.s; root.val = hsv.v }
                root.changed(hex)
                popup.close()
              }
            }
          }
        }
      }

      // Separator + exact hex field.
      Rectangle {
        width: parent.width
        height: 1
        color: root.popupBorder
        opacity: 0.5
      }

      Row {
        width: parent.width
        spacing: Style.space(4)

        TextField {
          id: hexField
          width: parent.width - applyButton.width - parent.spacing
          height: Style.space(22)
          // Match the plugin's other compact fields: the default 7px
          // vertical padding inside a 22px box clipped the hex text.
          verticalPadding: Style.space(1)
          anchors.verticalCenter: parent.verticalCenter
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          foreground: root.foreground
          accent: root.accent
          color: root.foreground
          placeholderText: "#rrggbb"
          text: root.value
          selectByMouse: true
          onEditingFinished: if (root.validHex(text) && text.toLowerCase() !== root.value.toLowerCase()) root.commitHex(text)
          onAccepted: if (root.validHex(text)) { root.commitHex(text); popup.close() }
          Keys.onEscapePressed: popup.close()
        }

        // Text-styled apply button (the shell's qs.Ui.Button has no `font`
        // property, and Controls.Button is not used elsewhere in the plugin).
        Text {
          id: applyButton
          width: Style.space(34)
          horizontalAlignment: Text.AlignHCenter
          anchors.verticalCenter: parent.verticalCenter
          text: "Apply"
          textFormat: Text.PlainText
          color: root.validHex(hexField.text) ? root.foreground : root.muted
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: root.validHex(hexField.text)

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            enabled: root.validHex(hexField.text)
            onClicked: { root.commitHex(hexField.text); popup.close() }
          }
        }
      }
    }
  }

  function commitHex(hex) {
    var hsv = root.hexToHsv(hex)
    if (hsv) { root.hue = hsv.h; root.sat = hsv.s; root.val = hsv.v }
    root.changed(root.hsvToHex(hue, sat, val))
  }

  function validHex(s) {
    return /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.test(String(s || "").trim())
  }
}
