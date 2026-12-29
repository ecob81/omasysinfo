import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "appearance"
import "settings"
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

    // Theme-coloured card backdrop: covers the shell KeyboardPanel's own
    // card surface (which uses the OS theme) so the settings popup uses the
    // selected appearance theme's background and border.
    Rectangle {
      readonly property Item card: parent ? parent.parent : null
      readonly property var spec: card ? card.borderSpec : null
      readonly property int borderW: spec
        ? Math.max(1, Border.top(spec), Border.right(spec), Border.bottom(spec), Border.left(spec))
        : 1
      z: -1
      anchors.fill: parent
      anchors.leftMargin: card ? -card.contentLeftInset : 0
      anchors.rightMargin: card ? -card.contentRightInset : 0
      anchors.topMargin: card ? -card.contentTopInset : 0
      anchors.bottomMargin: card ? -card.contentBottomInset : 0
      radius: Style.cornerRadius
      color: host ? host.uiBackground : "transparent"
      border.width: borderW
      border.color: host ? host.uiBorder : "transparent"
    }

    property var settingsTabs: [
      { id: "sensors", label: "Sensors" },
      { id: "window", label: "Window" },
      { id: "bar", label: "Bar" },
      { id: "ranges", label: "Ranges" },
      { id: "alerts", label: "Alerts" },
      { id: "appearance", label: "Appearance" },
      { id: "case", label: "Case" }
    ]
    property int settingsTabIndex: 0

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
        color: host.uiBand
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
              color: settingsTab.active ? host.uiBackground : "transparent"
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
                color: settingsTab.active ? host.uiForeground : host.blendColor(host.uiMuted, host.uiForeground, 0.5)
                font.family: host.bar.fontFamily
                font.pixelSize: Style.font.body
                font.bold: settingsTab.active
              }
            }
          }
        }
      }

      // Hints toggle — right end of the band; gates the heading tooltips.
      Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(14)
          height: Style.space(14)
          radius: Style.space(3)
          color: host.hintsEnabled ? host.uiAccent : "transparent"
          border.width: 1.5
          border.color: host.hintsEnabled ? host.uiAccent : host.uiMuted
          MouseArea {
            anchors.fill: parent
            onClicked: host.persistSettings({ hintsEnabled: !host.hintsEnabled })
          }
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: "Hints"
          color: host.uiMuted
          font.family: host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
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
          SensorsTab {
            host: settingsPanel.host
            visible: settingsPanel.settingsTabIndex === 0
          }

          // ---------- Tab 2: dashboard bindings and names ----------
          WindowTab {
            host: settingsPanel.host
            visible: settingsPanel.settingsTabIndex === 1
          }

          // ---------- Tab 3: bar sensors and names ----------
          BarTab {
            host: settingsPanel.host
            visible: settingsPanel.settingsTabIndex === 2
          }
          // ---------- Tab 4: sensor ranges ----------
          RangesTab {
            host: settingsPanel.host
            visible: settingsPanel.settingsTabIndex === 3
          }

          // ---------- Tab 5: alert thresholds and behaviour ----------
          AlertsTab {
            host: settingsPanel.host
            visible: settingsPanel.settingsTabIndex === 4
          }

          // ---------- Tab 6: Appearance ----------
          // Base palette mode + per-role and per-sensor colour overrides
          // (moved here from the Ranges tab; docs/IMPROVEMENTS.md C8).
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 5

            AppearanceTab {
              width: parent.width
              host: settingsPanel.host
            }
          }

          // ---------- Tab 7: case diagram layout ----------
          CaseTab {
            host: settingsPanel.host
            visible: settingsPanel.settingsTabIndex === 6
          }
        }
        }
      }
    }
}
