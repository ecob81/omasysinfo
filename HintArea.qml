import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Hover tooltip for a setting, gated by the settings popup's Hints toggle.
// Drop it inside the setting's label Text; it fills the label and shows a
// themed tooltip on hover. Pass the tab's `host` (Panel.qml root) as `hostRoot`
// — it supplies the gate (host.hintsEnabled) and the plugin's chrome colours,
// so the tooltip matches the settings popup instead of the shell's default
// tooltip theme. Falls back to the shell tooltip colours when hostRoot is null.
// NB: the property is deliberately NOT named `host` — a call site `host: host`
// would bind the name to this very property (null) instead of the tab's host.
MouseArea {
  id: hint
  property var hostRoot: null
  property string hintText

  anchors.fill: parent
  hoverEnabled: true

  PanelToolTip {
    visible: hint.containsMouse && (hint.hostRoot ? hint.hostRoot.hintsEnabled : false)
    text: hint.hintText
    width: Math.min(implicitWidth, Style.space(320))
    panelBackground: hint.hostRoot ? hint.hostRoot.uiBackground : Commons.Color.tooltip.background
    panelForeground: hint.hostRoot ? hint.hostRoot.uiForegroundSafe : Commons.Color.tooltip.text
    panelBorder: hint.hostRoot ? hint.hostRoot.uiBorderSafe : Commons.Color.tooltip.border
  }
}