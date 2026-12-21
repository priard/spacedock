import QtQuick
import Quickshell
import "Dock" as Dock

ShellRoot {
  Dock.Spacedock {
    id: dock
    shell: QtObject {
      property QtObject appLibrary: QtObject { function iconSource(icon) { return "" } }
    }
  }
  Timer {
    running: true
    repeat: true
    interval: 50
    property int step: 0
    onTriggered: {
      const collector = dock.children.find(i => i.objectName === "tailnetRead")
      const store = dock.children.find(i => i instanceof Dock.ConfigStore)
      if (!store?.loaded || store.request || store.hasPending()) return
      if (step === 0) {
        if (dock.agentService || collector.item || dock.tailnet.devices.length) throw Error("not initially off")
        dock.setOption("tailnet", true)
        dock.setOption("agentStatus", true)
        step++
      } else if (step === 1) {
        if (!dock.agentService || !dock.tailnet.devices.length) return
        if (collector.item || dock.tailnet.devices[0].name !== "local") throw Error("raw response retained")
        dock.reportAgent("fixture", "working", "20")
        if (!dock.agentService.agents.fixture) throw Error("missing agent report")
        dock.setOption("agentStatus", false)
        dock.setOption("tailnet", false)
        step++
      } else {
        if (dock.agentService || collector.item || dock.tailnet.devices.length) throw Error("data retained")
        console.log("SPACEDOCK_POPUPS_OK")
        Qt.quit()
      }
    }
  }
}
