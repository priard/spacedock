import QtQuick
import Quickshell
import Quickshell.Wayland
import "Dock" as Dock

// Move a real layer-shell dock next to a second surface reserving bar space.
// Everything, including the saved preference, lives on this private output.
ShellRoot {
  id: harness
  readonly property string initial: Quickshell.env("TEST_MODE") === "540x960" ? "right" : "bottom"
  PanelWindow {
    id: bar
    property string position: "top"
    property bool barHidden: false
    property int barSize: 36
    // Like Omarchy, park the hidden bar without destroying its surface.
    margins {
      top: barHidden && position === "top" ? -barSize : 0
      bottom: barHidden && position === "bottom" ? -barSize : 0
      left: barHidden && position === "left" ? -barSize : 0
      right: barHidden && position === "right" ? -barSize : 0
    }
    readonly property bool vertical: position === "left" || position === "right"
    anchors {
      top: position !== "bottom"
      bottom: position !== "top"
      left: position !== "right"
      right: position !== "left"
    }
    implicitWidth: vertical ? barSize : 0
    implicitHeight: vertical ? 0 : barSize
    exclusionMode: barHidden ? ExclusionMode.Ignore : ExclusionMode.Normal
    exclusiveZone: barSize
  }
  Dock.Spacedock {
    id: dock
    shell: QtObject {
      property var bar: harness.barSurface
      property QtObject appLibrary: QtObject { function iconSource(icon) { return "" } }
    }
  }
  readonly property var barSurface: bar

  function find(item, match) {
    if (match(item)) return item
    for (const child of item.children) {
      const result = find(child, match)
      if (result) return result
    }
    return null
  }
  function check(ok, label) { if (!ok) throw Error(label) }
  function loaded(w, match) { return w.contentItem.children.find(i => i instanceof Loader && match(i.item))?.item }
  function onEdge(w, edge) {
    const s = w.screen, side = edge === "left" || edge === "right"
    const size = w.dockExtent + w.tipRoom
    const reserved = !bar.barHidden && side !== bar.vertical ? bar.barSize : 0
    const start = bar.position === "top" || bar.position === "left" ? reserved : 0
    if (w.position !== edge || w.width !== (side ? size : s.width - reserved)
        || w.height !== (side ? s.height - reserved : size)) return false
    check(w.anchors.top === (edge !== "bottom") && w.anchors.bottom === (edge !== "top")
      && w.anchors.left === (edge !== "right") && w.anchors.right === (edge !== "left"), "wrong panel anchors")
    check(w.startInset === start, "incorrect bar offset")
    const body = w.workspaceDrag.parent
    if (w.lengthOf(body) !== w.fit.width || !w.shown || w.visibleExtent !== w.dockExtent) return false
    check(w.along(body) >= 0 && w.along(body) + w.lengthOf(body) <= w.panelLength, "panel clipping")
    const section = w.workspaceDrag.sections.itemAt(0)
    if (!section) return false
    const at = section.mapToItem(w.contentItem, section.width / 2, section.height / 2)
    const x = at.x + (side ? (edge === "right" ? s.width - size : 0) : start)
    const y = at.y + (side ? start : (edge === "bottom" ? s.height - size : 0))
    dock.gridDragMove(s, x, y)
    check(w.dropTarget === section.key, "grid coordinates at " + edge)
    dock.gridDragEnd()
    return true
  }
  Timer {
    running: true
    repeat: true
    interval: 50
    property int step: 0
    property var stale
    onTriggered: {
      const w = dock.dockWindows[0]
      if (!w || !dock.config.folders.length) return
      const panel = dock.children.find(i => i instanceof Loader && i.item instanceof Dock.SettingsPanel)?.item
      const saved = dock.children.find(i => i instanceof Dock.ConfigStore).saved
      const overlay = loaded(w, i => i instanceof Dock.DockOverlay)
      const menu = overlay && loaded(overlay, i => i instanceof Dock.ContextMenu)
      const section = w.workspaceDrag.sections.itemAt(0)
      if (step === 0) {
        if (!onEdge(w, harness.initial)) return
        check(w.exclusiveZone === (dock.config.autohide === "off" ? w.dockExtent : 0), "reserved depth")
        check(!dock.positions.includes("top") && !dock.setOption("position", "top"), "reserved top offered")
        dock.settingsPage = "behavior"
        dock.settingsOpen = true
      } else if (step === 1) {
        if (!panel?.visible) return
        const row = find(panel.contentItem, i => i.option === "position")
        check(row.visible && row.value === harness.initial && row.options.join() === "bottom,left,right", "position controls")
        find(row, i => i.modelData === "left").clicked()
      } else if (step === 2) {
        if (!onEdge(w, "left") || saved.position !== "left") return
        dock.settingsOpen = false
        w.openSettingsMenu(section)
      } else if (step === 3) {
        if (!menu || overlay.height !== w.screen.height) return
        check(w.WlrLayershell.namespace === "spacedock" && overlay.WlrLayershell.namespace === "spacedock-overlay",
          "the wallpaper blur rule must exclude popups")
        check(menu.x === w.dockExtent + w.gap && menu.y >= bar.barSize + w.gap, "side menu clipped")
        const index = w.menuEntries.findIndex(e => !!e.submenu)
        menu.activate(index)
        const choices = w.menuEntries.filter(e => !!e.run)
        check(choices.length === 3 && choices[1].checked, "menu choices")
        stale = choices[1].run
        menu.activate(w.menuEntries.indexOf(choices[2]))
      } else if (step === 4) {
        if (!onEdge(w, "right") || saved.position !== "right") return
        bar.position = "left"
      } else if (step === 5) {
        if (!onEdge(w, "right")) return
        stale()
        check(dock.position === "right" && dock.positions.join() === "top,bottom,right", "stale action")
        dock.setOption("position", "top")
      } else if (step === 6) {
        if (!onEdge(w, "top") || saved.position !== "top") return
        w.openSettingsMenu(section)
      } else if (step === 7) {
        if (!menu || overlay.width !== w.screen.width) return
        check(menu.y === w.dockExtent + w.gap && menu.x >= bar.barSize + w.gap, "top menu clipped")
        bar.position = "top"
      } else if (step === 8) {
        if (!onEdge(w, "bottom")) return
        check(!w.menuOpen && dock.config.position === "top", "conflict overwrote preference or retained menu")
        bar.barHidden = true
      } else if (step === 9) {
        if (!onEdge(w, "top")) return
        check(dock.positions.length === 4 && saved.position === "top", "hidden bar still reserves an edge")
        bar.position = "right"
        bar.barHidden = false
      } else if (step === 10) {
        if (!onEdge(w, "top")) return
        check(!dock.positions.includes("right"), "reserved right offered")
        dock.setOption("position", "left")
        bar.position = "bottom"
      } else if (step === 11) {
        if (!onEdge(w, "left") || saved.position !== "left") return
        check(!dock.positions.includes("bottom"), "reserved bottom offered")
        w.openSettingsMenu(section)
      } else if (step === 12) {
        if (!menu || overlay.height !== w.screen.height) return
        check(menu.x === w.dockExtent + w.gap && menu.y + menu.height <= w.screen.height - bar.barSize - w.gap,
          "bottom bar overlaps side menu")
        console.log("SPACEDOCK_POPUPS_OK")
        Qt.quit()
        return
      }
      step++
    }
  }
}
