import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Borderless variant of qs.Ui.Dropdown for dense settings rows. The trigger
// is the current label plus a chevron; the popup keeps the panel styling.
Item {
  id: root

  property string label: ""
  property string value: ""
  property var options: []
  property string placeholderText: ""

  property color foreground: Commons.Color.popups.text
  property color muted: root.muted
  property color background: Commons.Color.popups.background
  property color popupBorder: Commons.Color.popups.border
  property color accent: Commons.Color.accent
  readonly property var popupBorderSpec: Border.localOrSurfaceSpec("popups", "border", popupBorder, Commons.Color.popups.border, Style.normalBorderWidth)
  property string fontFamily: Style.font.family
  property int rowHeight: Style.spacing.controlHeight
  property int popupRowHeight: Style.spacing.popupRowHeight
  property bool showLabel: false
  property bool hasCursor: false

  readonly property bool popupOpen: popup.opened
  function open() { popup.open() }
  function close() { popup.close() }
  function toggle() { popup.opened ? popup.close() : popup.open() }

  signal changed(string value)
  signal hovered(bool isHovered)

  function optionValue(o) {
    return (o && typeof o === "object") ? String(o.value) : String(o)
  }
  function optionLabel(o) {
    return (o && typeof o === "object") ? String(o.label) : String(o)
  }
  function currentLabel() {
    for (var i = 0; i < options.length; i++)
      if (optionValue(options[i]) === value) return optionLabel(options[i])
    return value || placeholderText
  }

  implicitWidth: Style.spacing.dropdownWidth
  implicitHeight: rowHeight

  PointerMoveGate {
    id: pointerGate
    referenceItem: optionList
  }

  Item {
    id: trigger
    width: parent.width
    height: root.rowHeight
    activeFocusOnTab: true

    readonly property bool _hot: triggerHover.hovered || root.hasCursor

    HoverHandler {
      id: triggerHover
      onHoveredChanged: root.hovered(hovered)
    }

    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
          || event.key === Qt.Key_Space || event.key === Qt.Key_Down || event.text === "j") {
        if (root.options.length > 0)
          popup.opened ? popup.close() : popup.open()
        event.accepted = true
      } else if (event.key === Qt.Key_Escape && popup.opened) {
        popup.close(); event.accepted = true
      }
    }

    Text {
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.right: chevron.left
      anchors.verticalCenter: parent.verticalCenter
      anchors.rightMargin: Style.spacing.md
      text: root.currentLabel()
      color: root.value !== "" ? (trigger._hot ? root.accent : root.foreground)
                               : root.muted
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      elide: Text.ElideRight
    }

    Text {
      id: chevron
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: "󰅀"
      color: trigger._hot ? root.accent
                          : (root.value !== "" ? Qt.darker(root.foreground, 1.2)
                                               : root.muted)
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        trigger.forceActiveFocus()
        if (root.options.length === 0) return   // nothing to pick: no empty popup
        popup.opened ? popup.close() : popup.open()
      }
    }

    Popup {
      id: popup
      x: 0
      y: trigger.height + Style.spacing.xxs
      closePolicy: Popup.CloseOnPressOutsideParent | Popup.CloseOnEscape
      width: trigger.width
      implicitHeight: Math.min(root.options.length * root.popupRowHeight + Math.max(0, root.options.length - 1) * Style.spacing.labelGap,
                               root.popupRowHeight * 8 + 7 * Style.spacing.labelGap)
                      + topPadding + bottomPadding
      padding: Style.spacing.hairline
      leftPadding: Border.left(root.popupBorderSpec) + Style.spacing.hairline
      rightPadding: Border.right(root.popupBorderSpec) + Style.spacing.hairline
      topPadding: Border.top(root.popupBorderSpec) + Style.spacing.hairline
      bottomPadding: Border.bottom(root.popupBorderSpec) + Style.spacing.hairline
      focus: true

      background: BorderSurface {
        color: root.background
        borderSpec: root.popupBorderSpec
        radius: Style.cornerRadius
      }

      onOpened: {
        pointerGate.reset()
        optionList.currentIndex = Math.max(0, optionList.indexOfValue(root.value))
        optionList.forceActiveFocus()
      }

      contentItem: ListView {
        id: optionList
        spacing: Style.spacing.labelGap

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) { popup.close(); event.accepted = true }
          else if (event.key === Qt.Key_Down || event.text === "j") {
            pointerGate.reset()
            optionList.currentIndex = Math.min(root.options.length - 1, optionList.currentIndex + 1)
            event.accepted = true
          } else if (event.key === Qt.Key_Up || event.text === "k") {
            pointerGate.reset()
            optionList.currentIndex = Math.max(0, optionList.currentIndex - 1)
            event.accepted = true
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            optionList.selectCurrent(); event.accepted = true
          }
        }
        implicitHeight: contentHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.options
        currentIndex: -1

        WheelScroll {
          flickable: optionList
          stepHeight: root.popupRowHeight
          gate: pointerGate
        }

        function indexOfValue(v) {
          for (var i = 0; i < root.options.length; i++)
            if (root.optionValue(root.options[i]) === v) return i
          return -1
        }

        function selectCurrent() {
          if (currentIndex < 0 || currentIndex >= root.options.length) return
          var v = root.optionValue(root.options[currentIndex])
          // Don't assign root.value — that would destroy the caller's binding.
          // The host updates the source in changed(); the value binding then
          // re-evaluates and the trigger label follows (CODE-REVIEW #19).
          root.changed(v)
          popup.close()
        }

        delegate: Rectangle {
          id: optionRow
          required property var modelData
          required property int index
          width: optionList.width
          height: root.popupRowHeight
          color: index === optionList.currentIndex
            ? Style.hoverFillFor(root.foreground, root.accent)
            : "transparent"

          Text {
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.spacing.controlPaddingX
            anchors.rightMargin: Style.spacing.controlPaddingX
            text: root.optionLabel(modelData)
            color: index === optionList.currentIndex ? Style.hoverStateColor(root.foreground, root.accent) : root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
          }

          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: function(mouse) {
              if (pointerGate.moved(optionRow, mouse))
                optionList.currentIndex = optionRow.index
            }
            onClicked: {
              optionList.currentIndex = optionRow.index
              optionList.selectCurrent()
            }
          }
        }
      }
    }
  }
}
