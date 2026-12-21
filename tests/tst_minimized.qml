import QtQuick
import QtTest
import Quickshell
import Quickshell.Hyprland
import "Model.js" as Model

Item {
  component Output: QtObject {
    property string name
    property int id: name === "DP-1" ? 0 : 1
    property int width: 1920
    property int height: 1080
    property real scale: 1
    property var lastIpcObject: ({ solitaryBlockedBy: [], dpmsStatus: true })
  }
  Output { id: a; name: "DP-1" }
  Output { id: b; name: "DP-2" }

  QtObject {
    id: panel
    property int iconSize: 36
    property bool vertical: false
    property int inwardX: 0
    property int inwardY: -1
    property int popOrigin: Item.Bottom
    property int slotSize: 48
    property int iconGap: 0
    property bool shown: true
    property bool obscured: false
    property bool outputOff: false
    property bool dragging: false
    property var monitor: a
    property var fit: ({ minimized: 12, slot: 48, iconGap: 0, splitGap: 3 })
    property var dock: dockObj
    property int monitorWs: 1
    function hoverIcon() {}
    function openMinimizedMenu() {}
  }

  QtObject {
    id: dockObj
    property var config: ({ hover: "scale" })
    property var ink: ({ text: "white", accent: "blue" })
    property bool displayAwake: true
    property bool sessionLocked: false
    property var minimizedWindows: []
    function duration() { return 0 }
    function iconFor() { return "" }
    function nameFor(k) { return k }
    function restoreMinimized() {}
  }

  MinimizedGroup { id: group; dockWindow: panel }

  TestCase {
    name: "MinimizedThumbs"
    when: windowShown

    function waitUntil(fn, timeout = 2000) {
      const deadline = Date.now() + timeout
      while (!fn() && Date.now() < deadline) wait(5)
      verify(fn())
    }

    function reply(dockAwake, otherAwake, code = 0, blockers = []) {
      const query = Hyprland.query
      query.running = false
      query.stdout.text = JSON.stringify([
        { name: "DP-1", id: 0, solitaryBlockedBy: [], dpmsStatus: dockAwake },
        { name: "DP-2", id: 1, solitaryBlockedBy: blockers, dpmsStatus: otherAwake }
      ])
      query.exited(code, 0)
    }

    function test_safety() {
      Quickshell.screens = [a, b]
      Hyprland.monitors = { values: [a, b] }
      // 10 minimized windows: capped at Model.MINIMIZED_THUMBS (8), never streaming live.
      dockObj.minimizedWindows = Array.from({ length: 10 }, (_, i) => ({
        key: "app" + i, ws: 0, minimized: true, originWs: 1,
        address: "0x" + (i + 10).toString(16), monitor: i % 2 ? b : a,
        size: [1200, 800], title: "Win " + i, toplevel: {}
      }))
      waitUntil(() => Hyprland.query && Hyprland.query.running)
      compare(Hyprland.views, 0)
      compare(Hyprland.frames, 0)

      // Only DP-1 awake: only the 4 eligible tiles on DP-1 capture, 0 on asleep DP-2.
      reply(true, false)
      waitUntil(() => Hyprland.views === 4 && Hyprland.frames === 4)
      compare(Hyprland.liveCount, 0)

      // Both awake after a DPMS event: captures up to MINIMIZED_THUMBS (8), single shot only.
      Hyprland.rawEvent({ name: "dpms" })
      waitUntil(() => Hyprland.views === 0 && Hyprland.query && Hyprland.query.running)
      var beforeFrames = Hyprland.frames
      reply(true, true)
      waitUntil(() => Hyprland.views === Model.MINIMIZED_THUMBS && Hyprland.frames === beforeFrames + Model.MINIMIZED_THUMBS)
      compare(Hyprland.liveCount, 0)

      // No busy polling or new frames before renewal.
      var idleQueries = Hyprland.queries
      var idleFrames = Hyprland.frames
      wait(120)
      compare(Hyprland.queries, idleQueries)
      compare(Hyprland.frames, idleFrames)

      waitUntil(() => Hyprland.query.running)
      reply(true, true)
      wait(50)
      compare(Hyprland.frames, idleFrames)
      // Overlay API still says unlocked. Neither LOCK nor an unanswered
      // request may leave a previous frame on screen, even without DPMS.
      waitUntil(() => Hyprland.query.running)
      reply(true, true, 0, ["LOCK"])
      waitUntil(() => Hyprland.views === 0)
      waitUntil(() => Hyprland.query.running)
      reply(true, true)
      waitUntil(() => Hyprland.views === Model.MINIMIZED_THUMBS)
      waitUntil(() => Hyprland.query.running)
      waitUntil(() => Hyprland.views === 0, 2500)
      reply(true, true, 1)
      dockObj.config = { hover: "scale", minimizedPreviews: false }
      compare(group.request, null)
      dockObj.config = { hover: "scale", minimizedPreviews: true }
      waitUntil(() => Hyprland.query.running)
      reply(true, true)
      waitUntil(() => Hyprland.views === Model.MINIMIZED_THUMBS)

      // Session lock immediately releases all ScreencopyView instances.
      dockObj.sessionLocked = true
      waitUntil(() => Hyprland.views === 0)
      dockObj.sessionLocked = false
      waitUntil(() => Hyprland.query && Hyprland.query.running)
      reply(true, true)
      waitUntil(() => Hyprland.views === Model.MINIMIZED_THUMBS)

      // Display sleep / auto-hide / monitor disconnect releases immediately.
      dockObj.displayAwake = false
      waitUntil(() => Hyprland.views === 0)
      dockObj.displayAwake = true
      waitUntil(() => Hyprland.query && Hyprland.query.running)
      reply(true, true)
      waitUntil(() => Hyprland.views === Model.MINIMIZED_THUMBS)

      panel.shown = false
      waitUntil(() => Hyprland.views === 0)
      panel.shown = true
      waitUntil(() => Hyprland.query && Hyprland.query.running)
      reply(true, true)
      waitUntil(() => Hyprland.views === Model.MINIMIZED_THUMBS)

      panel.monitor = null
      waitUntil(() => Hyprland.views === 0)
      dockObj.minimizedWindows = []
    }
  }
}
