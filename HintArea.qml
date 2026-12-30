import QtQuick
import qs.Commons
import qs.Ui

// Hover hint for one setting label: shows hintText while the mouse is over
// the parent item (the label's Text) and the Hints toggle is on. Callers
// pass the gate through as `hintsEnabled: host.hintsEnabled` — `host` is a
// per-tab property and not in scope in this file.
MouseArea {
    id: hint
    property bool hintsEnabled
    property string hintText

    anchors.fill: parent
    hoverEnabled: true
    PanelToolTip {
        visible: hint.containsMouse && hint.hintsEnabled
        text: hint.hintText
        width: Math.min(implicitWidth, Style.space(320))
    }
}