import QtQuick

// Usage bar whose gradient is anchored to the full track and clipped to the
// filled fraction. A short fill stays green; orange and red only appear as
// the fill approaches the top.
Item {
  id: root

  property real value: 0
  property color startColor: "#9ece6a"
  property color midColor: "#e0af68"
  property color endColor: "#f7768e"
  property color trackColor: "transparent"
  property real radius: 3

  readonly property real _value: {
    var v = Number(root.value)
    return isFinite(v) ? Math.max(0, Math.min(1, v)) : 0
  }

  implicitHeight: 6

  Rectangle {
    id: track
    anchors.fill: parent
    radius: root.radius
    color: root.trackColor
  }

  Item {
    id: fill
    width: track.width * root._value
    height: track.height
    clip: true

    Rectangle {
      width: track.width
      height: track.height
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: root.startColor }
        GradientStop { position: 0.6; color: root.startColor }
        GradientStop { position: 0.75; color: root.midColor }
        GradientStop { position: 0.9; color: root.endColor }
        GradientStop { position: 1.0; color: root.endColor }
      }
    }
  }
}
