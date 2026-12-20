import QtQuick

Canvas {
  id: guide
  required property real startX
  property real startY: 158
  required property real endX
  property color tone: "#67e2d4"
  anchors.fill: parent
  onStartXChanged: requestPaint()
  onEndXChanged: requestPaint()
  onToneChanged: requestPaint()
  onPaint: {
    const c = getContext("2d")
    c.reset()
    const y = 228
    const bend = Math.max(startX, endX-82)
    c.beginPath()
    c.moveTo(startX,startY)
    c.lineTo(bend,startY)
    c.bezierCurveTo(endX-32,startY,endX,startY+18,endX,y)
    const ink = c.createLinearGradient(startX,startY,endX,y)
    ink.addColorStop(0,Qt.rgba(tone.r,tone.g,tone.b,.38))
    ink.addColorStop(1,tone)
    c.strokeStyle = ink
    c.lineWidth = 1.5
    c.stroke()
    c.beginPath()
    c.moveTo(endX-6,y-7); c.lineTo(endX,y+1); c.lineTo(endX+6,y-7)
    c.strokeStyle = tone
    c.lineWidth = 2
    c.lineCap = "round"
    c.lineJoin = "round"
    c.stroke()
  }
}
