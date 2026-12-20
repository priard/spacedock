import QtQuick

Item {
  id: title
  required property string label
  required property var cues
  property real time: 0
  property bool wide: false
  property int limit: 324
  property color paper: "#fff1da"
  property color mint: "#67e2d4"
  property color amber: "#ffb673"
  readonly property real endX: x + (lines.count ? lines.itemAt(current).advance : 0) + 14
  readonly property int current: {
    let n = 0
    while (n+1 < cues.length && time >= cues[n+1][0]) n++
    return n
  }
  x: wide ? 60 : 36
  y: 50

  Row {
    x: 2
    spacing: 11
    scale: title.wide ? 1.24 : 1
    transformOrigin: Item.TopLeft
    Row {
      spacing: 4
      Repeater {
        model: ["#ff6035", "#ff9851", "#ffdfa1"]
        Rectangle { width: 6; height: 13; rotation: 23; color: modelData }
      }
    }
    component Label: Text {
      textFormat: Text.PlainText
      font { family: "Inter"; pixelSize: 13; weight: 720; letterSpacing: 1.42 }
      y: -2
    }
    Label { text: "SPACEDOCK"; color: "#ffbe83" }
    Label { text: "/"; color: "#86a4ad"; visible: title.label !== "" }
    Label { text: title.label.toUpperCase(); color: "#d9e7ef" }
  }
  // [time in seconds, first line, second line, optional warm emphasis, optional line width]
  Repeater {
    id: lines
    model: title.cues
    delegate: Item {
      id: beat
      required property var modelData
      required property int index
      readonly property real age: title.time - modelData[0]
      readonly property real remaining: index+1 < title.cues.length ? title.cues[index+1][0]-title.time : 1
      readonly property real enter: index === 0 ? 1 : 1-Math.pow(1-Math.max(0, Math.min(1, (age+.03)/.21)),3)
      readonly property real leave: Math.max(0, Math.min(1, 1-remaining/.12))
      readonly property int size: Math.min(title.wide ? 66 : 48,
        Math.floor((beat.modelData[4] || title.limit)*100 / Math.max(1, measure.width, measureSecond.width)))
      readonly property real advance: second.implicitWidth
      opacity: enter*(1-leave)
      visible: opacity > 0
      y: (1-enter)*11 - leave*7
      TextMetrics {
        id: measure
        font { family: "Inter Display"; pixelSize: 100; weight: 780; letterSpacing: -2.2 }
        text: beat.modelData[1]
      }
      TextMetrics {
        id: measureSecond
        font: measure.font
        text: beat.modelData[2]
      }
      component Line: Text {
        textFormat: Text.PlainText
        font { family: "Inter Display"; pixelSize: beat.size; weight: 780; letterSpacing: -.022*beat.size }
        x: -1
      }
      Line { text: beat.modelData[1]; color: title.paper; y: (title.wide ? 92 : 72) - baselineOffset }
      Line {
        id: second
        text: beat.modelData[2]
        color: beat.modelData[3] ? title.amber : title.mint
        y: 120 - baselineOffset
      }
    }
  }
}
