import QtQuick

Item {
  property bool comparison: false
  property bool showPlanet: true
  Image { anchors.fill: parent; source: "assets/nebula.webp" }
  Canvas {
    anchors.fill: parent
    onPaint: {
      const c = getContext("2d")
      c.reset()
      let seed = 7530
      function rand() { seed = (seed * 48271) % 2147483647; return seed / 2147483647 }
      for (let i = 0; i < (comparison ? 1000 : 438); i++) {
        const x = rand()*width, y = rand()*height, r = Math.pow(rand(),6)
        c.beginPath()
        c.fillStyle = Qt.rgba(.76+.22*rand(),.88,.96,.08+r*.54)
        c.arc(x,y,.19+.43*r,0,Math.PI*2)
        c.fill()
      }
      c.translate(width*.79,height*.39)
      c.rotate(-.295)
      for (let i = 0; i < 3; i++) {
        c.beginPath()
        c.strokeStyle = Qt.rgba(.65,.84,.97,i ? .094 : .16)
        c.lineWidth = comparison ? .85 : .55
        const x = width*(.70+i*.05), y = height*(.43+i*.066)
        c.ellipse(-x,-y,x*2,y*2)
        c.stroke()
      }
    }
  }
  Image {
    width: comparison ? 444 : 274
    height: width*1410/2400
    x: parent.width - width - (comparison ? 10 : 24)
    y: comparison ? -13 : 27
    source: "assets/planet.webp"
    opacity: showPlanet ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 160 } }
  }
}
