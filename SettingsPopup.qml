import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Settings popup (cog) — extracted from Panel.qml (improvement #9).
// Four tabs: raw sensor discovery, dashboard bindings, bar selection, other.
// `host` is the bar widget root (Panel.qml); the instance there supplies
// `anchorItem` — the bar-window anchor that keeps this window next to the cog.
  KeyboardPanel {
    id: settingsPanel

  // Panel.qml root (bar widget): settings reads, persistSettings,
  // bar theme. Set by the instance.
  property var host: null
    owner: host
    bar: host.bar
    open: host.settingsOpen
    focusTarget: settingsKeyCatcher
    contentWidth: settingsPanel.fittedContentWidth(Style.space(620))
    contentHeight: settingsPanel.fittedContentHeight(settingsFlicker.contentHeight)

    property var settingsTabs: [
      { id: "sensors", label: "Sensors" },
      { id: "window", label: "Window" },
      { id: "bar", label: "Bar" },
      { id: "other", label: "Other" }
    ]
    property int settingsTabIndex: 0
    // Import confirmation gate: the Import button only opens this dialog;
    // nothing is read or applied until the user confirms (stale-file incident
    // 2026-12-17). Cancel is the pre-selected button.
    property bool importConfirmOpen: false

    PanelKeyCatcher {
      id: settingsKeyCatcher
      anchors.fill: parent
      onCloseRequested: {
        if (settingsPanel.importConfirmOpen) settingsPanel.importConfirmOpen = false
        else host.closeSettings()
      }
      onReturnRequested: {
        if (settingsPanel.importConfirmOpen) {
          settingsPanel.importConfirmOpen = false
          host.importSettings()
        }
      }

      Flickable {
        id: settingsFlicker
        anchors.fill: parent
        contentHeight: settingsColumn.implicitHeight + Style.space(8)
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
          id: settingsColumn
          width: parent.width
          spacing: Style.space(8)

          // Tab bar.
          Row {
            spacing: Style.space(6)
            Repeater {
              model: settingsPanel.settingsTabs
              delegate: Button {
                text: modelData.label
                selected: index === settingsPanel.settingsTabIndex
                onClicked: settingsPanel.settingsTabIndex = index
              }
            }
          }

          // ---------- Tab 1: raw sensors ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 0

            Text {
              textFormat: Text.PlainText
              text: "SENSORS"
              color: Commons.Color.accent
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "Everything found on this machine. Unchecked sensors are hidden from the Window and Bar tabs."
              color: Commons.Color.muted
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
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
                      spacing: Style.space(2)
                      Item {
                        visible: index > 0
                        width: parent.width
                        height: index > 0 ? Style.space(26) : 0
                        Rectangle {
                          y: Style.space(13)
                          width: parent.width - Style.space(10)
                          height: Style.space(2)
                          anchors.horizontalCenter: parent.horizontalCenter
                          color: Commons.Color.muted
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
                    color: host.categoryAllEnabled(modelData.name) ? Commons.Color.accent : "transparent"
                    border.width: 1.5
                    border.color: host.categoryAllEnabled(modelData.name) ? Commons.Color.accent : Commons.Color.muted
                    MouseArea {
                      anchors.fill: parent
                      onClicked: host.toggleCategory(modelData.name)
                    }
                  }
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.name
                    color: Commons.Color.muted
                    font.family: host.bar.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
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
                        color: enabledState ? Commons.Color.accent : "transparent"
                        border.width: 1.5
                        border.color: enabledState ? Commons.Color.accent : Commons.Color.muted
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
                        color: Commons.Color.foreground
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
                        color: Commons.Color.muted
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

          // ---------- Tab 2: dashboard bindings and names ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 1

            Text {
              textFormat: Text.PlainText
              text: "MAIN WINDOW"
              color: Commons.Color.accent
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "Pick which sensor feeds each dashboard text and graph, and the name shown beside it."
              color: Commons.Color.muted
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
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
                color: host.ramSidePsi ? Commons.Color.accent : "transparent"
                border.width: 1.5
                border.color: host.ramSidePsi ? Commons.Color.accent : Commons.Color.muted
                MouseArea {
                  anchors.fill: parent
                  onClicked: host.persistSettings({ ramSidePsi: !host.ramSidePsi })
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Use memory pressure graph instead of RAM temperature"
                color: Commons.Color.foreground
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.body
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
                color: host.showCaseDiagram ? Commons.Color.accent : "transparent"
                border.width: 1.5
                border.color: host.showCaseDiagram ? Commons.Color.accent : Commons.Color.muted
                MouseArea {
                  anchors.fill: parent
                  onClicked: {
                    var v = !host.showCaseDiagram
                    // Turning the tab off while it is open drops back to
                    // SYSTEM, so the window never sits on a hidden tab.
                    var patch = { showCaseDiagram: v }
                    if (!v && host.mainTab === 2) patch.mainTab = 0
                    host.persistSettings(patch)
                  }
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Show case diagram tab (CASE)"
                color: Commons.Color.foreground
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.body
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
                      spacing: Style.space(2)
                      Item {
                        visible: index > 0
                        width: parent.width
                        height: index > 0 ? Style.space(30) : 0
                        Rectangle {
                          y: Style.space(15)
                          width: parent.width - Style.space(10)
                          height: Style.space(2)
                          anchors.horizontalCenter: parent.horizontalCenter
                          color: Commons.Color.muted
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
                    color: host.windowSectionEnabled(modelData.name) ? Commons.Color.accent : "transparent"
                    border.width: 1.5
                    border.color: host.windowSectionEnabled(modelData.name) ? Commons.Color.accent : Commons.Color.muted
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
                    color: Commons.Color.muted
                    font.family: host.bar.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                  }
                  TextField {
                    id: sectionNameField
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(130)
                    verticalPadding: Style.space(2)
                    text: host.sectionNames[modelData.name] || ""
                    placeholderText: host.sectionTitle(modelData.name)
                    onEditingFinished: host.setSectionName(modelData.name, text)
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
                    color: host.preferCloudAI ? Commons.Color.accent : "transparent"
                    border.width: 1.5
                    border.color: host.preferCloudAI ? Commons.Color.accent : Commons.Color.muted
                    MouseArea {
                      anchors.fill: parent
                      onClicked: host.persistSettings({ preferCloudAI: !host.preferCloudAI })
                    }
                  }
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Show cloud AI agents (instead of the local server)"
                    color: Commons.Color.foreground
                    font.family: host.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
                Repeater {
                  model: modelData.targets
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
                        color: host.diskEnabled(modelData.mount) ? Commons.Color.accent : "transparent"
                        border.width: 1.5
                        border.color: host.diskEnabled(modelData.mount) ? Commons.Color.accent : Commons.Color.muted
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
                        color: Commons.Color.foreground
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
                            border.color: Commons.Color.muted
                            color: "transparent"
                          }
                          Text {
                            anchors.centerIn: parent
                            text: "\u2193"
                            color: diskRow.diskIndex < diskRow.diskTotal - 1
                              ? Commons.Color.foreground : Commons.Color.muted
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
                            border.color: Commons.Color.muted
                            color: "transparent"
                          }
                          Text {
                            anchors.centerIn: parent
                            text: "\u2191"
                            color: diskRow.diskIndex > 0 ? Commons.Color.foreground : Commons.Color.muted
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
                        color: host.windowTargetEnabled(modelData.id) ? Commons.Color.accent : "transparent"
                        border.width: 1.5
                        border.color: host.windowTargetEnabled(modelData.id) ? Commons.Color.accent : Commons.Color.muted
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
                        color: Commons.Color.muted
                        font.family: host.bar.fontFamily
                        font.pixelSize: Style.font.body
                        elide: Text.ElideRight
                      }
                      FlatDropdown {
                        visible: !host.textOnlyTarget(modelData.id)
                        width: parent.width - windowName.width - targetCheck.width - Style.space(8) * 2
                        rowHeight: Style.space(20)
                        showLabel: false
                        placeholderText: "select sensor"
                        options: host.enabledSensorOptions
                        value: host.boundKey(modelData.id)
                        onChanged: function(v) { host.setBinding(modelData.id, v) }
                      }
                      TextField {
                        id: windowName
                        width: Style.space(130)
                        verticalPadding: Style.space(2)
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

          // ---------- Tab 3: bar sensors and names ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 2

            Text {
              textFormat: Text.PlainText
              text: "BAR"
              color: Commons.Color.accent
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Row {
              spacing: Style.space(10)
              ToggleSwitch {
                trackHeight: 11
                checked: host.barMode === "Value"
                onToggled: host.persistSettings({ barMode: host.barMode === "Value" ? "Icon" : "Value" })
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Live values in bar"
                color: Commons.Color.foreground
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.body
              }
            }
            Row {
              spacing: Style.space(10)
              ToggleSwitch {
                trackHeight: 11
                checked: host.barLabels
                onToggled: host.persistSettings({ barLabels: !host.barLabels })
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Show sensor labels"
                color: Commons.Color.foreground
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.body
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
                      spacing: Style.space(2)
                      Item {
                        visible: index > 0
                        width: parent.width
                        height: index > 0 ? Style.space(28) : 0
                        Rectangle {
                          y: Style.space(15)
                          width: parent.width - Style.space(10)
                          height: Style.space(2)
                          anchors.horizontalCenter: parent.horizontalCenter
                          color: Commons.Color.muted
                          opacity: 0.4
                        }
                      }
                Text {
                  textFormat: Text.PlainText
                  height: Style.space(14)
                  verticalAlignment: Text.AlignVCenter
                  text: modelData.name
                  color: Commons.Color.muted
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
                    property int rowIndex: host.barSensors.indexOf(modelData.key)

                    Row {
                      anchors.fill: parent
                      spacing: Style.space(8)

                      Rectangle {
                        id: barCheck
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.space(14)
                        height: Style.space(14)
                        radius: Style.space(3)
                        color: isChecked ? Commons.Color.accent : "transparent"
                        border.width: 1.5
                        border.color: isChecked ? Commons.Color.accent : Commons.Color.muted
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
                            border.color: Commons.Color.muted
                            color: "transparent"
                          }
                          Text {
                            anchors.centerIn: parent
                            text: "\u2193"
                            color: rowIndex < host.barSensors.length - 1
                              ? Commons.Color.foreground : Commons.Color.muted
                            font.family: host.bar.fontFamily
                            font.pixelSize: Style.font.bodySmall
                          }
                          MouseArea {
                            anchors.fill: parent
                            enabled: isChecked && rowIndex < host.barSensors.length - 1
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
                            border.color: Commons.Color.muted
                            color: "transparent"
                          }
                          Text {
                            anchors.centerIn: parent
                            text: "\u2191"
                            color: rowIndex > 0 ? Commons.Color.foreground : Commons.Color.muted
                            font.family: host.bar.fontFamily
                            font.pixelSize: Style.font.bodySmall
                          }
                          MouseArea {
                            anchors.fill: parent
                            enabled: isChecked && rowIndex > 0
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
                        color: Commons.Color.foreground
                        font.family: host.bar.fontFamily
                        font.pixelSize: Style.font.body
                      }
                      TextField {
                        id: barNameField
                        width: Style.space(96)
                        verticalPadding: Style.space(2)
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
          }
          // ---------- Tab 4: other settings ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 3

            Text {
              textFormat: Text.PlainText
              text: "OTHER"
              color: Commons.Color.accent
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }

            Row {
              spacing: Style.space(10)
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "AI agent"
                color: Commons.Color.foreground
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.body
              }
              Dropdown {
                width: Style.space(230)
                showLabel: false
                options: host.aiAgentOptions()
                value: host.aiAgent
                onChanged: function(v) { host.persistSettings({ aiAgent: v }) }
              }
            }
            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "Only one agent is shown in the AI section. Choosing an agent shows it instead of a local llama-server; Auto uses the local server when one is running, else the first available agent."
              color: Commons.Color.muted
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            NumberField {
              label: "Refresh rate (seconds)"
              value: host.refreshRate
              from: 1
              to: 10
              stepSize: 1
              fontFamily: host.bar.fontFamily
              onModified: host.persistSettings({ refreshRate: value })
            }
            Text {
              textFormat: Text.PlainText
              text: "How often system values are read."
              color: Commons.Color.foreground
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            NumberField {
              label: "Graph range (minutes)"
              value: host.graphRange
              from: 1
              to: 30
              stepSize: 1
              fontFamily: host.bar.fontFamily
              onModified: host.persistSettings({ graphRange: value })
            }
            Text {
              textFormat: Text.PlainText
              text: "How much time the graph x-axis covers."
              color: Commons.Color.foreground
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Row {
              spacing: Style.space(10)
              ToggleSwitch {
                trackHeight: 11
                checked: host.procsInMain
                onToggled: host.persistSettings({ procsInMain: !host.procsInMain })
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Process list in main window"
                color: Commons.Color.foreground
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.body
              }
            }
            Text {
              textFormat: Text.PlainText
              text: "Shows the processes below the GPU/VRAM section instead of on a separate tab."
              color: Commons.Color.foreground
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              textFormat: Text.PlainText
              text: "THRESHOLD ALERTS"
              color: Commons.Color.accent
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            NumberField {
              label: "Disk alert (%)"
              value: host.alertDiskPct
              from: 0
              to: 100
              stepSize: 1
              fontFamily: host.bar.fontFamily
              onModified: host.persistSettings({ alertDiskPct: value })
            }
            NumberField {
              label: "Temperature alert (°C)"
              value: host.alertTempC
              from: 0
              to: 120
              stepSize: 1
              fontFamily: host.bar.fontFamily
              onModified: host.persistSettings({ alertTempC: value })
            }
            NumberField {
              label: "RAM alert (%)"
              value: host.alertRamPct
              from: 0
              to: 100
              stepSize: 1
              fontFamily: host.bar.fontFamily
              onModified: host.persistSettings({ alertRamPct: value })
            }
            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "0 disables a check. When a value crosses its threshold the bar widget turns urgent and one desktop notification fires; the latch clears when the value drops 3 points back below. Icon mode with the panel closed does not sample, so alerts pause then."
              color: Commons.Color.foreground
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Row {
              spacing: Style.space(10)
              Button {
                text: "Export settings"
                tooltipText: "Write your settings to ~/omasysinfo-settings.json"
                onClicked: host.exportSettings()
              }
              Button {
                text: "Import settings"
                tooltipText: "Asks before merging ~/omasysinfo-settings.json back in"
                onClicked: settingsPanel.importConfirmOpen = true
              }
            }
            Text {
              visible: host.settingsStatus !== ""
              width: parent.width
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: host.settingsStatus
              color: Commons.Color.accent
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "Export saves bar sensors, names, bindings, disks and thresholds to ~/omasysinfo-settings.json — copy that file to a new machine and import to restore the setup."
              color: Commons.Color.foreground
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }
        }
      }
    }

    // Import confirmation (gates the Import button; see importConfirmOpen).
    // Scrim + card from the shell kit; Cancel pre-selected so a stray Enter
    // can never apply an import. Escape cancels this dialog only (the key
    // catcher checks importConfirmOpen before closing the whole popup).
    ConfirmDialog {
      id: importConfirm
      anchors.fill: parent
      opened: settingsPanel.importConfirmOpen
      message: "Import settings from ~/omasysinfo-settings.json?\nValues in the file overwrite the matching settings; everything else stays as it is."
      confirmText: "Import"
      selectedIndex: 0
      onConfirmed: {
        settingsPanel.importConfirmOpen = false
        host.importSettings()
      }
      onCanceled: settingsPanel.importConfirmOpen = false
    }
  }
