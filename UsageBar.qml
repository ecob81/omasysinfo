import QtQuick

// Usage bar whose gradient is anchored to the full track and clipped to the
// filled fraction, following the section range-gradient bands: start colour
// held to 70 %, then mid (75 %), mid2 (85 %) and end (95 %) — the same
// 70-80 / 80-90 / 90-100 % bands the readouts and graphs use.
Item {
  id: root

  property real value: 0
  property color startColor: "#9ece6a"
  property color midColor: "#e0af68"
  property color mid2Color: root.endColor
  property color endColor: "#f7768e"
  // Global gradient band starts as fractions (host.rangeGradientBands / 100):
  // start held to band1, mid at the band1-band2 centre, mid2 at the band2-
  // band3 centre, end at the band3-100 % centre.
  property real band1: 0.70
  property real band2: 0.80
  property real band3: 0.90
  readonly property real _c1: (band1 + band2) / 2
  readonly property real _c2: (band2 + band3) / 2
  readonly property real _c3: (band3 + 1) / 2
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
        GradientStop { position: root.band1; color: root.startColor }
        GradientStop { position: root._c1; color: root.midColor }
        GradientStop { position: root._c2; color: root.mid2Color }
        GradientStop { position: root._c3; color: root.endColor }
        GradientStop { position: 1.0; color: root.endColor }
      }
    }
  }
}
