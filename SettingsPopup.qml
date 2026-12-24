import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Settings popup (cog) — extracted from Panel.qml (improvement #9).
// Four tabs: raw sensor discovery, dashboard bindings, bar selection, ranges.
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
    contentHeight: settingsPanel.fittedContentHeight(settingsTopSection.height + settingsFlicker.contentHeight)

    property var settingsTabs: [
      { id: "sensors", label: "Sensors" },
      { id: "window", label: "Window" },
      { id: "bar", label: "Bar" },
      { id: "ranges", label: "Ranges" },
      { id: "case", label: "Case" }
    ]
    property int settingsTabIndex: 0
    // Case-tab sensor assignment rows, per diagram layout: label + catalog
    // target. Ridge has its own fan channels; the Montech uses the Extra
    // Sensors slots for rad fans/pumps and rad coolants.
    property var caseSensorRows: host.caseDiagramLayout === "ridge" ? [
      { label: "CPU temperature", target: "cpu-temp" },
      { label: "GPU temperature", target: "gpu-temp" },
      { label: "VRAM temperature", target: "vram-temp" },
      { label: "RAM temperature", target: "ram-temp" },
      { label: "Case temperature", target: "case-temp" },
      { label: "GPU fan 1", target: "gpu-fan-1" },
      { label: "GPU fan 2", target: "gpu-fan-2" },
      { label: "Top exhaust fan", target: "exhaust-fan" },
      { label: "Bottom intake fans", target: "intake-fan" },
      { label: "CPU fan", target: "cpu-fan" }
    ] : [
      { label: "CPU temperature", target: "cpu-temp" },
      { label: "GPU temperature", target: "gpu-temp" },
      { label: "VRAM temperature", target: "vram-temp" },
      { label: "RAM temperature", target: "ram-temp" },
      { label: "CPU rad coolant", target: "extra-sensor-1" },
      { label: "GPU rad coolant", target: "extra-sensor-2" },
      { label: "Case temperature", target: "extra-sensor-3" },
      { label: "CPU rad fans", target: "extra-sensor-7" },
      { label: "CPU pump", target: "extra-sensor-8" },
      { label: "GPU rad fans", target: "extra-sensor-9" },
      { label: "GPU pump", target: "extra-sensor-10" }
    ]

    PanelKeyCatcher {
      id: settingsKeyCatcher
      anchors.fill: parent
      // PanelKeyCatcher contract: while an inline editor has focus, block so
      // keys reach the field instead of being eaten as global shortcuts.
      // settingsContentScope wraps every editor (TextFields + dropdown
      // triggers); FocusScope.activeFocus is true while any of them holds
      // focus. FocusScope has NO activeFocusItem — reading it gave
      // undefined !== null, i.e. permanently blocked, so Escape never
      // reached the catcher (CODE-REVIEW R2-1).
      blocked: settingsContentScope.activeFocus
      onCloseRequested: host.closeSettings()

    // ---------- Top section: grey band with the settings tabs ----------
    // Fixed full-width band (same treatment as the main window): the tabs sit
    // on a slightly lighter grey that runs edge to edge, the active tab is
    // punched through in the card background colour so it reads as a cut-out
    // connecting to the content below.
    Item {
      id: settingsTopSection
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      height: settingsTabColumn.height

      Rectangle {
        // Grey band — stretched past the card's popup padding edge to edge.
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: -Style.spacing.popupPadding
        anchors.rightMargin: -Style.spacing.popupPadding
        anchors.topMargin: -Style.spacing.popupPadding
        height: parent.height + Style.spacing.popupPadding
        color: Qt.rgba(1, 1, 1, 0.06)
      }

      Column {
        id: settingsTabColumn
        width: parent.width
        spacing: 0

        Row {
          id: settingsTabRow
          spacing: Style.space(2)
          Repeater {
            model: settingsPanel.settingsTabs
            delegate: Rectangle {
              id: settingsTab
              readonly property bool active: index === settingsPanel.settingsTabIndex
              width: settingsTabText.implicitWidth + Style.space(20)
              height: Style.space(30)
              topLeftRadius: Style.space(7)
              topRightRadius: Style.space(7)
              bottomLeftRadius: 0
              bottomRightRadius: 0
              color: settingsTab.active ? Commons.Color.popups.background : "transparent"
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: settingsPanel.settingsTabIndex = index
              }
              Text {
                id: settingsTabText
                anchors.centerIn: parent
                text: modelData.label
                // Inactive tabs: plain muted is hard to read on the grey
                // band — blend halfway to foreground (user request).
                color: settingsTab.active ? Commons.Color.foreground : host.blendColor(Commons.Color.muted, Commons.Color.foreground, 0.5)
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.body
                font.bold: settingsTab.active
              }
            }
          }
        }
      }
    }


      Flickable {
        id: settingsFlicker
        anchors.top: settingsTopSection.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentHeight: settingsColumn.implicitHeight + Style.space(8)
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        // Focus-scope seam: reports which editor (if any) holds focus so the
        // key catcher above can block. Pure pass-through, no layout impact.
        FocusScope {
          id: settingsContentScope
          width: settingsFlicker.width
          height: settingsColumn.implicitHeight + Style.space(8)

          Column {
            id: settingsColumn
            width: parent.width
            spacing: Style.space(8)
            // Escape fallback (R2-1): while an editor holds focus the catcher
            // stays blocked so keys reach the field, and a TextField ignores
            // Escape — without this the popup could not be closed with Escape
            // at all. Unhandled keys propagate here only when nothing closer
            // handled them, so an open dropdown still closes itself first.
            Keys.onEscapePressed: host.closeSettings()


          // ---------- Tab 1: raw sensors ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 0

            Text {
              width: parent.width
              topPadding: Style.space(10)
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "Everything found on this machine. Unchecked sensors are hidden from the Window and Bar tabs."
              color: Commons.Color.muted
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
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
                  color: Commons.Color.accent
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
              width: parent.width
              topPadding: Style.space(10)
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
              spacing: Style.space(8)

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(14)
                height: Style.space(14)
                radius: Style.space(3)
                color: host.procsInMain ? Commons.Color.accent : "transparent"
                border.width: 1.5
                border.color: host.procsInMain ? Commons.Color.accent : Commons.Color.muted
                MouseArea {
                  anchors.fill: parent
                  onClicked: host.persistSettings({ procsInMain: !host.procsInMain })
                }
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
            Row {
              width: parent.width
              spacing: Style.space(16)
              Column {
                spacing: Style.space(2)
                Text {
                  textFormat: Text.PlainText
                  text: "Refresh rate (seconds)"
                  color: Commons.Color.foreground
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.body
                }
                TextField {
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
                  color: Commons.Color.foreground
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.body
                }
                TextField {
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
            }
            Row {
              width: parent.width
              spacing: Style.space(16)
              Column {
                spacing: Style.space(2)
                Text {
                  textFormat: Text.PlainText
                  text: "Hidden sample rate (seconds)"
                  color: Commons.Color.foreground
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.body
                }
                TextField {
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
                Text {
                  textFormat: Text.PlainText
                  text: "0 pauses sampling while the dashboard is hidden"
                  color: Commons.Color.muted
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
              }
            }
            // C5: All/None over the readings; sections keep their own ticks.
            Row {
              width: parent.width
              spacing: Style.space(10)
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Readings:"
                color: Commons.Color.muted
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              Repeater {
                model: ["All", "None"]
                delegate: Text {
                  textFormat: Text.PlainText
                  text: modelData
                  color: Commons.Color.accent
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
                      color: host.windowTargetEnabled(modelData.id) ? Commons.Color.accent : "transparent"
                      border.width: 1.5
                      border.color: host.windowTargetEnabled(modelData.id) ? Commons.Color.accent : Commons.Color.muted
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
                      color: Commons.Color.muted
                      font.family: host.bar.fontFamily
                      font.pixelSize: Style.font.body
                    }
                    TextField {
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
                    color: !host.preferCloudAI ? Commons.Color.accent : "transparent"
                    border.width: 1.5
                    border.color: !host.preferCloudAI ? Commons.Color.accent : Commons.Color.muted
                    MouseArea {
                      anchors.fill: parent
                      onClicked: host.persistSettings({ preferCloudAI: false })
                    }
                  }
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Local AI"
                    color: Commons.Color.foreground
                    font.family: host.bar.fontFamily
                    font.pixelSize: Style.font.body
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
                      onClicked: host.persistSettings({ preferCloudAI: true })
                    }
                  }
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Cloud AI"
                    color: Commons.Color.foreground
                    font.family: host.bar.fontFamily
                    font.pixelSize: Style.font.body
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
                    color: Commons.Color.foreground
                    font.family: host.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Dropdown {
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
                        // "no sensor" clears the binding — picking a sensor
                        // that is no longer enabled would otherwise strand
                        // the readout on a hidden source.
                        options: [{ value: "", label: "no sensor" }]
                                 .concat(host.enabledSensorOptions)
                        value: host.boundKey(modelData.id)
                        onChanged: function(v) { host.setBinding(modelData.id, v) }
                      }
                      TextField {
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

          // ---------- Tab 3: bar sensors and names ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 2

            // Spacer: the Bar tab has no description line, so keep the same
            // ~10px gap above its first control as the other tabs.
            Item { width: 1; height: Style.space(10) }

            // Bar display mode (C3): Value / Icon. ("Icon+Value" was removed
            // as redundant — Value + per-sensor icons covers it.)
            Repeater {
              model: [
                { mode: "Value", label: "Live values in bar" },
                { mode: "Icon", label: "Icon only" }
              ]
              delegate: Row {
                width: parent.width
                spacing: Style.space(8)
                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(14)
                  height: Style.space(14)
                  radius: Style.space(3)
                  color: host.barMode === modelData.mode ? Commons.Color.accent : "transparent"
                  border.width: 1.5
                  border.color: host.barMode === modelData.mode ? Commons.Color.accent : Commons.Color.muted
                  MouseArea {
                    anchors.fill: parent
                    onClicked: host.persistSettings({ barMode: modelData.mode })
                  }
                }
                Text {
                  textFormat: Text.PlainText
                  anchors.verticalCenter: parent.verticalCenter
                  text: modelData.label
                  color: Commons.Color.foreground
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.body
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
                color: host.barTooltips ? Commons.Color.accent : "transparent"
                border.width: 1.5
                border.color: host.barTooltips ? Commons.Color.accent : Commons.Color.muted
                MouseArea {
                  anchors.fill: parent
                  onClicked: host.persistSettings({ barTooltips: !host.barTooltips })
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Bar tooltips"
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
                color: host.barSensorIcons ? Commons.Color.accent : "transparent"
                border.width: 1.5
                border.color: host.barSensorIcons ? Commons.Color.accent : Commons.Color.muted
                MouseArea {
                  anchors.fill: parent
                  onClicked: host.persistSettings({ barSensorIcons: !host.barSensorIcons })
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Sensor icons"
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
                color: host.barIconsPerCategory ? Commons.Color.accent : "transparent"
                border.width: 1.5
                border.color: host.barIconsPerCategory ? Commons.Color.accent : Commons.Color.muted
                MouseArea {
                  anchors.fill: parent
                  onClicked: {
                    var on = !host.barIconsPerCategory
                    if (on && !host.barSensorIcons)
                      host.persistSettings({ barIconsPerCategory: true, barSensorIcons: true })
                    else
                      host.persistSettings({ barIconsPerCategory: on })
                  }
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "One icon per category"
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
                color: host.barLabels ? Commons.Color.accent : "transparent"
                border.width: 1.5
                border.color: host.barLabels ? Commons.Color.accent : Commons.Color.muted
                MouseArea {
                  anchors.fill: parent
                  onClicked: host.persistSettings({ barLabels: !host.barLabels })
                }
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
            // C5: All/None — every sensor in the bar, or none.
            Row {
              width: parent.width
              spacing: Style.space(10)
              Repeater {
                model: ["All", "None"]
                delegate: Text {
                  textFormat: Text.PlainText
                  text: modelData
                  color: Commons.Color.accent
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
                            color: visIndex >= 0 && visIndex < host.activeBarSensors.length - 1
                              ? Commons.Color.foreground : Commons.Color.muted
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
                            border.color: Commons.Color.muted
                            color: "transparent"
                          }
                          Text {
                            anchors.centerIn: parent
                            text: "\u2191"
                            color: visIndex > 0 ? Commons.Color.foreground : Commons.Color.muted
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
                        color: Commons.Color.foreground
                        font.family: host.bar.fontFamily
                        font.pixelSize: Style.font.body
                      }
                      TextField {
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
          }
          // ---------- Tab 4: sensor ranges & colours ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 3

            Text {
              width: parent.width
              topPadding: Style.space(10)
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "Choose a min and max per sensor — graphs and colours follow this range. Empty fields use the sensor's default range (shown as placeholders). Click a swatch to set the sensor's colour."
              color: Commons.Color.muted
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            Row {
              spacing: Style.space(10)
              Button {
                text: "Reset ranges"
                tooltipText: "Reset all ranges to defaults"
                onClicked: host.resetSensorRanges()
              }
              Button {
                text: "Reset colours"
                tooltipText: "Reset all colours to defaults"
                onClicked: host.resetSensorColors()
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "THRESHOLD ALERTS"
              color: Commons.Color.accent
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Row {
              width: parent.width
              spacing: Style.space(16)
              Column {
                spacing: Style.space(2)
                Text {
                  textFormat: Text.PlainText
                  text: "Disk alert (%)"
                  color: Commons.Color.muted
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                TextField {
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
              }
              Column {
                spacing: Style.space(2)
                Text {
                  textFormat: Text.PlainText
                  text: "RAM alert (%)"
                  color: Commons.Color.muted
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                TextField {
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
              }
              Column {
                spacing: Style.space(2)
                Text {
                  textFormat: Text.PlainText
                  text: "Temp alarm (% of range)"
                  color: Commons.Color.muted
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                TextField {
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
              }
              Column {
                spacing: Style.space(2)
                Text {
                  textFormat: Text.PlainText
                  text: "Fan alarm (RPM, low)"
                  color: Commons.Color.muted
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                TextField {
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
              }
            }
            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "0 turns an alarm off. Temperature (CPU/GPU/RAM/Extra): alerts when the value rises above X% of the sensor's range maximum — an early warning below the 100% alert. Fan: alerts when a spinning fan drops below X RPM."
              color: Commons.Color.muted
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              textFormat: Text.PlainText
              text: "GRADUAL COLOURING"
              color: Commons.Color.accent
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Row {
              width: parent.width
              spacing: Style.space(8)
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(14)
                height: Style.space(14)
                radius: Style.space(3)
                color: host.graphRedline ? Commons.Color.accent : "transparent"
                border.width: 1.5
                border.color: host.graphRedline ? Commons.Color.accent : Commons.Color.muted
                MouseArea {
                  anchors.fill: parent
                  onClicked: host.persistSettings({ graphRedline: !host.graphRedline })
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Red fade at graph top"
                color: Commons.Color.foreground
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.body
              }
            }

            // C5: All/None for the Gradual and Auto tick columns.
            Row {
              width: parent.width
              spacing: Style.space(14)
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Gradual:"
                color: Commons.Color.muted
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              Repeater {
                model: ["All", "None"]
                delegate: Text {
                  textFormat: Text.PlainText
                  text: modelData
                  color: Commons.Color.accent
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: host.setAllGradual(modelData === "All")
                  }
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Auto:"
                color: Commons.Color.muted
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              Repeater {
                model: ["All", "None"]
                delegate: Text {
                  textFormat: Text.PlainText
                  text: modelData
                  color: Commons.Color.accent
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: host.setAllAutoRanges(modelData === "All")
                  }
                }
              }
            }

            Repeater {
              model: host.rangesGroups || []
              delegate: Column {
                width: parent.width
                spacing: Style.space(1)
                // Section header, compact: a tight rule above every section
                // but the first, then the section title with the user's
                // rename applied (sectionTitle). Kept small so the whole
                // list fits without scrolling.
                Item {
                  visible: index > 0
                  width: parent.width
                  height: index > 0 ? Style.space(12) : 0
                  Rectangle {
                    y: Style.space(6)
                    width: parent.width - Style.space(10)
                    height: Style.space(2)
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: Commons.Color.muted
                    opacity: 0.4
                  }
                }
                Row {
                  width: parent.width
                  height: Style.space(16)
                  spacing: Style.space(8)
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: host.sectionTitle(modelData.name)
                    color: Commons.Color.muted
                    font.family: host.bar.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                  }
                }
                Repeater {
                  model: modelData.sensors
                  delegate: Row {
                    id: rangeRow
                    property string sensorKey: modelData.key
                    width: parent.width
                    spacing: Style.space(6)
                    // Typing destroys the fields' one-way text bindings, so a
                    // Reset (or any settings persist) must refresh them
                    // explicitly — otherwise stale values linger and a blur
                    // re-saves them (CODE-REVIEW R2-5).
                    Connections {
                      target: host
                      function onPaintRevisionChanged() {
                        // R3-6: never overwrite a field the user is typing in.
                        if (rangeMinF.activeFocus || rangeMaxF.activeFocus) return
                        var r = host.rangeOf(rangeRow.sensorKey)
                        rangeMinF.text = r ? String(r.min) : ""
                        rangeMaxF.text = r ? String(r.max) : ""
                      }
                    }
                    // Gradual-colouring tick first, like the Window-tab rows
                    // (explained by the GRADUAL COLOURING heading above).
                    Rectangle {
                      anchors.verticalCenter: parent.verticalCenter
                      width: Style.space(14)
                      height: Style.space(14)
                      radius: Style.space(3)
                      color: host.gradualOff(rangeRow.sensorKey) ? "transparent" : Commons.Color.accent
                      border.width: 1.5
                      border.color: host.gradualOff(rangeRow.sensorKey) ? Commons.Color.muted : Commons.Color.accent
                      MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: host.setGradualColorOff(rangeRow.sensorKey, !host.gradualOff(rangeRow.sensorKey))
                      }
                    }
                    Text {
                      width: Style.space(104)
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: modelData.name || modelData.short
                      elide: Text.ElideRight
                      color: Commons.Color.foreground
                      font.family: host.bar.fontFamily
                      font.pixelSize: Style.font.bodySmall
                    }
                    TextField {
                      id: rangeMinF
                      // Wide enough for five-digit values (fan RPM etc.) plus the
                      // control's 10px side paddings without clipping; tight
                      // vertical padding keeps the grouped list scroll-free.
                      width: Style.space(64)
                      verticalPadding: Style.space(1)
                      anchors.verticalCenter: parent.verticalCenter
                      text: { var r = host.rangeOf(modelData.key); return r ? String(r.min) : "" }
                      placeholderText: String(host.defaultRangeOf(modelData.key).min)
                      // Only apply on a REAL edit: onEditingFinished also
                      // fires when the popup closes and the field loses focus,
                      // and setSensorRange would strip the row's Auto tick.
                      // Empty text = "use the default": drop the saved range.
                      onEditingFinished: {
                        var cur = host.rangeOf(modelData.key)
                        // R3-5: the suppress check compares against the SAVED
                        // range, not the effective one — under Auto the
                        // effective max is the live session peak, so retyping
                        // the displayed peak was suppressed and couldn't pin.
                        var saved = host.sensorRanges[modelData.key] || null
                        if (rangeMinF.text.trim() === "") {
                          if (cur !== null) host.clearSensorRange(modelData.key)
                          return
                        }
                        var v = parseFloat(rangeMinF.text)
                        // Only suppress when a SAVED range already holds this
                        // value (R2-6) — comparing against the default silently
                        // dropped edits equal to it.
                        if (!isNaN(v) && !(saved !== null && v === saved.min)) {
                          // A blank Max field means "use the default", not NaN:
                          // fall back to the current (or default) max so editing
                          // only Min saves a range instead of deleting it (and
                          // stripping the Auto tick) via setSensorRange's
                          // !(hi > lo) branch. Mirrors the Max field's fallback.
                          var maxV = parseFloat(rangeMaxF.text)
                          if (isNaN(maxV)) maxV = cur ? cur.max : host.defaultRangeOf(modelData.key).max
                          host.setSensorRange(modelData.key, v, maxV)
                        }
                      }
                    }
                    TextField {
                      id: rangeMaxF
                      width: Style.space(64)
                      verticalPadding: Style.space(1)
                      anchors.verticalCenter: parent.verticalCenter
                      text: { var r = host.rangeOf(modelData.key); return r ? String(r.max) : "" }
                      placeholderText: String(host.defaultRangeOf(modelData.key).max)
                      // Only apply on a REAL edit (see rangeMinF above);
                      // empty text drops the saved range back to default.
                      onEditingFinished: {
                        var cur = host.rangeOf(modelData.key)
                        // R3-5: saved range for the suppress check (see Min).
                        var saved = host.sensorRanges[modelData.key] || null
                        if (rangeMaxF.text.trim() === "") {
                          if (cur !== null) host.clearSensorRange(modelData.key)
                          return
                        }
                        var v = parseFloat(rangeMaxF.text)
                        // Same R2-6 rule as Min: a typed Max equal to the
                        // default max must still save, so the saved range is
                        // shown/kept and can be edited later.
                        if (!isNaN(v) && !(saved !== null && v === saved.max)) {
                          // Same as the Min field: a blank Min means "use the
                          // default", not 0 — fall back to the current (or
                          // default) min so editing only Max doesn't silently
                          // reset the lower bound to 0.
                          var minV = parseFloat(rangeMinF.text)
                          if (isNaN(minV)) minV = cur ? cur.min : host.defaultRangeOf(modelData.key).min
                          host.setSensorRange(modelData.key, minV, v)
                        }
                      }
                    }
                    // Unit the fields are in (°C, %, RPM, MB/s, …) — fixed
                    // width keeps the Auto ticks and swatches aligned.
                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      width: Style.space(34)
                      text: host.rangeUnitOf(modelData.key)
                      color: Commons.Color.foreground
                      font.family: host.bar.fontFamily
                      font.pixelSize: Style.font.bodySmall
                    }
                    Row {
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(4)
                      // Auto-max tick: while on, the max field chases the
                      // highest value seen (explained by the AUTO note above).
                      Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: "Auto"
                        color: host.autoOn(rangeRow.sensorKey) ? Commons.Color.accent : Commons.Color.muted
                        font.family: host.bar.fontFamily
                        font.pixelSize: Style.font.bodySmall
                      }
                      Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.space(14)
                        height: Style.space(14)
                        radius: Style.space(3)
                        color: host.autoOn(rangeRow.sensorKey) ? Commons.Color.accent : "transparent"
                        border.width: 1.5
                        border.color: host.autoOn(rangeRow.sensorKey) ? Commons.Color.accent : Commons.Color.muted
                        MouseArea {
                          anchors.fill: parent
                          cursorShape: Qt.PointingHandCursor
                          onClicked: host.setAutoRange(rangeRow.sensorKey, !host.autoOn(rangeRow.sensorKey))
                        }
                      }
                    }
                    Row {
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(3)
                      Repeater {
                        model: ["#7aa2f7", "#9ece6a", "#e0af68", "#bb9af7", "#7dcfff", "#f7768e", "#ff9e64", "#2ac3de", "#c0caf5", "#9aa5ce", "#565f89", "#e5c07b"]
                        delegate: Rectangle {
                          property string hex: modelData
                          width: Style.space(13)
                          height: Style.space(13)
                          radius: Style.space(3)
                          color: hex
                          border.width: host.rangeColor(rangeRow.sensorKey) === hex ? 2 : 0
                          border.color: Commons.Color.foreground
                          MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: host.setSensorColor(rangeRow.sensorKey, hex)
                          }
                        }
                      }
                    }
                  }
                }
              }
            }
          }

          // ---------- Tab 5: case diagram layout ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 4

            Text {
              width: parent.width
              topPadding: Style.space(10)
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "Which build the CASE tab draws. Both layouts follow your bindings and Ranges-tab colours; the Ridge layout's two GPU fans are separate channels (gpu-fan-1 / gpu-fan-2)."
              color: Commons.Color.muted
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            Text {
              width: parent.width
              visible: !host.showCaseDiagram
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "The CASE tab is hidden — enable \"Show case diagram tab (CASE)\" in the Window tab."
              color: Commons.Color.accent
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Row {
              width: parent.width
              spacing: Style.space(8)
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(14)
                height: Style.space(14)
                radius: Style.space(3)
                color: host.caseDiagramLayout === "king95" ? Commons.Color.accent : "transparent"
                border.width: 1.5
                border.color: host.caseDiagramLayout === "king95" ? Commons.Color.accent : Commons.Color.muted
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: host.persistSettings({ caseDiagramLayout: "king95" })
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Montech KING 95 PRO (water-cooled)"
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
                color: host.caseDiagramLayout === "ridge" ? Commons.Color.accent : "transparent"
                border.width: 1.5
                border.color: host.caseDiagramLayout === "ridge" ? Commons.Color.accent : Commons.Color.muted
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: host.persistSettings({ caseDiagramLayout: "ridge" })
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Fractal Ridge (air-cooled, GPU on top riser)"
                color: Commons.Color.foreground
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.body
              }
            }

            Text {
              width: parent.width
              topPadding: Style.space(10)
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "Pick which sensor feeds each readout in the case diagram. CPU and GPU temps default to their usual sensors; every other readout shows the sensor feeding it automatically and stays hidden in the diagram until you assign it one here. Choosing “no sensor” turns a readout off."
              color: Commons.Color.muted
              font.family: host.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            Repeater {
              model: settingsPanel.caseSensorRows
              Row {
                width: parent.width
                spacing: Style.space(8)
                Text {
                  width: Style.space(170)
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  // Hard-coded role label from caseSensorRows — the left
                  // column never derives names from bindings or renames.
                  text: modelData.label
                  color: Commons.Color.foreground
                  font.family: host.bar.fontFamily
                  font.pixelSize: Style.font.body
                  elide: Text.ElideRight
                }
                FlatDropdown {
                  width: parent.width - Style.space(170) - Style.space(8)
                  rowHeight: Style.space(20)
                  showLabel: false
                  placeholderText: "select sensor"
                  // R9-1: every Case row whose diagram element hides without
                  // an explicit binding gets the "no sensor" escape hatch —
                  // that's all rows except CPU/GPU temp, whose elements always
                  // show via their default (boundVal).
                  options: (modelData.target === "cpu-temp" || modelData.target === "gpu-temp")
                           ? host.caseSensorOptions
                           : host.caseSensorOptionsWithBlank
                  // boundKey falls back to the target's automatic default, so
                  // the trigger shows the effective sensor even before a pick.
                  value: host.boundKey(modelData.target)
                  onChanged: function(v) { host.setBinding(modelData.target, v) }
                }
              }
            }
          }
        }
        }
      }
    }
}
