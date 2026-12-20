import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
  id: stage
  readonly property var spec: JSON.parse(Quickshell.env("SCENE"))
  readonly property bool compare: spec.type === "compare"
  readonly property bool cover: spec.type === "cover"
  property double start: 0
  property real time: 0
  PanelWindow {
    anchors { left: true; top: true; right: true; bottom: true }
    WlrLayershell.layer: WlrLayer.Background
    exclusionMode: ExclusionMode.Ignore
    Backdrop {
      anchors.fill: parent
      comparison: stage.compare
      showPlanet: stage.compare || stage.cover || !!story.item?.planet
    }
    Loader {
      anchors.fill: parent
      active: stage.compare
      sourceComponent: Comparison { scene: stage.spec }
    }
  }
  Loader {
    id: demo
    active: !stage.compare
    sourceComponent: DemoDock { scene: stage.spec }
  }
  PanelWindow {
    color: "transparent"
    anchors { left: true; top: true; right: true; bottom: true }
    WlrLayershell.layer: WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    Loader {
      id: story
      anchors.fill: parent
      active: !!demo.item
      sourceComponent: stage.cover ? still : stage.spec.type === "tailscale" ? sharing : moving
      Component { id: still; Item {
        Headline { label: stage.spec.label; cues: [[0,stage.spec.title,stage.spec.accent]] }
      } }
      Component { id: sharing; Sharing { panel: demo.item; time: stage.time } }
      Component { id: moving; Moving { panel: demo.item; time: stage.time } }
    }
  }
  Timer {
    running: true
    interval: 800
    onTriggered: {
      if (stage.cover || stage.compare) {
        console.log("STAGE_OK")
        console.log("STAGE_READY", Date.now(), 0)
      } else {
        story.item.prepare()
        stage.start = Date.now()+450
        console.log("STAGE_READY", stage.start, story.item.duration)
      }
    }
  }
  FrameAnimation {
    running: stage.start > 0
    onTriggered: stage.time = Math.max(0, (Date.now()-stage.start)/1000)
  }
}
