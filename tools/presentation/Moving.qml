import QtQuick
import "Dock" as Dock

Item {
  id: film
  required property var panel
  required property real time
  readonly property real duration: 12
  readonly property int preview: time >= 1.24 && time < 4.23 ? 3 : time >= 6.56 && time < 9.79 ? 5 : 0
  readonly property bool planet: preview === 0
  property real source: 0
  property real destination: 0
  readonly property real mid: panel.midY
  property int step: 0
  property bool seenSource: false
  property bool seenTarget: false

  function prepare() {
    source = panel.center(panel.icon("omaview"))
    destination = panel.center(panel.space(5))
  }
  onTimeChanged: {
    if (time > 2 && preview === 3 && popup.layout.length === 2) seenSource = true
    if (time >= 4.33 && step === 0) {
      panel.startDrag("omaview", 3, panel.local(mouse.x, mouse.y))
      step = 1
    }
    if (step === 1) {
      const at = panel.local(mouse.x,mouse.y)
      panel.moveDrag(at)
      if (time >= 5.94) {
        panel.endDrag(at)
        step = 2
      }
    }
    if (time > 7 && preview === 5 && popup.layout.length === 2 &&
        popup.layout.every(tile => panel.moved.includes(tile.address))) seenTarget = true
    if (time >= 9.79 && step === 2) {
      panel.active = 5
      panel.clients = panel.clients.map(w => Object.assign({}, w, {focused:w.ws === 5 && w.at[0] === 0}))
      step = 3
      if (seenSource && seenTarget && panel.moved.length === 2) console.log("STAGE_OK")
    }
    if (time >= 11.31 && step === 3) {
      panel.active = 1
      panel.pins = {}
      panel.clients = panel.clients.map(w => Object.assign({}, w, {
        ws: w.ws === 5 ? 3 : w.ws, focused: w.key === "firefox"
      }))
      step = 4
    }
  }

  Headline {
    id: heading
    label: film.panel.scene.label
    time: film.time
    limit: 237
    cues: film.panel.scene.cues
  }
  Guide {
    startX: heading.endX
    endX: film.time < 4 || film.time >= 11.4 ? film.source : film.destination
    opacity: film.time < 1.05 || (film.time > 4.27 && film.time < 5.96) || film.time >= 11.58 ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 160 } }
  }

  // Use the dock's actual preview layout. The private compositor has no
  // application surfaces, so draw sample content inside the two tile bounds.
  Dock.Preview {
    id: popup
    dockWindow: film.panel
    section: film.preview ? film.panel.space(film.preview) : null
    x: section ? Math.min(film.width-width-10, Math.round(film.panel.center(section) - width/2)) : 0
    y: film.mid - film.panel.dockThickness/2 - height - film.panel.gap
    Repeater {
      model: popup.layout
      delegate: Rectangle {
        required property var modelData
        required property int index
        z: 1
        x: popup.pad + modelData.x
        y: popup.pad + modelData.y
        width: modelData.width
        height: modelData.height
        color: "#101c30"
        clip: true
        Image {
          anchors.fill: parent
          anchors.bottomMargin: 20
          source: index ? "assets/nebula.webp" : "assets/launch.webp"
          fillMode: Image.PreserveAspectCrop
          horizontalAlignment: index ? Image.AlignHCenter : Image.AlignRight
        }
        Image {
          visible: index === 1
          anchors.centerIn: parent
          anchors.verticalCenterOffset: -11
          width: parent.width*(1.46 + .15*Math.sin(1.2*film.time))
          height: width*1410/2400
          source: "assets/planet.webp"
        }
        Rectangle {
          visible: index === 1
          y: parent.height-22; height: 2; width: parent.width
          color: "#364661"
          Rectangle { height: 2; width: parent.width*film.time/12; color: heading.mint }
        }
        Text {
          textFormat: Text.PlainText
          y: parent.height-18; anchors.horizontalCenter: parent.horizontalCenter
          color: "#e5ebfa"
          font { family: "Inter"; pixelSize: 12; weight: 580 }
          text: popup.byAddress[modelData.address]?.toplevel.title || ""
        }
        Rectangle {
          anchors.fill: parent
          color: "transparent"
          border.width: film.time > 9.11 && index === 0 ? 2 : 1
          border.color: border.width === 2 ? heading.mint : "#36cdd6ee"
        }
      }
    }
  }

  Pointer {
    id: mouse
    time: film.time
    held: (time >= 4.21 && time < 5.94) || (time >= 9.67 && time < 9.79)
    clicks: [4.18,5.92,9.66]
    opacity: Math.max(0, Math.min(1,(time-.16)*4,(10.15-time)*4))
    path: [[0,312,318],[.80,film.source,film.mid,18],[4.32,film.source,film.mid],
           [5.66,film.destination,film.mid,59],[6.02,film.destination,film.mid],
           [6.29,film.destination-14,film.mid],[8.65,film.destination-14,film.mid],
           [9.50,410,171,20],[9.81,410,171],[10.23,354,183]]
  }
  // Fade through the backdrop while the example returns to workspace 1.
  Backdrop {
    z: 30
    anchors.fill: parent
    opacity: Math.max(0, Math.min(1,(film.time-11.09)*5,(11.85-film.time)*5))
    visible: opacity > 0
  }
}
