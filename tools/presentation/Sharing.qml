import QtQuick
import "Dock/Model.js" as Model

Item {
  id: film
  required property var panel
  required property real time
  readonly property real duration: 12.6
  readonly property bool planet: false
  property real mark: 0
  property int drops: 0
  readonly property bool folder: time >= 6.5 && time < 12.25
  readonly property real t: folder ? time - 6.5 : time >= 12.25 ? time - 12.25 : time
  readonly property string name: folder ? "Orbit" : "Launch.png"
  readonly property real target: mark + (folder ? 2 : 1)*panel.cellSize
  readonly property bool held: t >= .94 && t < 4.26
  readonly property bool delivered: t >= 4.26

  function prepare() { mark = panel.center(panel.group()) }
  onTimeChanged: {
    if (t < 1.85 || t > 4.6 || (folder ? drops > 1 : drops > 0)) return
    const here = panel.local(mouse.x, mouse.y)
    if (mouse.y < panel.midY - panel.slotSize/2) return
    const paths = [panel.dock.expandPath() + "/" + name]
    panel.trackFileDrop(here,paths)
    if (t < 4.26) return
    const owner = panel.dropOwner
    if (!owner || !panel.dropSlot || panel.dropSlot.key !== owner.key() || !owner.submit(paths)) return
    panel.clearFileDrop()
    drops++
    if (panel.sent.join() === "macos/Launch.png,android/Orbit") console.log("STAGE_OK")
  }

  Headline {
    id: heading
    label: film.panel.scene.label
    time: film.time
    limit: 306
    cues: film.panel.scene.cues
  }
  Guide {
    startX: heading.endX
    endX: film.mark; startY: 181
    opacity: film.t < 1.26 ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 180 } }
  }

  // The card represents a drag source outside the plugin. Leave the dock's
  // own recipient highlight, scale and folded group unobstructed.
  Item {
    id: file
    readonly property real pickup: Math.max(0,Math.min(1,(film.t-.94)/.38))
    readonly property real lift: pickup*pickup*(3-2*pickup)
    readonly property real shrink: Math.max(0,Math.min(1,(film.t-4.26)/.22))
    x: (1-lift)*464 + lift*(mouse.x - 18*(1-shrink))
    y: (1-lift)*90 + lift*(mouse.y - 53*(1-shrink))
    scale: (1-.4*lift)*(1-shrink)
    rotation: -6*lift
    visible: !film.delivered || shrink < 1
    opacity: film.time < .4 ? 1 : Math.min(1,(film.t+.01)*6)
    Rectangle {
      visible: !film.folder
      anchors.centerIn: parent
      width: 126; height: 83; radius: 5
      color: "#fff1da"
      Image {
        anchors.fill: parent; anchors.margins: 3
        source: "assets/launch.webp"
        fillMode: Image.PreserveAspectCrop
        horizontalAlignment: Image.AlignRight
      }
    }
    Image {
      visible: film.folder
      anchors.centerIn: parent
      width: 120; height: 86
      source: "data:image/svg+xml;utf8," + encodeURIComponent(Model.folderArt("", {
        accent:"#61dacf",end:"#3fb4be",background:"#142037",paper:"#ffbd84",
        mark:"#ffffff",shadow:"#0e1828",edge:"none",radius:8
      },true))
    }
    Text {
      textFormat: Text.PlainText
      anchors.horizontalCenter: parent.horizontalCenter
      y: 48; text: film.name
      font { family: "Inter"; pixelSize: 17; weight: 600 }
      color: "#fff1da"; opacity: 1-file.lift
    }
  }

  // A transfer illustration in the caption area, outside the real dock.
  Item {
    x: 482; y: 116
    opacity: film.delivered ? Math.min(1,(film.t-4.3)*5,(film.folder?5.75:6.5)*6-film.t*6) : 0
    scale: .85+.15*opacity
    Image {
      anchors.horizontalCenter: parent.horizontalCenter
      y: -64; width: 111; height: 80
      source: film.panel.dock.deviceIconSource(film.folder ? "android" : "macos")
    }
    Rectangle {
      x: 31; y: -14; width: 31; height: 31; radius: 16
      color: heading.mint
      border.width: 2; border.color: "#0a1c30"
      Text { textFormat: Text.PlainText; anchors.centerIn: parent; text: "✓"; color: "#0a1c30"; font { pixelSize: 20; bold: true } }
    }
    Text {
      textFormat: Text.PlainText
      anchors.horizontalCenter: parent.horizontalCenter
      y: 30; text: film.folder ? "Orbit.zip" : "Launch.png"
      font { family: "Inter"; pixelSize: 20; weight: 620 }
      color: heading.paper
    }
  }
  Pointer {
    id: mouse
    time: film.t
    held: film.held
    clicks: [.92,4.24]
    opacity: film.time >= 12.25 ? 0 : Math.max(0,Math.min(1,(time-.18)*4,(4.95-time)*4))
    path: [[0,350,196],[.86,478,106,12],[1.13,478,106],[2.28,film.mark,film.panel.midY],
           [2.89,film.mark,film.panel.midY],[3.83,film.target,film.panel.midY,4],
           [4.44,film.target,film.panel.midY],[5.06,film.target-42,330]]
  }
}
