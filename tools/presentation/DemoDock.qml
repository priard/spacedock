import QtQuick
import Quickshell
import Quickshell.Wayland
import "Dock" as Dock
import "Dock/Model.js" as Model

// Only the visual components are instantiated. This scene owns the app list,
// display, file recipients and window handles. No Spacedock services run.
Dock.DockWindow {
  id: panel
  required property var scene
  property var options: scene
  property int active: scene.active
  property var pins: ({})
  property var sent: []
  property var moved: []
  property var clients: [].concat(...scene.apps.map((apps, i) => apps.map((key, j) => ({
    key, ws: i + 1, focused: i + 1 === active && !j,
    address: "0x" + (100 * (i + 1) + j), toplevel: { title: j ? "Rings.mp4" : "Launch.png" },
    at: [8 * j, 0], size: [8, 9]
  }))))
  exclusionMode: ExclusionMode.Ignore
  exclusiveZone: -1
  margins.bottom: 44
  readonly property real midY: screen.height - margins.bottom - edgeGap - dockThickness/2
  function local(x, y) { return Qt.point(x, y - screen.height + margins.bottom + height) }
  function locate(test, root = contentItem) {
    if (test(root)) return root
    for (const child of root.children) {
      const match = locate(test, child)
      if (match) return match
    }
    return null
  }
  function space(n) { return locate(item => item instanceof Dock.Section && item.ws === n) }
  function center(item) { return item.mapToItem(contentItem, item.width/2, 0).x }
  function icon(key) { return locate(item => item instanceof Dock.AppIcon && item.key === key) }
  function group() { return locate(item => item instanceof Dock.TailnetGroup) }

  dock: QtObject {
    readonly property var config: Model.normalizeConfig({
      iconSize: panel.options.size, density: panel.options.density || "compact", menuButton: "hidden",
      tailnet: scene.type === "tailscale", shelf: false, folders: [], trash: false, drives: false,
      collapseSingle: !!panel.options.foldSingle, autohide: "off", blur: false, hover: "none"
    })
    readonly property var monitorBlocks: ({})
    readonly property var windows: panel.clients
    readonly property var shelf: []
    readonly property var driveFolders: []
    readonly property bool blurWanted: false
    readonly property bool reordering: false
    readonly property bool animates: true
    readonly property int radius: 12
    readonly property color fill: "#a6285260"
    readonly property var ink: ({ text:"#cdd6ee", accent:"#4dd6c8", warning:"#f0a060" })
    readonly property var layouts: ({})
    readonly property var urgent: ({})
    readonly property var tailnet: ({ devices: config.tailnet ? ["linux", "macos", "android"].map(os =>
      ({ os, name:os, id:os, dns:os + ".example", canSend:true })) : [] })
    signal reorderStarted()
    signal reorderFinished(var path)
    function sectionsFor() { return Model.buildSections(panel.pins, windows, panel.active, panel.scene.apps.length) }
    function iconFor(key) { return "file://" + Quickshell.env("XDG_CACHE_HOME") + "/spacedock/icons/papercraft/" + key + ".svg" }
    function glyphSource(key) { return iconFor(key) }
    function t(key) { return key }
    function duration(ms) { return ms }
    function agentSummary() { return Model.EMPTY_AGENT }
    function agentState() { return "" }
    function itemsAgentState() { return "" }
    function itemsUrgent() { return false }
    function pinnedAt(key) { return Model.pinTarget(panel.pins, key) }
    function expandPath() { return Quickshell.env("HOME") }
    function deviceIconSource(os) {
      return "data:image/svg+xml;utf8," + encodeURIComponent(Model.deviceArt(Model.osGlyph(os), {
        accent: ink.accent, background: "#1a2234", radius: 8, glyphFont: "JetBrainsMono Nerd Font"
      }))
    }
    function sendTo(peer, paths) { panel.sent = panel.sent.concat([peer.os + "/" + paths[0].split("/").pop()]) }
    function drop(key, from, target) {
      const move = Model.pinMove(key, from, target, windows)
      const list = Model.trackPinMoves(windows, new Map(), 0, move).send
      panel.moved = list.map(w => w.address)
      panel.pins = Model.placePin(panel.pins, key, target)
      panel.clients = windows.map(w => list.includes(w) ? Object.assign({}, w, {ws:Number(target)}) : w)
    }
  }
}
