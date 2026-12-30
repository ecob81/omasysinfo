import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import ".."

// Window tab content for the settings popup (host = Panel.qml root).
// Extracted from SettingsPopup.qml (A3, 2026-12-28).
Column {
  property var host: null
  width: parent.width
  spacing: Style.space(6)

  Text {
    textFormat: Text.PlainText
    topPadding: Style.space(10)
    text: "DASHBOARD"
    color: host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      PanelToolTip {
        visible: parent.containsMouse && host.hintsEnabled
        text: "Pick which sensor feeds each dashboard text and graph, and the name shown beside it."
        width: Math.min(implicitWidth, Style.space(320))
      }
    }
  }

  Row {
    visible: host.ramTempPresent() && host.ramPsiPresent()
    width: parent.width
    spacing: Style.space(8)

    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(14)
      height: Style.space(14)
      radius: Style.space(3)
      color: host.ramSidePsi ? host.uiAccentSafe : "transparent"
      border.width: 1.5
      border.color: host.ramSidePsi ? host.uiAccentSafe : host.uiMutedSafe
      MouseArea {
        anchors.fill: parent
        onClicked: host.persistSettings({ ramSidePsi: !host.ramSidePsi })
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Use memory pressure graph instead of RAM temperature"
      color: host.uiForegroundSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      HintArea {
        hintsEnabled: host.hintsEnabled
        hintText: "When both are present, pick which takes the shared RAM slot: memory pressure instead of RAM temperature."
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
      color: host.procsInMain ? host.uiAccentSafe : "transparent"
      border.width: 1.5
      border.color: host.procsInMain ? host.uiAccentSafe : host.uiMutedSafe
      MouseArea {
        anchors.fill: parent
        onClicked: host.persistSettings({ procsInMain: !host.procsInMain })
      }
    }
    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Process list in main window"
      color: host.uiForegroundSafe
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      HintArea {
        hintsEnabled: host.hintsEnabled
        hintText: "Show the process list inside the main window (below GPU/VRAM) instead of on its own tab."
      }
    }
  }
  Text {
    textFormat: Text.PlainText
    text: "SAMPLING"
    color: host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      PanelToolTip {
        visible: parent.containsMouse && host.hintsEnabled
        text: "0 pauses sampling while the dashboard is hidden"
        width: Math.min(implicitWidth, Style.space(320))
      }
    }
  }

  Row {
    width: parent.width
    spacing: Style.space(16)
    Column {
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: "Refresh rate (seconds)"
        color: host.uiForegroundSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "How often system values are read, in seconds (1–10). Lower means smoother graphs but more CPU."
        }
      }
      TextField {
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        width: Style.space(130)
        verticalPadding: Style.space(1)
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        text: String(host.refreshRate)
        onEditingFinished: {
          var v = parseInt(text)
          if (isNaN(v)) { text = String(host.refreshRate); return }
          v = Math.max(1, Math.min(10, v))
          text = String(v)
          host.persistSettings({ refreshRate: v })
        }
      }
    }
    Column {
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: "Graph range (minutes)"
        color: host.uiForegroundSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "How much time the graphs' x-axis covers, in minutes (1–30)."
        }
      }
      TextField {
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        width: Style.space(130)
        verticalPadding: Style.space(1)
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        text: String(host.graphRange)
        onEditingFinished: {
          var v = parseInt(text)
          if (isNaN(v)) { text = String(host.graphRange); return }
          v = Math.max(1, Math.min(30, v))
          text = String(v)
          host.persistSettings({ graphRange: v })
        }
      }
    }
    Column {
      spacing: Style.space(2)
      Text {
        textFormat: Text.PlainText
        text: "Hidden sample rate (seconds)"
        color: host.uiForegroundSafe
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        HintArea {
          hintsEnabled: host.hintsEnabled
          hintText: "Sampling cadence while the dashboard is hidden, in seconds (0–600). 0 pauses sampling while hidden — no history is recorded then."
        }
      }
      TextField {
        foreground: host.uiForegroundSafe
        accent: host.uiAccentSafe
        width: Style.space(130)
        verticalPadding: Style.space(1)
        font.family: host.bar.fontFamily
        font.pixelSize: Style.font.body
        text: String(host.hiddenSampleRate)
        onEditingFinished: {
          var v = parseInt(text)
          if (isNaN(v)) { text = String(host.hiddenSampleRate); return }
          v = Math.max(0, Math.min(600, v))
          text = String(v)
          host.persistSettings({ hiddenSampleRate: v })
        }
      }
    }

  }
  Text {
    textFormat: Text.PlainText
    text: "READINGS"
    color: host.uiAccentSafe
    font.family: host.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
    HintArea {
      hintsEnabled: host.hintsEnabled
      hintText: "Each row picks the sensor feeding that dashboard readout; the field renames it. Sections group readouts and can be toggled or renamed; disks can be toggled and reordered. All/None flips everything."
    }
  }

  // C5: All/None over the readings; sections keep their own ticks.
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
          onClicked: host.setAllWindowTargets(modelData === "All")
        }
      }
    }
  }
  Row {
    width: parent.width
    spacing: Style.space(16)
    Repeater {
      model: host.windowColumnSplit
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
          id: sectionCheck
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(14)
          height: Style.space(14)
          radius: Style.space(3)
          color: host.windowSectionEnabled(modelData.name) ? host.uiAccentSafe : "transparent"
          border.width: 1.5
          border.color: host.windowSectionEnabled(modelData.name) ? host.uiAccentSafe : host.uiMutedSafe
          MouseArea {
            anchors.fill: parent
            onClicked: host.toggleWindowSection(modelData.name)
          }
        }
        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - sectionCheck.width - sectionNameField.width
            - Style.space(8) * 2
          elide: Text.ElideRight
          text: modelData.name
          color: host.uiMutedSafe
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
        TextField {
          foreground: host.uiForegroundSafe
          accent: host.uiAccentSafe
          id: sectionNameField
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(130)
          verticalPadding: Style.space(1)
          text: host.sectionNames[modelData.name] || ""
          placeholderText: host.sectionTitle(modelData.name)
          onEditingFinished: host.setSectionName(modelData.name, text)
        }
      }
      Repeater {
        model: host.infoForSection(modelData.name)
        delegate: Row {
          width: parent.width
          height: Style.space(20)
          spacing: Style.space(8)
          // Tickbox column, same geometry as the section/target rows
          // so the name field right-aligns with all the others.
          Rectangle {
            id: infoCheck
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(14)
            height: Style.space(14)
            radius: Style.space(3)
            color: host.windowTargetEnabled(modelData.id) ? host.uiAccentSafe : "transparent"
            border.width: 1.5
            border.color: host.windowTargetEnabled(modelData.id) ? host.uiAccentSafe : host.uiMutedSafe
            MouseArea {
              anchors.fill: parent
              onClicked: host.toggleWindowTarget(modelData.id)
            }
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - infoCheck.width - infoNameField.width
              - Style.space(8) * 2
            elide: Text.ElideRight
            text: modelData.label
            color: host.uiMutedSafe
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.body
          }
          TextField {
            foreground: host.uiForegroundSafe
            accent: host.uiAccentSafe
            id: infoNameField
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(130)
            verticalPadding: Style.space(1)
            text: host.infoNames[modelData.key] || ""
            placeholderText: host.infoPlaceholder(modelData.key)
            onEditingFinished: host.setInfoName(modelData.key, text)
          }
        }
      }
      Row {
        visible: modelData.name === "AI" && host.agentsPresent()
        width: parent.width
        spacing: Style.space(8)
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(14)
          height: Style.space(14)
          radius: Style.space(3)
          color: !host.preferCloudAI ? host.uiAccentSafe : "transparent"
          border.width: 1.5
          border.color: !host.preferCloudAI ? host.uiAccentSafe : host.uiMutedSafe
          MouseArea {
            anchors.fill: parent
            onClicked: host.persistSettings({ preferCloudAI: false })
          }
        }
        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: "Local AI"
          color: host.uiForegroundSafe
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.body
          HintArea {
            hintsEnabled: host.hintsEnabled
            hintText: "Prefer a local model (llama-server) when one is running."
          }
        }
      }
      Row {
        visible: modelData.name === "AI" && host.agentsPresent()
        width: parent.width
        spacing: Style.space(8)
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(14)
          height: Style.space(14)
          radius: Style.space(3)
          color: host.preferCloudAI ? host.uiAccentSafe : "transparent"
          border.width: 1.5
          border.color: host.preferCloudAI ? host.uiAccentSafe : host.uiMutedSafe
          MouseArea {
            anchors.fill: parent
            onClicked: host.persistSettings({ preferCloudAI: true })
          }
        }
        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: "Cloud AI"
          color: host.uiForegroundSafe
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.body
          HintArea {
            hintsEnabled: host.hintsEnabled
            hintText: "Force the cloud/agents view even when a local model is running."
          }
        }
      }
      Row {
        visible: modelData.name === "AI" && host.agentsPresent()
        width: parent.width
        spacing: Style.space(8)
        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: "AI agent"
          color: host.uiForegroundSafe
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.body
          HintArea {
            hintsEnabled: host.hintsEnabled
            hintText: "Pick which AI agent's stats the dashboard shows."
          }
        }
        Dropdown {
          foreground: host.uiForegroundSafe
          background: host.uiBackground
          popupBorder: host.uiBorderSafe
          accent: host.uiAccentSafe
          id: aiAgentDropdown
          width: Style.space(130)
          // Match the compact TextFields on this page exactly: drive
          // the trigger height from a hidden probe TextField with the
          // same padding/font, so it tracks the real field height
          // (font metrics + padding) instead of a guessed constant.
          rowHeight: heightProbe.implicitHeight
          showLabel: false
          options: host.aiAgentOptions()
          value: host.aiAgent
          onChanged: function(v) { host.persistSettings({ aiAgent: v }) }
          // The upstream Dropdown assigns value internally on select,
          // breaking the binding above; re-sync on external changes so
          // import/reset still lands (CODE-REVIEW #19).
          Connections {
            target: host
            function onAiAgentChanged() {
              aiAgentDropdown.value = host.aiAgent
            }
          }
        }
        TextField {
          foreground: host.uiForegroundSafe
          accent: host.uiAccentSafe
          id: heightProbe
          visible: false
          width: 0
          verticalPadding: Style.space(1)
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.body
        }
      }
      Repeater {
        model: modelData.targets.filter(t => t.info === undefined)
        delegate: Column {
          width: parent.width
          spacing: Style.space(2)

          // Per-disk on/off row, shown above each disk's first target.
          Row {
            id: diskRow
            visible: modelData.mount !== undefined && modelData.id.endsWith(":used")
            width: parent.width
            height: Style.space(20)
            spacing: Style.space(8)
            readonly property int diskIndex: {
              if (modelData.mount === undefined) return -1
              var d = host.orderedDisks()
              for (var i = 0; i < d.length; i++)
                if (d[i].mount === modelData.mount) return i
              return -1
            }
            readonly property int diskTotal: host.orderedDisks().length
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(14)
              height: Style.space(14)
              radius: Style.space(3)
              color: host.diskEnabled(modelData.mount) ? host.uiAccentSafe : "transparent"
              border.width: 1.5
              border.color: host.diskEnabled(modelData.mount) ? host.uiAccentSafe : host.uiMutedSafe
              MouseArea {
                anchors.fill: parent
                onClicked: host.toggleDisk(modelData.mount)
              }
            }
            Text {
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
              width: Math.max(0, parent.width - Style.space(14) - diskArrows.width
                - Style.space(8) * 2)
              text: modelData.label + "  (" + modelData.mount + ")"
              color: host.uiForegroundSafe
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.body
            }
            Row {
              id: diskArrows
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(4)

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
                  color: diskRow.diskIndex < diskRow.diskTotal - 1
                    ? host.uiForegroundSafe : host.uiMutedSafe
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                MouseArea {
                  anchors.fill: parent
                  enabled: diskRow.diskIndex >= 0 && diskRow.diskIndex < diskRow.diskTotal - 1
                  onClicked: host.moveDisk(modelData.mount, 1)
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
                  color: diskRow.diskIndex > 0 ? host.uiForegroundSafe : host.uiMutedSafe
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                MouseArea {
                  anchors.fill: parent
                  enabled: diskRow.diskIndex > 0
                  onClicked: host.moveDisk(modelData.mount, -1)
                }
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(2)
            visible: modelData.mount === undefined || host.diskEnabled(modelData.mount)

          Row {
            width: parent.width
            height: Style.space(20)
            spacing: Style.space(8)
            Rectangle {
              id: targetCheck
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(14)
              height: Style.space(14)
              radius: Style.space(3)
              color: host.windowTargetEnabled(modelData.id) ? host.uiAccentSafe : "transparent"
              border.width: 1.5
              border.color: host.windowTargetEnabled(modelData.id) ? host.uiAccentSafe : host.uiMutedSafe
              MouseArea {
                anchors.fill: parent
                onClicked: host.toggleWindowTarget(modelData.id)
              }
            }
            Text {
              visible: host.textOnlyTarget(modelData.id)
              width: parent.width - windowName.width - targetCheck.width - Style.space(8) * 2
              anchors.verticalCenter: parent.verticalCenter
              text: "text only"
              color: host.uiMutedSafe
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.body
              elide: Text.ElideRight
            }
            FlatDropdown {
              foreground: host.uiForegroundSafe
              background: host.uiBackground
              popupBorder: host.uiBorderSafe
              accent: host.uiAccentSafe
              muted: host.uiMutedSafe
              visible: !host.textOnlyTarget(modelData.id)
              width: parent.width - windowName.width - targetCheck.width - Style.space(8) * 2
              rowHeight: Style.space(20)
              showLabel: false
              placeholderText: "select sensor"
              // "no sensor" clears the binding — picking a sensor
              // that is no longer enabled would otherwise strand
              // the readout on a hidden source.
              options: [{ value: "", label: "no sensor" }]
                       .concat(host.enabledSensorOptions)
              value: host.boundKey(modelData.id)
              onChanged: function(v) { host.setBinding(modelData.id, v) }
            }
            TextField {
              foreground: host.uiForegroundSafe
              accent: host.uiAccentSafe
              id: windowName
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(130)
              verticalPadding: Style.space(1)
              text: host.windowNames[modelData.id] || ""
              placeholderText: host.defaultNameFor(modelData.id)
                || host.sensorName(host.boundKey(modelData.id))
                || modelData.desc
              onEditingFinished: host.setName(modelData.id, text)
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
}
