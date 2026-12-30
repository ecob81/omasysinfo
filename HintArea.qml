import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Hover tooltip for a setting, gated by the settings popup's Hints toggle.
// Drop it inside the setting's label Text; it fills the label and shows a
// themed tooltip on hover. Pass the tab's `host` (Panel.qml root) — it supplies
// the gate (host.hintsEnabled) and the plugin's chrome colours, so the tooltip
// matches the settings popup instead of the shell's default tooltip theme.
// Falls back to the shell tooltip colours when host is null.
MouseArea {
  id: hint
  property var host: null
  property string hintText

  anchors.fill: parent
  hoverEnabled: true

  PanelToolTip {
    visible: hint.containsMouse && (hint.host ? hint.host.hintsEnabled : false)
    text: hint.hintText
    width: Math.min(implicitWidth, Style.space(320))
    panelBackground: hint.host ? hint.host.uiBackground : Commons.Color.tooltip.background
    panelForeground: hint.host ? hint.host.uiForegroundSafe : Commons.Color.tooltip.text
    panelBorder: hint.host ? hint.host.uiBorderSafe : Commons.Color.tooltip.border
  }
}