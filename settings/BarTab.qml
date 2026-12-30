import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import ".."

// Bar tab content for the settings popup (host = Panel.qml root).
// Extracted from SettingsPopup.qml (A3, 2026-12-28).
Column {
  property var host: null
  width: parent.width
  spacing: Style.space(6)

  // Spacer: the Bar tab has no description line, so keep the same
  // ~10px gap above its first control as the other tabs.
  Item { width: 1; height: Style.space(10) }

  Text {
    textFormat: Text.PlainText
    text: "OPTIONS"
    color: host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
  }

  // Bar display mode (C3): Value / Icon, laid out on the same
  // two-column grid as the ticks below so "Icon only" sits on the
  // right-hand column. ("Icon+Value" was removed as redundant —
  // Value + per-sensor icons covers it.)
  Row {
    width: parent.width
    spacing: Style.space(16)
    Repeater {
      model: [
        { mode: "Value", label: "Live values in bar" },
        { mode: "Icon", label: "Icon only" }
      ]
      delegate: Row {
        width: (parent.width - Style.space(16)) / 2
        spacing: Style.space(8)
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(14)
          height: Style.space(14)
          radius: Style.space(3)
          color: host.barMode === modelData.mode ? host.uiAccentSafe : "transparent"
          border.width: 1.5
          border.color: host.barMode === modelData.mode ? host.uiAccentSafe : host.uiMutedSafe
          MouseArea {
            anchors.fill: parent
            onClicked: host.persistSettings({ barMode: modelData.mode })
          }
        }
        Text {
          textFormat: Text.PlainText
          elide: Text.ElideRight
          width: parent.width - parent.spacing - Style.space(14)
          anchors.verticalCenter: parent.verticalCenter
          text: modelData.label
          color: host.uiForegroundSafe
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.body
          HintArea {
            hintsEnabled: host.hintsEnabled
            hintText: modelData.mode === "Value"
              ? "Show live sensor readings (numbers) in the bar."
              : "Show only sensor icons in the bar — numbers hidden."
          }
        }
      }
    }
  }

  // Behaviour ticks in two columns like the other tabs: display
  // options on the left, the icon options on the right (icons must
  // be on for the per-category refinement to apply).
  Row {
    width: parent.width
    spacing: Style.space(16)
    Column {
      width: (parent.width - Style.space(16)) / 2
      spacing: Style.space(4)
Row {
width: parent.width
spacing: Style.space(8)
Rectangle {
  anchors.verticalCenter: parent.verticalCenter
  width: Style.space(14)
  height: Style.space(14)
  radius: Style.space(3)
  color: host.barTooltips ? host.uiAccentSafe : "transparent"
  border.width: 1.5
  border.color: host.barTooltips ? host.uiAccentSafe : host.uiMutedSafe
  MouseArea {
    anchors.fill: parent
    onClicked: host.persistSettings({ barTooltips: !host.barTooltips })
  }
}
Text {
  textFormat: Text.PlainText
  elide: Text.ElideRight
  anchors.verticalCenter: parent.verticalCenter
  text: "Bar tooltips"
  color: host.uiForegroundSafe
  font.family: host.bar.fontFamily
  font.pixelSize: Style.font.body
  HintArea {
    hintsEnabled: host.hintsEnabled
    hintText: "Hovering a bar item shows a tooltip with its details (icon chip and value segments)."
  }
}
}
Row {
width: parent.width
spacing: Style.space(8)
Rectangle {
  anchors.verticalCenter: parent.verticalCenter
  width: Style.space(14)
  height: Style.space(14)
  radius: Style.space(3)
  color: host.barLabels ? host.uiAccentSafe : "transparent"
  border.width: 1.5
  border.color: host.barLabels ? host.uiAccentSafe : host.uiMutedSafe
  MouseArea {
    anchors.fill: parent
    onClicked: host.persistSettings({ barLabels: !host.barLabels })
  }
}
Text {
  textFormat: Text.PlainText
  elide: Text.ElideRight
  anchors.verticalCenter: parent.verticalCenter
  text: "Show sensor labels"
  color: host.uiForegroundSafe
  font.family: host.bar.fontFamily
  font.pixelSize: Style.font.body
  HintArea {
    hintsEnabled: host.hintsEnabled
    hintText: "Show each value's short description beside it in the bar, e.g. “CPUTemp 51°”."
  }
}
}
    }
    Column {
      width: (parent.width - Style.space(16)) / 2
      spacing: Style.space(4)
Row {
width: parent.width
spacing: Style.space(8)
Rectangle {
  anchors.verticalCenter: parent.verticalCenter
  width: Style.space(14)
  height: Style.space(14)
  radius: Style.space(3)
  color: host.barSensorIcons ? host.uiAccentSafe : "transparent"
  border.width: 1.5
  border.color: host.barSensorIcons ? host.uiAccentSafe : host.uiMutedSafe
  MouseArea {
    anchors.fill: parent
    onClicked: host.persistSettings({ barSensorIcons: !host.barSensorIcons })
  }
}
Text {
  textFormat: Text.PlainText
  elide: Text.ElideRight
  anchors.verticalCenter: parent.verticalCenter
  text: "Sensor icons"
  color: host.uiForegroundSafe
  font.family: host.bar.fontFamily
  font.pixelSize: Style.font.body
  HintArea {
    hintsEnabled: host.hintsEnabled
    hintText: "Put the sensor's device icon in front of each value segment in the bar."
  }
}
}
Row {
width: parent.width
spacing: Style.space(8)
Rectangle {
  anchors.verticalCenter: parent.verticalCenter
  width: Style.space(14)
  height: Style.space(14)
  radius: Style.space(3)
  color: host.barIconsPerCategory ? host.uiAccentSafe : "transparent"
  border.width: 1.5
  border.color: host.barIconsPerCategory ? host.uiAccentSafe : host.uiMutedSafe
  MouseArea {
    anchors.fill: parent
    onClicked: {
            var on = !host.barIconsPerCategory
            // Icons off turns the per-category refinement off too.
            if (on && !host.barSensorIcons)
              host.persistSettings({ barIconsPerCategory: true, barSensorIcons: true })
            else
              host.persistSettings({ barIconsPerCategory: on })
          }
  }
}
Text {
  textFormat: Text.PlainText
  elide: Text.ElideRight
  anchors.verticalCenter: parent.verticalCenter
  text: "One icon per category"
  color: host.uiForegroundSafe
  font.family: host.bar.fontFamily
  font.pixelSize: Style.font.body
  HintArea {
    hintsEnabled: host.hintsEnabled
    hintText: "With icons on: show each category's glyph once instead of one per sensor. Turning this on also turns sensor icons on."
  }
}
}
    }
  }

  Text {
    textFormat: Text.PlainText
    text: "SENSORS"
    color: host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
    HintArea {
      hintsEnabled: host.hintsEnabled
      hintText: "Tick a sensor to show it in the bar; arrows reorder it; the field renames it (empty = default name). All/None toggles everything."
    }
  }

  // C5: All/None — every sensor in the bar, or none.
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
          onClicked: host.setAllBarSensors(modelData === "All")
        }
      }
    }
  }
  Row {
    width: parent.width
    spacing: Style.space(16)
    Repeater {
      model: host.barColumnSplit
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
      Text {
        textFormat: Text.PlainText
        height: Style.space(14)
        verticalAlignment: Text.AlignVCenter
        text: modelData.name
        color: host.uiMutedSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
      }
      Repeater {
        model: modelData.sensors
        delegate: Item {
          width: parent.width
          height: Style.space(20)
          property bool isChecked: host.barSensors.indexOf(modelData.key) >= 0
          // Position among the VISIBLE (enabled) bar sensors — the
          // arrows move past disabled entries, so they gate on this.
          property int visIndex: host.activeBarSensors.indexOf(modelData.key)

          Row {
            anchors.fill: parent
            spacing: Style.space(8)

            Rectangle {
              id: barCheck
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(14)
              height: Style.space(14)
              radius: Style.space(3)
              color: isChecked ? host.uiAccentSafe : "transparent"
              border.width: 1.5
              border.color: isChecked ? host.uiAccentSafe : host.uiMutedSafe
              MouseArea {
                anchors.fill: parent
                onClicked: host.toggleBarSensor(modelData.key)
              }
            }
            Row {
              id: barArrows
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(4)
              opacity: isChecked ? 1 : 0

              Item {
                width: Style.space(18)
                height: Style.space(18)
                Rectangle {
                  anchors.fill: parent
                  radius: Style.space(3)
                  border.width: 1
                  border.color: host.uiMutedSafe
                  color: "transparent"
                }
                Text {
                  anchors.centerIn: parent
                  text: "\u2193"
                  color: visIndex >= 0 && visIndex < host.activeBarSensors.length - 1
                    ? host.uiForegroundSafe : host.uiMutedSafe
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                MouseArea {
                  anchors.fill: parent
                  enabled: isChecked && visIndex >= 0 && visIndex < host.activeBarSensors.length - 1
                  onClicked: host.moveBarSensor(modelData.key, 1)
                }
              }
              Item {
                width: Style.space(18)
                height: Style.space(18)
                Rectangle {
                  anchors.fill: parent
                  radius: Style.space(3)
                  border.width: 1
                  border.color: host.uiMutedSafe
                  color: "transparent"
                }
                Text {
                  anchors.centerIn: parent
                  text: "\u2191"
                  color: visIndex > 0 ? host.uiForegroundSafe : host.uiMutedSafe
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                MouseArea {
                  anchors.fill: parent
                  enabled: isChecked && visIndex > 0
                  onClicked: host.moveBarSensor(modelData.key, -1)
                }
              }
            }
            Text {
              width: Math.max(0, parent.width - barCheck.width - barArrows.width
                - barNameField.width - Style.space(8) * 3)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: modelData.name
              elide: Text.ElideRight
              color: host.uiForegroundSafe
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.body
            }
            TextField {
              foreground: host.uiForegroundSafe
              accent: host.uiAccentSafe
              id: barNameField
              width: Style.space(96)
              verticalPadding: Style.space(1)
              anchors.verticalCenter: parent.verticalCenter
              text: host.barNames[modelData.key] || ""
              placeholderText: modelData.short
              onEditingFinished: host.setBarName(modelData.key, text)
            }
          }
        }
      }
    }
  }
  }
  }
  }

  // ---------- SYSTEM status (P3/P4/P12) ----------
  // Capability hints from the sampler's doc.sys: privileged reads that
  // failed this tick (with the exact sudoers lines that would unlock them),
  // a missing stay-open keyboard patch, and a missing notification daemon.
  // The whole section stays hidden while everything is fine.
  Column {
    id: sysSection
    readonly property var sys: (host.metrics && host.metrics.sys) || null
    width: parent.width
    spacing: Style.space(4)
    visible: sys && ((sys.priv_failed || []).length > 0
                     || sys.keyboard_patch === false
                     || sys.notify_daemon === false)

    Text {
      textFormat: Text.PlainText
      text: "SYSTEM"
      color: host.uiAccentSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
    }
    Text {
      width: parent.width
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      visible: sysSection.sys && (sysSection.sys.priv_failed || []).length > 0
      text: sysSection.sys && (sysSection.sys.priv_failed || []).length > 0
        ? "Privileged reads unavailable: " + sysSection.sys.priv_failed.join(", ")
          + (sysSection.sys.sudoers_hint
             ? "\nTo unlock, add (visudo -f /etc/sudoers.d/omasysinfo):\n"
               + sysSection.sys.sudoers_hint
             : "")
        : ""
      color: host.uiMutedSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
    Text {
      width: parent.width
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      visible: sysSection.sys && sysSection.sys.keyboard_patch === false
      text: "Stay-open keyboard patch not applied — dashboard keys won't work "
            + "while the panel stays open. See the plugin README (patches/)."
      color: host.uiMutedSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
    Text {
      width: parent.width
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      visible: sysSection.sys && sysSection.sys.notify_daemon === false
      text: "No notification daemon answering — alerts will only show inside "
            + "the dashboard."
      color: host.uiMutedSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
  }
}
