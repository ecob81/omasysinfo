import QtQuick
import qs.Commons

// One horizontally scrollable column of the process table (Program /
// Command / User): a column of one process field, flickable by drag
// anywhere in it, plus the mini scrollbar along the top that appears
// while hovering. The three scrollable columns were identical copies
// of this machinery; one component keeps the look, hover behaviour
// and drag handling in sync.
//
// host = the Panel root (procRows, palProcText, bar.fontFamily, chip
// colours). field = which process field the rows show ("name",
// "command", "user"). Width is set by the caller; height follows the
// rows.
Item {
  id: column

  property var host: null
  property string field: "name"

  // Inside a Row a plain Item's height stays 0 unless bound (positioners
  // default to their implicit size, Items do not) — the Flickable would
  // clip to nothing. implicitHeight feeds the Row's own height.
  implicitHeight: rowsCol.implicitHeight
  height: rowsCol.implicitHeight

  Flickable {
    id: scroll
    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.HorizontalFlick
    interactive: contentWidth > width
    contentWidth: rowsCol.implicitWidth

    Column {
      id: rowsCol
      spacing: Style.space(4)
      // Blank strip reserved at the top so the mini scrollbar can sit
      // over it (inside the column) instead of floating above it,
      // where the hover detector could not reach it.
      Item {
        width: 1
        height: 5
      }
      Repeater {
        model: column.host.procRows
        delegate: Text {
          textFormat: Text.PlainText
          height: Style.space(16)
          text: modelData[column.field]
          color: column.host.palProcText
          font.family: column.host.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
  }

  // Column hover detector. A HoverHandler, not a MouseArea:
  // Omarchy's CursorSurface contract forbids reading a MouseArea's
  // containsMouse for hover state (and a NoButton MouseArea's
  // containsMouse is unreliable anyway). margin: 8 reaches up into
  // the 8px gap so the bar strip counts as "hovering the column". It
  // does not block the bar's own MouseArea (blocking defaults to
  // false), so dragging the handle still works.
  HoverHandler {
    id: colHover
    margin: 8
  }

  // Mini scrollbar along the top of the column, shown while hovering
  // the column (or dragging the handle). Sibling of the Flickable —
  // children would scroll with the content.
  Item {
    id: bar
    x: 0
    // Sits over the blank strip reserved at the top of the column
    // content, so it never covers a process name and stays inside the
    // column's hovered region.
    y: 0
    width: parent.width
    height: 7
    // The column HoverHandler's margin does not reliably cover this
    // strip (it sits above the column's tracked bounds), so the bar
    // carries its own hover detector. OR-ing both keeps it visible
    // while the cursor is on the column OR on the bar itself, so the
    // handle can be grabbed and dragged.
    visible: (colHover.hovered || barHover.hovered || barMa.pressed)
             && scroll.contentWidth > scroll.width
    HoverHandler {
      id: barHover
      margin: 4
    }
    Rectangle {
      anchors.fill: parent
      radius: 4
      color: column.host.uiChipFill
    }
    Rectangle {
      id: handle
      width: Math.max(24, parent.width * scroll.width / scroll.contentWidth)
      height: parent.height
      radius: 4
      x: (parent.width - width) * (scroll.contentX
           / Math.max(1, scroll.contentWidth - scroll.width))
      color: column.host.uiChipBorder
    }
    MouseArea {
      id: barMa
      anchors.fill: parent
      property real grabX: 0
      property real grabPos: 0
      onPressed: function(mouse) {
        // Clicking the track jumps the handle to the cursor.
        var span = bar.width - handle.width
        if (mouse.x < handle.x || mouse.x > handle.x + handle.width) {
          var frac = span > 0 ? (mouse.x - handle.width / 2) / span : 0
          scroll.contentX = Math.min(
            scroll.contentWidth - scroll.width,
            Math.max(0, frac * (scroll.contentWidth - scroll.width)))
        }
        grabX = mouse.x
        grabPos = scroll.contentX
      }
      onPositionChanged: function(mouse) { if (pressed) {
        var span = bar.width - handle.width
        if (span > 0)
          scroll.contentX = Math.min(
            scroll.contentWidth - scroll.width,
            Math.max(0, grabPos + (mouse.x - grabX)
              * (scroll.contentWidth - scroll.width) / span))
      } }
    }
  }
}