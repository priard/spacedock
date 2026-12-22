import QtQuick
import QtTest
import Quickshell
import Quickshell.Hyprland
import qs.Commons as Commons
import "Model.js" as Model

Rectangle {
  id: scene
  width: 480
  height: 64
  color: Commons.Color.background

  component Output: QtObject {
    property string name
    property int id: name === "DP-1" ? 0 : 1
    property int width: 1920
    property int height: 1080
    property real scale: 1
    property list<string> blockers: ["WINDOWED", "CANDIDATE"]
    readonly property var lastIpcObject: ({ solitaryBlockedBy: blockers, dpmsStatus: true })
  }
  Output { id: a; name: "DP-1" }
  Output { id: b; name: "DP-2" }

  QtObject {
    id: panel
    property int iconSize: 36
    property int iconOffset: 2
    property bool vertical: false
    property int inwardX: 0
    property int inwardY: -1
    property int popOrigin: Item.Bottom
    property int slotSize: 48
    property int cellSize: 42
    property int cellWidth: cellSize
    property int cellHeight: slotSize
    property bool shown: true
    property bool obscured: false
    property bool outputOff: false
    property bool dragging: false
    property var monitor: a
    property real pixelScale: 1
    property bool animateFold: false
    property bool folded: true
    property var fit: ({ rows: { minimized: { count: 10, folded: folded } }, size: iconSize, side: 3,
                         gap: 4, cardPad: 3 })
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

    function cards() {
      const row = group.children.find(c => c instanceof DockRow)
      return row.children.filter(c => c.hasFrame !== undefined)
    }

    function childImage(parent) {
      for (const child of parent.children) {
        if (child instanceof Image && child.source.toString().startsWith("itemgrabber:")) return child
        const found = childImage(child)
        if (found) return found
      }
      return null
    }

    function loaded(n) {
      return !Hyprland.views && cards().filter(c => c.hasFrame).length === n
    }

    function checkAppearance(tile) {
      const card = childImage(tile).parent
      const corner = card.mapToItem(scene, 0, 0)
      const centre = card.mapToItem(scene, card.width / 2, card.height / 2)
      dockObj.config = { hover: "none" }
      mouseMove(scene, scene.width - 1, scene.height - 1)
      tryCompare(tile, "hovered", false)
      const resting = grabImage(scene)
      mouseMove(tile, tile.width / 2, tile.height / 2)
      tryCompare(tile, "hovered", true)
      verify(resting.equals(grabImage(scene)), "Hover disabled should leave the entire card unchanged")

      // The black background shows through the antialiased corner, but
      // the white top edge is already straight two pixels in.
      if (card.GraphicsInfo.api === GraphicsInfo.Software)
        compare(resting.pixel(corner.x, corner.y), Commons.Color.foreground)
      else
        verify(resting.red(corner.x, corner.y) < 255)
      compare(resting.pixel(corner.x + 2, corner.y), Commons.Color.foreground)
      compare(resting.pixel(centre.x, centre.y), Qt.rgba(1, 0, 0, 1))
      Commons.Style.cornerRadius = 0
      verify(!card.layer.enabled)
      compare(grabImage(scene).pixel(corner.x, corner.y), Commons.Color.foreground)
      Commons.Style.cornerRadius = 8
      dockObj.config = { hover: "scale" }
      tryCompare(card.parent, "scale", 1.15)
      dockObj.config = { hover: "lift" }
      tryCompare(card.parent, "scale", 1)
      verify(card.parent.lift > 0)
      dockObj.config = { hover: "glow" }
      tryCompare(card.parent, "lift", 0)
      verify(tile.children.some(c => c instanceof Loader && c.item && Qt.colorEqual(c.item.color, dockObj.ink.accent)))
      mouseMove(scene, scene.width - 1, scene.height - 1)
      dockObj.config = { hover: "scale" }
    }

    function test_safety() {
      Quickshell.screens = [a, b]
      Hyprland.monitors = { values: [a, b] }
      // 10 minimized windows: capped at Model.MINIMIZED_THUMBS (8), never streaming live.
      const windows = Array.from({ length: 10 }, (_, i) => ({
        key: "app" + i, ws: 0, minimized: true, originWs: 1,
        address: "0x" + (i + 10).toString(16), monitor: i % 2 ? b : a,
        size: i % 2 ? [900, 1600] : [3840, 2160], title: "Win " + i, toplevel: {portrait: i % 2 === 1}
      }))
      dockObj.minimizedWindows = windows.slice(0, 1)
      verify(group.readyToCheck)
      waitUntil(() => Hyprland.query && Hyprland.query.running)
      compare(Hyprland.views, 0)
      compare(Hyprland.frames, 0)

      // Adding windows never tears down a valid snapshot. A new approval
      // is required only for the new entries, including a reused address.
      reply(true, true)
      waitUntil(() => loaded(1))
      const first = cards()[0].snapshot
      compare(Hyprland.frames, 1)
      const image = childImage(cards()[0])
      verify(image.sourceSize.width <= Model.MINIMIZED_THUMB_SIZE)
      verify(image.sourceSize.height <= Model.MINIMIZED_THUMB_SIZE)
      compare(image.fillMode, Image.PreserveAspectCrop)
      compare(image.width, 36)
      compare(image.height, 23)
      dockObj.minimizedWindows = [Object.assign({}, windows[0], {size:[480, 1200]}), windows[1]]
      waitUntil(() => Hyprland.query.running)
      compare(cards()[0].snapshot, first)
      reply(true, true)
      waitUntil(() => loaded(2))
      const portrait = childImage(cards()[1])
      verify(portrait.sourceSize.height > portrait.sourceSize.width)
      compare(portrait.width, image.width)
      compare(portrait.height, image.height)
      compare(portrait.fillMode, Image.PreserveAspectCrop)
      verify(portrait.parent.clip)
      compare(Hyprland.frames, 2)
      dockObj.minimizedWindows = windows
      waitUntil(() => Hyprland.query.running)
      reply(true, true)
      waitUntil(() => loaded(3))
      compare(cards()[0].snapshot, first)
      compare(Hyprland.frames, 3)
      dockObj.minimizedWindows = windows.slice().reverse()
      compare(Object.keys(group.sources).length, Model.MINIMIZED_THUMBS)
      compare(cards()[0].snapshot, first)
      panel.folded = false
      waitUntil(() => loaded(Model.MINIMIZED_THUMBS))
      checkAppearance(cards()[0])
      compare(Hyprland.frames, Model.MINIMIZED_THUMBS)
      verify(cards().slice(8).every(c => !c.snapshot))
      panel.folded = true
      wait(35)
      verify(loaded(Model.MINIMIZED_THUMBS))
      panel.folded = false
      wait(35)
      compare(Hyprland.frames, Model.MINIMIZED_THUMBS)
      compare(cards()[0].snapshot, first)
      const second = cards()[1].snapshot
      dockObj.minimizedWindows = windows.map((w, i) => i ? w : Object.assign({}, w, {toplevel:{}}))
      waitUntil(() => Hyprland.query.running)
      compare(cards()[0].snapshot, null)
      compare(cards()[1].snapshot, second)
      reply(true, true)
      waitUntil(() => loaded(Model.MINIMIZED_THUMBS))
      verify(cards()[0].snapshot !== first)
      compare(Hyprland.frames, Model.MINIMIZED_THUMBS + 1)
      compare(Hyprland.peakViews, 1)

      // Only DP-1 awake: the four eligible tiles on DP-1 may stay.
      waitUntil(() => Hyprland.query.running)
      reply(true, false)
      waitUntil(() => loaded(4))
      verify(cards().every((c,i) => !!c.snapshot === (i < 8 && i % 2 === 0)))

      // Both awake after a DPMS event: captures up to MINIMIZED_THUMBS (8), single shot only.
      Hyprland.rawEvent({ name: "dpms" })
      waitUntil(() => loaded(0) && Hyprland.query && Hyprland.query.running)
      var beforeFrames = Hyprland.frames
      reply(true, true)
      waitUntil(() => loaded(Model.MINIMIZED_THUMBS) && Hyprland.frames === beforeFrames + Model.MINIMIZED_THUMBS)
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
      waitUntil(() => loaded(0))
      waitUntil(() => Hyprland.query.running)
      reply(true, true)
      waitUntil(() => loaded(Model.MINIMIZED_THUMBS))
      waitUntil(() => Hyprland.query.running)
      waitUntil(() => loaded(0), 2500)
      reply(true, true, 1)
      dockObj.config = { hover: "scale", minimizedPreviews: false }
      compare(group.request, null)
      dockObj.config = { hover: "scale", minimizedPreviews: true }
      waitUntil(() => Hyprland.query.running)
      reply(true, true)
      waitUntil(() => loaded(Model.MINIMIZED_THUMBS))

      // A cached lock on either output revokes even the other output's frames.
      b.blockers = ["LOCK"]
      waitUntil(() => loaded(0))
      compare(group.request, null)
      b.blockers = []
      waitUntil(() => Hyprland.query.running)
      compare(Hyprland.views, 0)
      reply(true, true)
      waitUntil(() => loaded(Model.MINIMIZED_THUMBS))

      // Session lock immediately releases all ScreencopyView instances.
      dockObj.sessionLocked = true
      waitUntil(() => loaded(0))
      dockObj.sessionLocked = false
      waitUntil(() => Hyprland.query && Hyprland.query.running)
      reply(true, true)
      waitUntil(() => loaded(Model.MINIMIZED_THUMBS))

      // Display sleep / auto-hide / monitor disconnect releases immediately.
      dockObj.displayAwake = false
      waitUntil(() => loaded(0))
      dockObj.displayAwake = true
      waitUntil(() => Hyprland.query && Hyprland.query.running)
      reply(true, true)
      waitUntil(() => loaded(Model.MINIMIZED_THUMBS))

      panel.shown = false
      waitUntil(() => loaded(0))
      panel.shown = true
      waitUntil(() => Hyprland.query && Hyprland.query.running)
      reply(true, true)
      waitUntil(() => loaded(Model.MINIMIZED_THUMBS))

      // A stalled source times out, lets its neighbour through, and then
      // receives at most one retry. Locking cancels even an in-flight grab.
      const stalled = Object.assign({}, windows[0], {toplevel:{stall:true}})
      const beforeStall = Hyprland.frames
      dockObj.minimizedWindows = [stalled, Object.assign({}, windows[1], {toplevel:{}})]
      waitUntil(() => Hyprland.query.running)
      reply(true, true)
      waitUntil(() => cards()[1].hasFrame && Hyprland.frames === beforeStall + 3)
      verify(!cards()[0].snapshot && !!group.captureJob)
      dockObj.sessionLocked = true
      waitUntil(() => loaded(0))
      compare(group.captureJob, null)
      dockObj.sessionLocked = false
      waitUntil(() => Hyprland.query.running)
      reply(true, true)
      waitUntil(() => Hyprland.views === 1)
      panel.monitor = null
      waitUntil(() => loaded(0))
      dockObj.minimizedWindows = []
    }
  }
}
