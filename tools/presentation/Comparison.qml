import QtQuick

Item {
  id: comparison
  required property var scene
  Headline {
    wide: true
    limit: 775
    label: comparison.scene.label
    cues: [[0,comparison.scene.title,""]]
  }
  Repeater {
    model: comparison.scene.rows
    delegate: Item {
      required property var modelData
      required property int index
      DemoDock {
        id: row
        scene: comparison.scene
        options: modelData
        margins.bottom: 720 - 292 - 162*index - Math.round(dockThickness/2) - edgeGap
      }
      Row {
        x: Math.round((comparison.width-width)/2)
        y: 212+162*index
        spacing: 12
        component Detail: Text {
          textFormat: Text.PlainText
          font { family:"Inter"; pixelSize:24; weight:540 }
        }
        Detail { text: modelData.label; color:"#fff1da"; font.weight:700 }
        Detail { text: "·  " + row.iconSize + " px icons"; color:"#cde4f0" }
        Detail { visible: !!modelData.foldSingle; text: "·  Single-app workspaces folded"; color: "#cde4f0" }
        Detail { text: "·  " + row.fit.width.toLocaleString(Qt.locale("en_US"),"f",0) + " px wide"; color:"#ffbe83" }
      }
    }
  }
}
