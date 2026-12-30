import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import ".."

// Alerts tab content for the settings popup (host = Panel.qml root).
// Split out of the Ranges tab (2026-12-29): alert thresholds and
// behaviour live here; ranges and colouring stay on the Ranges tab.
Column {
  property var host: null
  width: parent.width
  spacing: Style.space(6)

  Text {
    textFormat: Text.PlainText
    topPadding: Style.space(10)
    text: "THRESHOLD ALERTS"
    color: host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      PanelToolTip {
        visible: parent.containsMouse && host.hintsEnabled
        text: "0 turns an alarm off. Temp: alerts above X% of range. Fan: alerts below X RPM."
        width: Math.min(implicitWidth, Style.space(320))
      }
    }
  }
  // One column per threshold: label above, field with its unit after
  // it below — the unit sits after the input everywhere in the popup.
  Row {
    width: parent.width
    spacing: Style.space(16)
    Column {
      width: (parent.width - Style.space(48)) / 4
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: "Disk alert"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "Alert when any mounted disk's usage passes this % of capacity. 0 disables the disk alert."
        }
      }
      Row {
        spacing: Style.space(6)
        TextField {
          foreground: host.uiForegroundSafe
          accent: host.uiAccentSafe
          id: diskAlertField
          width: Style.space(64)
          verticalPadding: Style.space(1)
          text: String(host.alertDiskPct)
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.body
          onEditingFinished: {
            var v = parseInt(diskAlertField.text)
            if (isNaN(v)) { diskAlertField.text = String(host.alertDiskPct); return }
            v = Math.max(0, Math.min(100, v))
            diskAlertField.text = String(v)
            host.persistSettings({ alertDiskPct: v })
          }
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "%"
          color: host.uiMutedSafe
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
    Column {
      width: (parent.width - Style.space(48)) / 4
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: "RAM alert"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "Alert when total RAM usage passes this % of capacity. 0 disables the RAM alert."
        }
      }
      Row {
        spacing: Style.space(6)
        TextField {
          foreground: host.uiForegroundSafe
          accent: host.uiAccentSafe
          id: ramAlertField
          width: Style.space(64)
          verticalPadding: Style.space(1)
          text: String(host.alertRamPct)
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.body
          onEditingFinished: {
            var v = parseInt(ramAlertField.text)
            if (isNaN(v)) { ramAlertField.text = String(host.alertRamPct); return }
            v = Math.max(0, Math.min(100, v))
            ramAlertField.text = String(v)
            host.persistSettings({ alertRamPct: v })
          }
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "%"
          color: host.uiMutedSafe
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
    Column {
      width: (parent.width - Style.space(48)) / 4
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: "Temp alarm"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "Alert when a CPU/GPU temperature passes this % of its Ranges-tab range. 100 = only at the very top. 0 disables."
        }
      }
      Row {
        spacing: Style.space(6)
        TextField {
          foreground: host.uiForegroundSafe
          accent: host.uiAccentSafe
          id: tempAlertField
          width: Style.space(64)
          verticalPadding: Style.space(1)
          text: String(host.alertTempPct)
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.body
          onEditingFinished: {
            var v = parseInt(tempAlertField.text)
            if (isNaN(v)) { tempAlertField.text = String(host.alertTempPct); return }
            v = Math.max(0, Math.min(100, v))
            tempAlertField.text = String(v)
            host.persistSettings({ alertTempPct: v })
          }
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "% of range"
          color: host.uiMutedSafe
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
    Column {
      width: (parent.width - Style.space(48)) / 4
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: "Fan alarm"
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "Alert when any fan drops below this RPM (a stalled or failing fan). 0 disables the fan alarm."
        }
      }
      Row {
        spacing: Style.space(6)
        TextField {
          foreground: host.uiForegroundSafe
          accent: host.uiAccentSafe
          id: fanAlertField
          width: Style.space(64)
          verticalPadding: Style.space(1)
          text: String(host.alertFanRpm)
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.body
          onEditingFinished: {
            var v = parseInt(fanAlertField.text)
            if (isNaN(v)) { fanAlertField.text = String(host.alertFanRpm); return }
            // R5-7: upper clamp — a typo like 50000 would arm a
            // low-speed alarm that fires for every spun fan.
            v = Math.max(0, Math.min(60000, v))
            fanAlertField.text = String(v)
            host.persistSettings({ alertFanRpm: v })
          }
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "RPM"
          color: host.uiMutedSafe
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
  }

  Text {
    textFormat: Text.PlainText
    text: "ALERT BEHAVIOUR"
    color: host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
  }
  Row {
    spacing: Style.space(8)
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      height: Style.space(14)
      radius: Style.space(3)
      color: host.alertRedText ? host.uiAccentSafe : "transparent"
      border.width: 1.5
      border.color: host.alertRedText ? host.uiAccentSafe : host.uiMutedSafe
      MouseArea {
        anchors.fill: parent
        onClicked: host.persistSettings({ alertRedText: !host.alertRedText })
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Red bar text during alerts"
      color: host.uiForegroundSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      HintArea {
        hintsEnabled: host.hintsEnabled
        hintText: "While an alert is active, the bar's text also turns red — in addition to the alert itself."
      }
    }
  }
  Row {
    spacing: Style.space(8)
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      height: Style.space(14)
      radius: Style.space(3)
      color: host.alertNotify ? host.uiAccentSafe : "transparent"
      border.width: 1.5
      border.color: host.alertNotify ? host.uiAccentSafe : host.uiMutedSafe
      MouseArea {
        anchors.fill: parent
        onClicked: host.persistSettings({ alertNotify: !host.alertNotify })
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Desktop notifications"
      color: host.uiForegroundSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      HintArea {
        hintsEnabled: host.hintsEnabled
        hintText: "Also fire a desktop notification (notify-send) when an alert triggers, not just the in-bar alarm. Needs a notification daemon."
      }
    }
  }
  Row {
    spacing: Style.space(8)
    visible: host.alertNotify
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      height: Style.space(14)
      radius: Style.space(3)
      color: host.alertNotifyPersistent ? host.uiAccentSafe : "transparent"
      border.width: 1.5
      border.color: host.alertNotifyPersistent ? host.uiAccentSafe : host.uiMutedSafe
      MouseArea {
        anchors.fill: parent
        onClicked: host.persistSettings({ alertNotifyPersistent: !host.alertNotifyPersistent })
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Notifications stay until dismissed"
      color: host.uiForegroundSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      HintArea {
        hintsEnabled: host.hintsEnabled
        hintText: "Alert notifications linger until you dismiss them, instead of fading out after 5 seconds."
      }
    }
  }
}