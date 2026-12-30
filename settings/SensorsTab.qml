import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import ".."

// Sensors tab content for the settings popup (host = Panel.qml root).
// Extracted from SettingsPopup.qml (A3, 2026-12-28).
Column {
  property var host: null
  width: parent.width
  spacing: Style.space(6)


  Text {
    textFormat: Text.PlainText
    topPadding: Style.space(10)
    text: "SENSORS"
    color: host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      PanelToolTip {
        visible: parent.containsMouse && host.hintsEnabled
        text: "Unchecked sensors are hidden from the Window and Bar tabs."
        width: Math.min(implicitWidth, Style.space(320))
      }
    }
  }

  // C5: All/None — tick every sensor on, or off.
  Row {
    width: parent.width
    spacing: Style.space(10)
    Repeater {
      model: ["All", "None"]
      delegate: Text {
        textFormat: Text.PlainText
        text: modelData
        color: host.uiAccentSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: host.setAllSensors(modelData === "All")
        }
      }
    }
  }
  Row {
    width: parent.width
    spacing: Style.space(16)
    Repeater {
      model: host.sensorColumnSplit
      delegate: Column {
        width: (parent.width - Style.space(16)) / 2
        spacing: Style.space(0)
        Repeater {
          model: modelData
          delegate: Column {
            width: parent.width
            spacing: Style.space(1)
            Item {
              visible: index > 0
              width: parent.width
              height: index > 0 ? Style.space(12) : 0
              Rectangle {
                y: Style.space(6)
                width: parent.width - Style.space(10)
                height: Style.space(2)
                anchors.horizontalCenter: parent.horizontalCenter
                color: host.uiMutedSafe
                opacity: 0.4
              }
            }
      Row {
        width: parent.width
        height: Style.space(20)
        spacing: Style.space(8)
        Rectangle {
          id: categoryCheck
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(14)
          height: Style.space(14)
          radius: Style.space(3)
          color: host.categoryAllEnabled(modelData.name) ? host.uiAccentSafe : "transparent"
          border.width: 1.5
          border.color: host.categoryAllEnabled(modelData.name) ? host.uiAccentSafe : host.uiMutedSafe
          MouseArea {
            anchors.fill: parent
            onClicked: host.toggleCategory(modelData.name)
          }
        }
        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: modelData.name
          color: host.uiMutedSafe
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
          HintArea {
            hintsEnabled: host.hintsEnabled
            hintText: "Ticking the category toggles every sensor under it at once."
          }
        }
      }
      Repeater {
        model: modelData.sensors
        delegate: Item {
          width: parent.width
          height: Style.space(20)
          property bool enabledState: host.sensorEnabled(modelData.key)

          Row {
            anchors.fill: parent
            spacing: Style.space(8)
            Rectangle {
              id: rawCheck
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(14)
              height: Style.space(14)
              radius: Style.space(3)
              color: enabledState ? host.uiAccentSafe : "transparent"
              border.width: 1.5
              border.color: enabledState ? host.uiAccentSafe : host.uiMutedSafe
              MouseArea {
                anchors.fill: parent
                onClicked: host.toggleSensorEnabled(modelData.key)
              }
            }
            Text {
              width: Math.max(0, parent.width - rawCheck.width
                - rawValue.width - Style.space(16))
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: modelData.name
              elide: Text.ElideRight
              color: host.uiForegroundSafe
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.body
            }
            Text {
              id: rawValue
              width: Style.space(86)
              horizontalAlignment: Text.AlignRight
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: host.sensorDisplay(modelData.key)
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
  }
  }
}
