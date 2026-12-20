import QtQuick

Item {
  id: pointer
  required property real time
  required property var path
  property var clicks: []
  property bool held: false
  readonly property point pos: {
    let i = 0
    while (i+1 < path.length && time >= path[i+1][0]) i++
    const a = path[i], b = path[i+1]
    if (!b) return Qt.point(a[1],a[2])
    let f = Math.max(0,(time-a[0])/(b[0]-a[0]))
    f = f*f*f*(10+f*(-15+6*f))
    return Qt.point(a[1]+(b[1]-a[1])*f, a[2]+(b[2]-a[2])*f - (b[3]||0)*Math.sin(Math.PI*f))
  }
  x: pos.x
  y: pos.y
  z: 20
  Repeater {
    model: pointer.clicks
    Rectangle {
      readonly property real t: (pointer.time-modelData)/.44
      visible: t >= 0 && t < 1
      width: visible ? 10 + 48*t*(2-t) : 0
      height: width
      x: -width/2
      y: x
      radius: width/2
      border.width: 1.6
      border.color: "#ffc985"
      color: "#28ffaf58"
      opacity: 1-t
    }
  }
  Image {
    width: 30; height: 35
    x: -4; y: -4
    rotation: -7
    transformOrigin: Item.TopLeft
    scale: pointer.held ? .88 : 1
    Behavior on scale { NumberAnimation { duration: 85 } }
    sourceSize: Qt.size(90,105)
    source: "data:image/svg+xml;utf8," + encodeURIComponent(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 30 35">' +
      '<path d="M4 4L5.5 25.5 11 20.5 14.5 29.5 18.5 27.5 14.7 19H22Z" ' +
      'stroke-linejoin="round" stroke="#031629" stroke-width="1.7" fill="' +
      (pointer.held ? "#ffb673" : "#fffdf6") + '"/></svg>')
  }
}
