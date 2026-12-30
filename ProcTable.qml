import QtQuick
import QtQuick.Controls as Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Process table — the PROCESSES section of the bar widget, extracted from
// Panel.qml. Same host-property mechanics as CaseDiagram.qml and
// SettingsPopup.qml: everything the Panel owns (sort/filter/selection state,
// actions, palette) is reached through `host`. The kill menu lives here too;
// procMouse popups it into the card window.
Rectangle {
  id: procSec
  property var host: null
  // The Panel reaches the filter field through this alias (procFilterClear
  // and the keyCatcher's blocked check).
  property alias filterInput: procFilterInput

  // On its own tab the section fills the card viewport (flicker's
  // visible height) instead of sizing to the whole list, so the
  // list scrolls inside itself and the header row stays put —
  // same behaviour as the procsInMain box. The page itself has
  // nothing left to scroll, so the header can't drift off-screen.
  // The header/tab bar live above the flickable (in topSection), so
  // only a visible error row is subtracted here — the card window
  // itself is sized to the available space (tabBaseHeight).
  readonly property bool tabMode: host.mainTab === 1 && !host.procsInMain
  implicitHeight: tabMode
    ? Math.max(0, host.cardFlicker.height
        - (host.errorText !== "" || (host.metrics === null && host.opened)
           ? host.cardErrorMeasure.implicitHeight + Style.space(14) : 0))
    : procSecCol.implicitHeight + Style.space(12)
  visible: host.mainTab === 1 || (host.procsInMain && host.mainTab === 0)
  width: parent.width
  color: "transparent"
  Column {
    id: procSecCol
    anchors.fill: parent
    anchors.margins: Style.space(6)
    spacing: Style.space(3)

  Row {
    id: procTitleRow
    // Explicit height: the Row's implicit height fluctuates while the filter
    // field's visible/focus toggles, and re-polishing a Row whose implicit
    // size is still settling logs a polish() loop warning (R4-C2). The two
    // children's implicit heights are stable during polish, so max() of them
    // pins the row without clipping either.
    height: Math.max(procTitleText.implicitHeight, procFilterInput.implicitHeight)
    spacing: Style.space(4)
    Text {
      id: procIcon
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: ""
      color: host.palProcIcon
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
    }
    Text {
      id: procTitleText
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "PROCESSES"
      color: host.palProcTitle
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
    }
    // P10: persistent hint when the sampler could not read some processes'
    // amdgpu fdinfo (hidepid / other users' processes) — their GPU/VRAM
    // columns stay empty. Latched in Panel (procGpuPartial), so it does not
    // flicker between GPU-scan ticks.
    Text {
      id: procGpuHint
      textFormat: Text.PlainText
      visible: host.procGpuPartial
      anchors.verticalCenter: parent.verticalCenter
      text: "· some processes' GPU data unreadable"
      color: host.uiMuted
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
    // Filter field ("/" enters, Esc/Enter exits). While it holds
    // focus the keyCatcher is blocked (see below), so j/k/x type
    // into the filter instead of driving process actions. Uses the
    // shell kit's TextField (qs.Ui) for placeholder + focus styling.
    TextField {
      id: procFilterInput
      visible: host.procFilterActive || host.procFilter !== ""
      anchors.verticalCenter: parent.verticalCenter
      width: 196
      verticalPadding: 3
      foreground: host.uiForeground
      accent: host.uiAccent
      font.pixelSize: Style.font.bodySmall
      placeholderText: "filter…"
      focus: host.procFilterActive
      onTextChanged: {
        host.procFilter = text
        host.refreshProcRows()
      }
      onAccepted: host.procFilterClear()
      Keys.onEscapePressed: function(event) { host.procFilterClear(); event.accepted = true }
      Keys.onTabPressed: function(event) {
        host.procFilterClear(); host.switchPanel(1); event.accepted = true
      }
      Keys.onBacktabPressed: function(event) {
        host.procFilterClear(); host.switchPanel(-1); event.accepted = true
      }
    }
    // Transient kill feedback ("Sending SIGTERM to 1234…"), shown
    // for a few seconds after t/K/Delete or the right-click menu.
    Text {
      id: procStatusText
      textFormat: Text.PlainText
      visible: host.procStatus !== ""
      anchors.verticalCenter: parent.verticalCenter
      text: host.procStatus
      color: host.uiMuted
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
    // Section rule: a line from after the title to the right edge.
    Rectangle {
      width: Math.max(0, parent.width - procIcon.implicitWidth
             - Style.space(4) - procTitleText.implicitWidth
             - (procGpuHint.visible ? procGpuHint.implicitWidth + Style.space(4) : 0)
             - (procStatusText.visible ? procStatusText.implicitWidth + Style.space(4) : 0)
             - Style.space(8))
      height: 2
      anchors.verticalCenter: parent.verticalCenter
      color: host.palRule
    }
  }

  // Sticky column-header row: pinned above the scrolling list so the
  // sort headers stay visible while the rows scroll beneath
  // (btop-style). Widths, spacing and x/width mirror procTable's
  // columns exactly, so every label stays aligned over its column.
  Row {
    id: procHeaderRow
    x: Style.space(4)
    // Keep the designed table width on narrow windows; the outer
    // flicker then provides horizontal scrolling (CODE-REVIEW #15).
    width: Math.max(host.procTableWidth, parent.width) - Style.space(8)
    spacing: Style.space(12)

    Text {
      width: 46
      textFormat: Text.PlainText
      text: "PID" + (host.procSortKey === "pid"
            ? (host.procSortDesc ? " ▾" : " ▴") : "")
      color: host.palProcHeader
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.procHeaderClick("pid")
      }
    }
    Text {
      width: 155.5
      textFormat: Text.PlainText
      text: "Program" + (host.procSortKey === "name"
            ? (host.procSortDesc ? " ▾" : " ▴") : "")
      color: host.palProcHeader
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.procHeaderClick("name")
      }
    }
    Text {
      width: parent.width - 601.5 - 18
      textFormat: Text.PlainText
      text: "Command" + (host.procSortKey === "command"
            ? (host.procSortDesc ? " ▾" : " ▴") : "")
      color: host.palProcHeader
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.procHeaderClick("command")
      }
    }
    Text {
      width: 48
      textFormat: Text.PlainText
      text: "User" + (host.procSortKey === "user"
            ? (host.procSortDesc ? " ▾" : " ▴") : "")
      color: host.palProcHeader
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.procHeaderClick("user")
      }
    }
    Text {
      width: 50
      textFormat: Text.PlainText
      text: "CPU" + (host.procSortKey === "cpu_pct"
            ? (host.procSortDesc ? " ▾" : " ▴") : "")
      color: host.palProcHeader
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.procHeaderClick("cpu_pct")
      }
    }
    Text {
      width: 48
      horizontalAlignment: Text.AlignRight
      textFormat: Text.PlainText
      text: "Mem" + (host.procSortKey === "mem_mib"
            ? (host.procSortDesc ? " ▾" : " ▴") : "")
      color: host.palProcHeader
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.procHeaderClick("mem_mib")
      }
    }
    Text {
      width: 42
      horizontalAlignment: Text.AlignRight
      textFormat: Text.PlainText
      text: "GPU" + (host.procSortKey === "gpu_pct"
            ? (host.procSortDesc ? " ▾" : " ▴") : "")
      color: host.palProcHeader
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.procHeaderClick("gpu_pct")
      }
    }
    Text {
      width: 40
      horizontalAlignment: Text.AlignRight
      textFormat: Text.PlainText
      text: "VRAM" + (host.procSortKey === "vram_mib"
            ? (host.procSortDesc ? " ▾" : " ▴") : "")
      color: host.palProcHeader
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.procHeaderClick("vram_mib")
      }
    }
    Text {
      width: 76
      horizontalAlignment: Text.AlignRight
      textFormat: Text.PlainText
      text: "I/O" + (host.procSortKey === "io_bps"
            ? (host.procSortDesc ? " ▾" : " ▴") : "")
      color: host.palProcHeader
      font.family: host.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.procHeaderClick("io_bps")
      }
    }
  }

  // The table is column-based: every column is one block of rows,
  // so Program/Command/User can each scroll horizontally as a whole
  // — click-drag anywhere in the column or use its mini scrollbar
  // along the top. In the main window the list is capped at
  // procListHeight and scrolls inside this box, keeping the sections
  // below it reachable without page scrolling.
  Flickable {
    id: procScroll
    // 4px of breathing room on each side of the table; the Command
    // column is flexible so the right gap stays exactly 4px. The
    // floor keeps the designed width on narrow windows (#15).
    x: Style.space(4)
    width: Math.max(host.procTableWidth, parent.width) - Style.space(8)
    height: host.procsInMain
      ? Math.min(host.procListHeight, procTable.implicitHeight + Style.space(8))
      : procSec.tabMode
        ? Math.max(Style.space(40), procSecCol.height
            - procTitleRow.implicitHeight - procHeaderRow.implicitHeight
            - Style.space(6) * 2)
        : procTable.implicitHeight + Style.space(8)
    contentHeight: procTable.implicitHeight + Style.space(8)
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    // Hover over the list reveals the vertical bar (see the
    // ScrollBar's opacity binding below).
    HoverHandler {
      id: procListHover
    }
    Controls.ScrollBar.vertical: Controls.ScrollBar {
      id: procVBar
      policy: Controls.ScrollBar.AlwaysOn
      // Hover-only: fade the bar in over the list, out otherwise.
      // `moving` keeps it visible while a flick is in progress.
      opacity: (procListHover.hovered || procScroll.moving) ? 1.0 : 0.0
      // Opaque handle (the default overlay style is too faint here).
      contentItem: Rectangle {
        implicitWidth: 6
        radius: 3
        color: host.uiForeground
        opacity: 0.55
      }
    }

    Row {
      id: procTable
      y: 0
      spacing: Style.space(12)
      width: parent.width

    // ---- PID ----
    Column {
      width: 46
      spacing: Style.space(8)
      Column {
        width: parent.width
        spacing: Style.space(4)
        // Blank strip reserved at the top so these rows stay aligned
        // with the scrollable columns, whose mini scrollbar sits over
        // an identical reserved strip.
        Item {
          width: 1
          height: 5
        }
        Repeater {
          model: host.procRows
          delegate: Text {
            textFormat: Text.PlainText
            width: parent.width
            height: Style.space(16)
            text: modelData.pid
            color: host.palProcText
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }
      }
    }

    // ---- Program (scrolls as a column) ----
    // host: procSec.host, NOT bare `host` — a same-named binding on the
    // right side self-shadows the instance's own property (null), which
    // silently kills the model binding.
    ProcScrollColumn {
      host: procSec.host
      field: "name"
      width: 155.5
    }

    // ---- Command (flexible: absorbs the leftover width so the
    //      table always ends exactly 4px short of the right edge;
    //      601.5 = the other eight columns (505.5) + eight 12px gaps.
    //      The extra -18 reserves a blank column on the right for the
    //      vertical scrollbar, so it sits over blank space, not I/O.
    //      Program is deliberately 5px narrower than Command; together
    //      they keep their combined width.) ----
    ProcScrollColumn {
      host: procSec.host
      field: "command"
      width: parent.width - 601.5 - 18
    }

    // ---- User (scrolls as a column) ----
    ProcScrollColumn {
      host: procSec.host
      field: "user"
      width: 48
    }

    // ---- CPU (left-aligned so it sits close to the User column;
    //      the other numeric columns stay right-aligned against
    //      each other) ----
    Column {
      width: 50
      spacing: Style.space(8)
      Column {
        width: parent.width
        spacing: Style.space(4)
        // Blank strip reserved at the top so these rows stay aligned
        // with the scrollable columns, whose mini scrollbar sits over
        // an identical reserved strip.
        Item {
          width: 1
          height: 5
        }
        Repeater {
          model: host.procRows
          delegate: Text {
            textFormat: Text.PlainText
            width: parent.width
            height: Style.space(16)
            text: modelData.cpu_pct.toFixed(1) + "%"
            color: host.palProcText
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }
      }
    }
    // ---- Mem ----
    Column {
      width: 48
      spacing: Style.space(8)
      Column {
        width: parent.width
        spacing: Style.space(4)
        // Blank strip reserved at the top so these rows stay aligned
        // with the scrollable columns, whose mini scrollbar sits over
        // an identical reserved strip.
        Item {
          width: 1
          height: 5
        }
        Repeater {
          model: host.procRows
          delegate: Text {
            textFormat: Text.PlainText
            width: parent.width
            height: Style.space(16)
            horizontalAlignment: Text.AlignRight
            text: modelData.mem_mib.toFixed(1)
            color: host.palProcText
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }
      }
    }

    // ---- GPU ----
    Column {
      width: 42
      spacing: Style.space(8)
      Column {
        width: parent.width
        spacing: Style.space(4)
        // Blank strip reserved at the top so these rows stay aligned
        // with the scrollable columns, whose mini scrollbar sits over
        // an identical reserved strip.
        Item {
          width: 1
          height: 5
        }
        Repeater {
          model: host.procRows
          delegate: Text {
            textFormat: Text.PlainText
            width: parent.width
            height: Style.space(16)
            horizontalAlignment: Text.AlignRight
            text: modelData.gpu_pct === null ? "—"
              : modelData.gpu_pct.toFixed(1) + "%"
            color: host.palProcText
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }
      }
    }

    // ---- VRAM ----
    Column {
      width: 40
      spacing: Style.space(8)
      Column {
        width: parent.width
        spacing: Style.space(4)
        // Blank strip reserved at the top so these rows stay aligned
        // with the scrollable columns, whose mini scrollbar sits over
        // an identical reserved strip.
        Item {
          width: 1
          height: 5
        }
        Repeater {
          model: host.procRows
          delegate: Text {
            textFormat: Text.PlainText
            width: parent.width
            height: Style.space(16)
            horizontalAlignment: Text.AlignRight
            text: modelData.vram_mib.toFixed(0)
            color: host.palProcText
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }
      }
    }

    // ---- I/O (disk read/write rate; ↓ read, ↑ write) ----
    Column {
      width: 76
      spacing: Style.space(8)
      Column {
        width: parent.width
        spacing: Style.space(4)
        // Blank strip reserved at the top so these rows stay aligned
        // with the scrollable columns, whose mini scrollbar sits over
        // an identical reserved strip.
        Item {
          width: 1
          height: 5
        }
        Repeater {
          model: host.procRows
          delegate: Text {
            textFormat: Text.PlainText
            width: parent.width
            height: Style.space(16)
            horizontalAlignment: Text.AlignRight
            text: ((modelData.read_bps || 0) + (modelData.write_bps || 0)) === 0
                  ? "—"
                  : "↓" + host.fmtRate(modelData.read_bps || 0)
                    + " ↑" + host.fmtRate(modelData.write_bps || 0)
            color: host.palProcText
            font.family: host.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }
      }
    }

    }

  // Selection band behind the active row. The table is
  // column-based, so one full-width band beats eight per-cell
  // backgrounds; the geometry is exact by construction (header
  // height + 8px gap, then Style.space(16) rows at Style.space(4)
  // pitch). Sibling of the
  // table Row inside the Flickable — anchored children break a Row's
  // layout ("Row will not function"), which blanked the whole table.
  Rectangle {
    id: procSelHi
    z: -1
    anchors.left: procTable.left
    anchors.right: procTable.right
    height: Style.space(16)
    visible: host.procSelected >= 0 && host.procRows.length > 0
    // Offset by the reserved top strip (5px spacer + row spacing) so
    // the band lines up with the rows, which start below the strip.
    y: procTable.y + 5 + Style.space(4)
       + host.procSelected * (Style.space(16) + Style.space(4))
    radius: 3
    color: "#2e7aa2f7"
  }

  // Right-click a row for the kill menu. Covers only the row area:
  // the header row above keeps its own sort-click MouseAreas —
  // a MouseArea over them swallows the clicks, and setting
  // accepted=false does not forward the press in Qt 6. Left-button
  // presses on rows are still passed through for column flicks.
  MouseArea {
    id: procMouse
    anchors.left: procTable.left
    anchors.right: procTable.right
    y: procTable.y
    height: Math.max(0, procTable.height)
    z: 1
    // A plain MouseArea does not accept the right button by
    // default; without this the press falls through to the card's
    // click-swallower and dies silently.
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onPressed: function(mouse) {
      // Match the row geometry exactly (delegate height Style.space(16)
      // + Column spacing Style.space(4), below the reserved 5px top
      // strip) — the same formula procSelHi draws the band with. The
      // old pitch used Style.space(6) and no top offset, so the hit
      // index drifted further from the visible row the deeper down the
      // list you clicked, selecting (and right-click-killing) the
      // wrong PID. Style.space() is theme-scaled, so reuse it rather
      // than hardcode pixels.
      var pitch = Style.space(16) + Style.space(4)
      var i = Math.floor((mouse.y - 5 - Style.space(4)) / pitch)
      var hit = i >= 0 && i < host.procRows.length
      if (hit) {
        host.procSelected = i
        host.procSelectedPid = host.procRows[i].pid
      }
      if (mouse.button === Qt.RightButton) {
        if (hit) {
          // Parent the menu to procMouse so it pops up inside the
          // card's window (procMenu is declared in this component,
          // i.e. in the card window — the bar's window renders
          // *under* the card overlay).
          procMenu.popup(procMouse, mouse.x, mouse.y + 4)
        }
      } else {
        // Row already selected above; let the press continue so the
        // list can still be drag-scrolled.
        mouse.accepted = false
      }
    }
  }
  }

  Controls.Menu {
    id: procMenu
    x: 0; y: 0
    Controls.MenuItem {
      text: "Terminate (t)"
      onTriggered: host.procKillRow(host.procSelected, "TERM", "SIGTERM")
    }
    Controls.MenuItem {
      text: "Kill (K)"
      onTriggered: host.procKillRow(host.procSelected, "KILL", "SIGKILL")
    }
  }
}
}
