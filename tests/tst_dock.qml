import QtQuick
import QtTest
import Quickshell.Hyprland
import qs.Commons as Commons
import "Model.js" as Model
import "DockFit.js" as Fit

Item {
  width: 1200
  height: 600

  // An internal Qt drag, confined to this offscreen scene.
  Item {
    id: file
    property var urls: ["file:///fixture.txt"]
    Drag.source: file
    Drag.supportedActions: Qt.CopyAction
  }

  QtObject {
    id: fake
    // The geometry below was measured on this appearance, not the shipped one.
    readonly property var look: ({ density: "relaxed", opacity: 100, blur: false, shadow: false, border: true, menuButton: "menu", autohide: "off" })
    function normalize(raw) { return Model.normalizeConfig(Object.assign({}, look, raw)) }
    readonly property var defaults: ({ collapse: false, shelfCollapse: false, tailnetFold: "open",
      folders: [{path:"/one"}, {path:"/two"}, {path:"/three"}], trash: true, trashCount: true })
    property var config: fake.normalize(defaults)
    readonly property var initialPins: ({ shelf:["x","y","z"], "1":["a","b","c","d","e"], "2":["j","k","l"], "12":["m","n"] })
    property var pins: initialPins
    property int activeWs: 1
    property var windows: [{ key: "w", ws: 1 }]
    property var minimizedWindows: []
    property bool displayAwake: true
    property bool sessionLocked: false
    property bool settingsOpen: false
    property string settingsPage: "appearance"
    property bool onboardingVisible: false
    property string onboardingScreen: ""
    readonly property bool onboardingHidden: config.onboardingAutoHid
    property bool omarchyDockActive: false
    function dismissOnboarding() { onboardingVisible = false; lastAction += "dismiss;" }
    function setOmarchyDockMode(mode) { onboardingVisible = false; lastAction += "omarchyDock:" + mode + ";" }
    property var sections: Model.buildSections(pins, windows, activeWs, 5)
    // One screen, whose sections the fixtures set directly.
    property var monitorBlocks: ({})
    function sectionsFor(block, monitorName, monitorWs) { return sections }
    property var shelf: Model.shelfItems(pins, [])
    readonly property var peers: ["A","B","C","D"].map(function(name) {
      return {id: "peer-" + name, name: name, dns: name + ".test", canSend: true}
    })
    property var tailnet: ({devices: peers})
    readonly property var drives: [{ display:"folder", sort:"added", dev:"a", name:"A", path:"/a", disk:"A" }, { display:"folder", sort:"added", dev:"b", name:"B", path:"/b", disk:"B" }]
    property var driveFolders: drives
    property QtObject trash: QtObject {
      property int count: 10
      property string icon
      property bool busy: false
      property var ticket: ({ digest: "fixture" })
      function prepare() {}
      function empty() { fake.lastAction = "deleted" }
      function move(paths) { fake.lastAction = "Trash:" + paths.join(","); return true }
    }
    property var ink: ({ text:"white", accent:"blue", warning:"yellow" })
    property var workspaceInk: ({ text:"black", accent:"red", warning:"yellow" })
    property color workspaceFill: "#ccaaaaaa"
    property var iconPalette: ({ background:"black", accent:"blue" })
    property color fill: "black"
    property color wallpaperTone: "#ded3c0"
    readonly property var backdrop: Model.over(fill, wallpaperTone)
    readonly property bool blurWanted: config.blur && Model.hasBackground(config)
    property int radius: 8
    property bool animates: false
    property bool reordering: false
    property bool fsWatchOk: true
    property var layouts: ({})
    property string lastAction
    property var lastItem
    signal reorderStarted()
    signal reorderFinished(var path)
    signal folderDirty(string dir)
    function duration(ms) { return animates ? Math.round(ms * 0.4) : 0 }
    function sendTo(peer, paths) { lastAction += peer.dns + paths.join(",") }
    function copyText(value) { lastAction = value }
    function probeDrop(key, paths, ws) {
      return { accepted: true, destroy: function() {}, submit: function() { lastAction = ws + "/" + key; return true } }
    }
    function readCtrl() { lastAction = "ctrl;" }
    function drop(key, ws, target) { lastAction += key + " from " + ws + " to " + target }
    function pin(key, target, index) { lastAction = target + "/" + key + "/" + index }
    function copyInto(folder, paths) { lastAction = folder.dev + " " + folder.path + " " + folder.sequence }
    function openFolder(folder) { lastAction = folder.path }
    function addFolder(path, fromDrop) { lastAction = (fromDrop ? "pin:" : "typed:") + path; return true }
    function removeFolder(index) { lastAction = "removed" + config.folders[index].path }
    function itemsAgentState() { return "" }
    function itemsUrgent() { return false }
    property var urgent: ({})
    property var agentData: Model.EMPTY_AGENT
    function agentSummary() { return agentData }
    function agentLogo() { return "" }
    function openAgentRow(row) { lastAction = "thread:" + row.id }
    function iconFor() { return "" }
    function glyphSource() { return "" }
    function deviceIconSource() { return "" }
    function folderIconSource() { return "" }
    function kindIconSource() { return "" }
    function fileIconSource() { return "" }
    function thumbSource() { return "" }
    property int artRadius: 0
    function expandPath(p) { return p }
    function nameFor(key) { return key }
    function t(key, ws, title) { return key === "menu.shelfWindow" ? "[" + ws + "] " + title : key }
    function focusWindow(win) { lastAction = win ? win.ws + "/" + win.address : "missing" }
    function minimizeWindow(win) { lastAction = win ? "min:" + win.ws + "/" + win.address : "missing" }
    function restoreMinimized(win, ws) { lastAction = win ? "restore:" + ws + "/" + win.address : "missing" }
    function closeMinimized(win) { lastAction = win ? "closeMin:" + win.address : "missing" }
    function activateInSection(item, ws) { lastItem = item; lastAction = ws + "/" + item.key }
    function activateOnShelf(item) { lastItem = item; lastAction = "shelf/" + item.key }
    function pinnedAt() { return "" }
    property var singleWindowApps: ({})
    function missingPins(section) { return section.items.filter(i => i.pinned) }
    function activateSpace(section) { lastAction += "go:" + section.id + ";" }
    function startPins(section) { lastAction += "start:" + section.id + ";" }
    function goTo(ws) { lastAction = "go:" + ws; return true }
    function launch(key) { lastAction += "/launch:" + key }
    function bringWindow(win, ws) { lastAction = "bring:" + win.address + ">" + ws }
  }

  DockWindow { id: w; dock: fake; width: 1800 }

  TestCase {
    name: "DockGeometry"
    when: windowShown
    readonly property Item body: w.workspaceDrag.parent
    SignalSpy { id: menuChanges; target: w; signalName: "menuOpenChanged" }

    function waitUntil(fn, timeout = 5000) {
      var deadline = Date.now() + timeout
      while (!fn() && Date.now() < deadline) wait(5)
      verify(fn())
    }
    function init() {
      w.width = 1800
      w.anchorItem = null
      w.centring = 1
      w.openItems = []
      w.hotKey = ""
      fake.config = fake.normalize(fake.defaults)
      fake.pins = fake.initialPins
      fake.activeWs = 1
      fake.windows = [{ key: "w", ws: 1 }]
      fake.shelf = Model.shelfItems(fake.pins, [])
      fake.driveFolders = fake.drives
      fake.tailnet = { devices: fake.peers }
      fake.lastAction = ""
      fake.lastItem = null
      checkGeometry()
      // Replacing peers can leave a newly created Row waiting for polish
      // even when the dock's overall width did not change.
      var group = child(w, item => item instanceof TailnetGroup)
      waitUntil(function() { return device(group, 1).x === w.cellSize })
    }
    function cleanup() {
      w.cancelDrag()
      file.Drag.cancel()
      file.urls = ["file:///fixture.txt"]
      Hyprland.monitors = {values: []}
      w.closeMenu()
      w.closeFolder()
      w.gridEnd()
      fake.animates = false
    }

    function test_blurTracksCard() {
      function configure(overrides) {
        fake.config = fake.normalize(Object.assign({}, fake.defaults,
          { background: "theme", opacity: 36, blur: true }, overrides))
      }
      function checkCard() {
        checkGeometry()
        verify(!!w.blurRegion)
        compare(w.blurRegion.x, body.x)
        compare(w.blurRegion.y, body.y)
        compare(w.blurRegion.width, body.width)
        compare(w.blurRegion.height, body.height)
        // Only the rendered alpha should cut the corners of a filled dock.
        compare(w.blurRegion.radius, 0)
      }
      configure({})
      checkCard()
      w.width = 480
      checkCard()
      configure({blur:false})
      compare(w.blurRegion, null)
      configure({background:"none"})
      compare(w.blurRegion.card, w.activeHighlight)
      compare(w.blurRegion.radius, w.activeHighlight.radius)
      configure({background:"accent", density:"compact"})
      checkCard()
      configure({background:"accent", density:"dense"})
      checkCard()
      configure({opacity:0})
      compare(w.blurRegion.card, w.activeHighlight)
      configure({autohide:"always"})
      compare(w.blurRegion, null)
      configure({})
      checkCard()
    }

    function test_shadowTracksCard() {
      var shadow = findChild(w, "dockShadow")
      verify(!shadow.active)
      const glass = {shadow:true, blur:true, opacity:36, border:false}
      fake.config = fake.normalize(glass)
      fake.fill = Qt.rgba(0.98, 0.99, 1, fake.config.opacity / 100)
      waitUntil(function() { return !!shadow.item })
      const cutoff = Model.blurIgnoreAlpha(body.color.a)
      verify(body.color.a > cutoff)
      for (const density of ["relaxed", "compact", "dense"]) {
        fake.config = fake.normalize(Object.assign({}, glass, {density}))
        checkGeometry()
        compare(w.visibleExtent, body.height + 5)
        compare(w.exclusiveZone, w.visibleExtent)
        compare(shadow.width, body.width)
        compare(shadow.item.radius, body.radius)
        verify(body.radius > 0 && body.antialiasing)
        compare(w.blurRegion.radius, 0)
        const rings = shadow.item.children.filter(item => item instanceof Rectangle)
        compare(rings.length, 4)
        for (const ring of rings) {
          verify(!ring.border.pixelAligned)
          verify(ring.border.color.a < cutoff)
        }
        // A half-covered rounded-corner pixel over the innermost shadow ring
        // must still sit below ignore_alpha so blur never spills a dark rim.
        const midCorner = 0.5 * body.color.a + (1 - 0.5 * body.color.a) * 0.5 * rings[0].border.color.a
        verify(midCorner < cutoff)
      }
      fake.config = fake.normalize(Object.assign({}, glass, {border:true}))
      verify(body.antialiasing)
      verify(body.border.width >= 1)
      // Border color tracks the dock's fill and wallpaper tone.
      const warmBorder = body.border.color
      verify(warmBorder.r > warmBorder.b)
      fake.fill = Qt.rgba(0, 0, 0, 1)
      verify(body.border.color.a === 1 && body.border.color.r > 0.1)
      fake.fill = Qt.rgba(0.98, 0.99, 1, fake.config.opacity / 100)
      // At fractional display scales, every visible divider paints the exact same physical width on integer pixels.
      w.devicePixelRatio = 1.5
      const row = child(body, item => item instanceof DockRow)
      verify(!!row)
      let dividers = 0
      for (const item of row.children) {
        if (!item.visible || item.width !== 1 || !item.children.length) continue
        const stroke = item.children[0]
        const physX = (body.x + row.x + item.x + stroke.x) * 1.5
        verify(Math.abs(physX - Math.round(physX)) < 0.001)
        verify(Math.abs(stroke.width * 1.5 - 2) < 0.001)
        verify(stroke.color.r > stroke.color.b)
        dividers++
      }
      verify(dividers >= 2)
      w.devicePixelRatio = 1
      fake.config = fake.normalize(Object.assign({}, glass, {blur:false}))
      verify(body.antialiasing)
      fake.radius = 0
      verify(!body.antialiasing)
      fake.radius = 8
      fake.config = fake.normalize(glass)
      fake.fill = Qt.rgba(0, 0, 0, 0.36)
      verify(body.antialiasing)
      fake.fill = "transparent"
      compare(shadow.item, null)
      fake.fill = "black"
      verify(shadow.active)
      fake.config = fake.normalize({shadow: "false"})
      verify(!shadow.active)
    }

    function child(parent, match) {
      for (var item of parent.children) {
        if (match(item)) return item
        var found = child(item, match)
        if (found) return found
      }
      return null
    }

    function centre(item) { return item.mapToItem(file.parent, item.width / 2, item.height / 2) }

    function dragTo(item) {
      verify(!!item && item.visible)
      var point = centre(item)
      file.x = point.x
      file.y = point.y
      if (!file.Drag.active) file.Drag.active = true
      wait(10)
      if (!w.dropHover) waitUntil(function() { return w.dropHover }, 200)
      verify(w.dropHover)
    }

    function device(group, n) {
      return child(group, item => item.modelData && item.modelData.id === fake.peers[n].id)
    }

    // A one-pixel movement asks Qt to pick the target again. The new
    // occupant shouldn't inherit the drop while we're in the old slot.
    function nudgeOver(replacement) {
      file.x += 1
      wait(10)
      verify(replacement.visible && replacement.contains(replacement.mapFromItem(file, 0, 0)))
    }

    function test_recipient_data() {
      return [{tag:"800", width:800}, {tag:"1800", width:1800}, {tag:"re-enter", width:1800, retry:true}]
    }
    function test_recipient(data) {
      fake.windows = [{key:"v", ws:1}, {key:"w", ws:1}]
      w.width = data.width
      checkGeometry()
      var group = child(w, i => i instanceof TailnetGroup)
      if (group.collapsed) {
        w.openItem(group)
        checkGeometry()
        wait(30)
      }
      var peer = device(group, 1)
      dragTo(peer)
      verify(peer.dropOk)
      fake.windows = []
      wait(50)
      var next = device(group, 2)
      nudgeOver(next)
      verify(!next.dropOk)
      if (data.retry) {
        dragTo(peer)
        dragTo(next)
        compare(file.Drag.drop(), Qt.CopyAction)
        compare(fake.lastAction, "C.test/fixture.txt")
      } else {
        compare(file.Drag.drop(), Qt.IgnoreAction)
        compare(fake.lastAction, "")
      }
    }

    function test_selectionChangedBeforeDrop() {
      const group = child(w, i => i instanceof TailnetGroup)
      dragTo(device(group, 1))
      file.urls = ["file:///other.txt"]
      compare(file.Drag.drop(), Qt.IgnoreAction)
      compare(fake.lastAction, "")
    }

    function test_partialOverlap_data() { return [{tag:"direct"}, {tag:"nudge", nudge:true}] }
    function test_partialOverlap(data) {
      var group = child(w, i => i instanceof TailnetGroup)
      var peer = device(group, 1)
      var right = peer.mapToItem(file.parent, peer.width, 0).x
      dragTo(peer)
      // C moves over the pointer, but still extends beyond B's old edge.
      w.width -= 2 * Math.round(peer.width * 0.75)
      wait(40)
      var next = device(group, 2)
      verify(next.contains(next.mapFromItem(file, 0, 0)))
      if (data.nudge) nudgeOver(next)
      file.x = right + 1
      wait(40)
      verify(next.contains(next.mapFromItem(file, 0, 0)))
      compare(file.Drag.drop(), Qt.IgnoreAction)
      compare(fake.lastAction, "")
    }

    function test_diskGone_data() { return [{tag:"off"}, {tag:"on", motion:true}] }
    function test_diskGone(data) {
      fake.animates = !!data.motion
      var drive = child(w, i => i instanceof FolderIcon && i.drive && i.folder.dev === "b")
      dragTo(drive)
      verify(drive.dropOver)
      fake.driveFolders = []
      wait(data.motion ? 280 : 40)
      var trash = child(w, i => i instanceof TrashIcon)
      nudgeOver(trash)
      verify(!trash.highlighted)
      compare(file.Drag.drop(), Qt.IgnoreAction)
      compare(fake.lastAction, "")
      dragTo(trash)
      verify(trash.highlighted)
      compare(file.Drag.drop(), Qt.CopyAction)
      compare(fake.lastAction, "Trash:/fixture.txt")
    }

    function test_appReplaced() {
      fake.pins = {"2":["k","l"]}
      fake.windows = [{key:"a", ws:1}, {key:"b", ws:1}]
      w.width = 300
      checkGeometry()
      var app = child(w, i => i instanceof AppIcon && i.key === "a")
      dragTo(app)
      verify(app.dropOk)
      fake.windows = [{key:"c", ws:1}, {key:"b", ws:1}]
      wait(60)
      var replacement = child(w, i => i instanceof AppIcon && i.key === "c")
      nudgeOver(replacement)
      verify(!replacement.dropOk)
      compare(file.Drag.drop(), Qt.IgnoreAction)
      compare(fake.lastAction, "")
    }

    function test_pinFolder_data() {
      return [{tag:"first", empty:true}, {tag:"next"}, {tag:"compact", density:"compact"}, {tag:"dense", density:"dense"},
              {tag:"ordinary file", file:true}, {tag:"changed", changed:true}, {tag:"cancel", cancel:true}]
    }
    function test_pinFolder(data) {
      fake.config = fake.normalize(Object.assign({}, fake.defaults, {
        folders: data.empty ? [] : fake.defaults.folders, density: data.density
      }))
      checkGeometry()
      var check = findChild(w, "folderDropCheck")
      var zone = findChild(w, "pinFolder")
      verify(!zone.visible)
      var app = child(w, i => i instanceof AppIcon && i.key === "a")
      var folder = child(w, i => i instanceof FolderIcon && i.path === "/two")
      var initialWidth = body.width
      file.urls = ["file:///New%20folder%20/"]
      dragTo(data.empty ? app : folder)
      compare(check.command.slice(-2), ["-d", "/New folder "])
      check.exited(data.file ? 1 : 0, 0)
      check.running = false
      compare(zone.visible, !data.file)
      compare(body.width, initialWidth)
      if (data.file) {
        compare(file.Drag.drop(), Qt.CopyAction)
        verify(fake.lastAction.includes("/two"))
        return
      }
      dragTo(zone)
      verify(zone.selected && !app.dropOver && (!folder || !folder.dropOver))
      if (data.changed) file.urls = ["file:///something-else"]
      if (data.cancel) file.Drag.cancel()
      else compare(file.Drag.drop(), data.changed ? Qt.IgnoreAction : Qt.CopyAction)
      compare(fake.lastAction, data.changed || data.cancel ? "" : "pin:/New folder ")
      verify(!w.dropHover && !zone.visible)
    }

    function test_switchFileTarget() {
      var app = child(w, i => i instanceof AppIcon && i.key === "a")
      var folder = child(w, i => i instanceof FolderIcon && i.path === "/two")
      dragTo(app)
      verify(app.dropOk)
      dragTo(folder)
      verify(!app.dropCheck && folder.dropOver)
      compare(file.Drag.drop(), Qt.CopyAction)
      verify(fake.lastAction.includes("/two"))
    }

    function test_staleSlot_data() {
      return [{tag:"peer"}, {tag:"folder", folder:true}, {tag:"same file", immediate:true}]
    }
    function test_staleSlot(data) {
      var group = child(w, i => i instanceof TailnetGroup)
      dragTo(data.folder ? child(w, i => i instanceof FolderIcon && i.path === "/two") : device(group, 1))
      if (data.folder)
        fake.config = fake.normalize(Object.assign({}, fake.defaults, {folders:[{path:"/one"}, {path:"/other"}, {path:"/three"}]}))
      else fake.tailnet = {devices: [fake.peers[0], fake.peers[2], fake.peers[1], fake.peers[3]]}
      wait(80)
      file.Drag.cancel()
      verify(!w.dropHover && !w.dropSlot)
      if (!data.immediate) {
        waitUntil(function() { return w.heldSlotSize === 0 }, 500)
        file.urls = ["file:///different.txt"]
      }
      var next = data.folder ? child(w, i => i instanceof FolderIcon && i.path === "/other") : device(group, 2)
      verify(next.contains(next.mapFromItem(file, 0, 0)))
      dragTo(next)
      compare(file.Drag.drop(), Qt.CopyAction)
      if (data.folder) verify(fake.lastAction.includes("/other"))
      else compare(fake.lastAction, data.immediate ? "C.test/fixture.txt" : "C.test/different.txt")
    }

    function test_taildrop_data() {
      return [
        {tag: "800-still-0", index: 0, motion: false, width: 800},
        {tag: "800-motion-2", index: 2, motion: true, width: 800},
        {tag: "1800-still-3", index: 3, motion: false, width: 1800},
        {tag: "1800-motion-1", index: 1, motion: true, width: 1800}
      ]
    }

    function test_taildrop(data) {
      w.width = data.width
      fake.config = fake.normalize(Object.assign({}, fake.defaults, {tailnetFold: "folded"}))
      checkGeometry()
      fake.animates = data.motion
      var group = child(w, item => item instanceof TailnetGroup)
      verify(group.collapsed)
      dragTo(group)
      verify(!group.collapsed)
      checkGeometry()
      var peer = device(group, data.index)
      dragTo(device(group, (data.index + 1) % 4))
      dragTo(peer)
      // Small moves while Qt crosses neighbouring icons used to fold
      // and reopen the group, leaving the first icon as the recipient.
      for (var i = 0; i < 4; i++) {
        file.x += 1
        wait(10)
        verify(!group.collapsed)
      }
      verify(peer.dropOver && !group.collapsed)
      verify(peer.contains(peer.mapFromItem(file, 0, 0)))
      compare(file.Drag.drop(), Qt.CopyAction)
      compare(fake.lastAction, fake.peers[data.index].dns + "/fixture.txt")
      verify(!w.dropHover)
    }

    function test_taildropAuto_data() {
      return [{tag:"still"}, {tag:"immediate", immediate:true}, {tag:"move", move:true},
              {tag:"replaced", move:true, replace:true}, {tag:"intentional", next:true}]
    }

    function test_taildropAuto(data) {
      fake.config = fake.normalize(Object.assign({}, fake.defaults, { tailnetFold:"auto" }))
      checkGeometry()
      var group = child(w, item => item instanceof TailnetGroup)
      verify(group.collapsed)
      fake.animates = true
      fake.tailnet = {devices: fake.peers.slice(0, 3)}
      waitUntil(function() { return group.unfold > 0.65 && group.unfold < 1 })
      var peer = device(group, 1)
      dragTo(peer)
      verify(peer.dropOk)
      if (!data.immediate) waitUntil(function() { return group.unfold === 1 }, 500)
      verify(peer.contains(peer.mapFromItem(file, 0, 0)))
      if (data.replace) {
        fake.tailnet = {devices: [fake.peers[0], fake.peers[3], fake.peers[2]]}
        wait(30)
      }
      if (data.move) { file.x += 1; wait(40) }
      if (data.next) dragTo(device(group, 2))
      var action = file.Drag.drop()
      compare(fake.lastAction, data.replace ? "" : data.next ? "C.test/fixture.txt" : "B.test/fixture.txt")
      compare(action, data.replace ? Qt.IgnoreAction : Qt.CopyAction)
      verify(!w.dropHover)
    }

    function test_staleRecipient() {
      var group = child(w, item => item instanceof TailnetGroup)
      var peer = device(group, 1)
      dragTo(peer)
      verify(peer.dropOver)
      // The window moves its centred contents one slot to the left.
      w.width -= 2 * (w.cellSize)
      wait(30)
      verify(device(group, 2).contains(device(group, 2).mapFromItem(file, 0, 0)))
      file.Drag.drop()
      compare(fake.lastAction, "")
      checkGeometry()
      dragTo(device(group, 1))
      fake.tailnet = {devices: fake.peers.slice().reverse()}
      wait(30)
      file.Drag.drop()
      compare(fake.lastAction, "")
      verify(!w.dropHover)
      fake.tailnet = {devices: fake.peers.map(p => Object.assign({}, p, {dns:"same.test"}))}
      wait(30)
      dragTo(device(group, 1))
      file.Drag.drop()
      compare(fake.lastAction, "")
    }

    function test_unfoldApps_data() { return [{tag: "shelf", key: "x", ws: -1}, {tag: "workspace", key: "l", ws: 2}] }
    function test_unfoldApps(data) {
      w.width = 800
      fake.config = fake.normalize(Object.assign({}, fake.defaults, {collapse: true, shelfCollapse: true}))
      checkGeometry()
      var group = child(w, item => item.dropKey === (data.ws < 0 ? "shelf" : String(data.ws)))
      verify(group.collapsed)
      dragTo(group)
      verify(!group.collapsed)
      checkGeometry()
      var app = child(group, item => item instanceof AppIcon && item.key === data.key)
      dragTo(app)
      verify(app.dropOver)
      compare(file.Drag.drop(), Qt.CopyAction)
      compare(fake.lastAction, data.ws + "/" + data.key)
    }

    function test_removedTarget_data() {
      return [{ tag: "app", match: i => i instanceof AppIcon && i.key === "w", remove: () => fake.windows = [] },
              { tag: "folder", match: i => i instanceof FolderIcon && !i.drive, remove: () => fake.config = fake.normalize({folders: [], autohide: "always"}) },
              { tag: "drive", match: i => i instanceof FolderIcon && i.drive, remove: () => fake.driveFolders = [] },
              { tag: "peer", match: i => i.modelData && i.modelData.id === "peer-A", remove: () => fake.tailnet = {devices: []} }]
    }
    function test_removedTarget(data) {
      fake.config = fake.normalize(Object.assign({}, fake.defaults, {autohide: "always"}))
      w.revealed = true
      checkGeometry()
      wait(30)
      var target = child(w, data.match)
      dragTo(target)
      verify(target.dropOver)
      data.remove()
      wait(30)
      file.Drag.cancel()
      w.width = 380
      waitUntil(function() { return !w.dropHover && !w.fitFrozen && !w.busy })
      checkGeometry()
      waitUntil(function() { return !w.shown && !w.revealed }, 1000)
    }

    // After revealing, crossing the margin or sliding along the same edge
    // must keep the dock up. Move away and it should hide again.
    function test_edgeHoldsRevealedDock_data() { return test_dockEdge_data() }
    function test_edgeHoldsRevealedDock(data) {
      w.screenWidth = 1000
      w.screenHeight = 560
      w.width = Qt.binding(() => w.vertical ? w.implicitWidth : w.screenWidth)
      function move(along, depth) {
        const p = w.pointAt(along, w.leading ? depth : w.panelDepth - depth)
        mouseMove(w.contentItem, p.x, p.y)
      }
      try {
        fake.config = fake.normalize(Object.assign({}, fake.defaults, {position:data.edge, autohide:"always"}))
        move(20, w.panelDepth - 5)
        waitUntil(() => !w.shown, 1000)
        compare(w.exclusiveZone, 0)
        move(20, 1)
        waitUntil(() => w.revealed && w.shown, 1000)
        for (var i = 40; i <= 400; i += 40) {
          move(i, 1)
          wait(20)
          verify(w.shown && w.revealed)
        }
        wait(150)
        verify(w.shown)
        move(Math.round(w.panelLength / 2), w.edgeGap - 1)
        wait(150)
        verify(w.shown)
        move(20, w.panelDepth - 5)
        waitUntil(() => !w.shown && !w.revealed, 1000)
      } finally {
        fake.config = fake.normalize(fake.defaults)
        w.width = 1800
        w.screenWidth = 0
        w.screenHeight = 480
      }
    }

    function test_scratchpad() {
      var folder = child(w, i => i instanceof FolderIcon && !i.drive)
      w.toggleFolder(folder)
      w.draggingOut = true
      dragTo(folder)
      verify(folder.dropOver)
      Hyprland.monitors = {values: [{name:"test", lastIpcObject: {specialWorkspace: {name: "special:scratchpad"}}}]}
      verify(w.obscured && !w.shown && !w.folderOpen && !w.draggingOut && !w.dropHover && !w.fitFrozen)
      verify(!folder.dropOver)
      w.width = 380
      Hyprland.monitors = {values: []}
      checkGeometry()
    }

    function test_peerReplaced() {
      var group = child(w, item => item instanceof TailnetGroup)
      var peer = device(group, 1)
      dragTo(peer)
      verify(peer.dropOver)
      fake.tailnet = {devices: fake.peers.slice(1).concat([{ id:"peer-E", name:"E", dns:"E.test", canSend:true }])}
      wait(60)
      file.x += 1
      wait(40)
      file.Drag.drop()
      compare(fake.lastAction, "")
    }

    function test_driveViewsCloseOnReplacement_data() {
      return [{tag: "popup", menu: false}, {tag: "menu", menu: true}]
    }

    function test_driveViewsCloseOnReplacement(data) {
      function replace(sequence) {
        fake.driveFolders = [Object.assign({}, fake.drives[0], {sequence: sequence}), fake.drives[1]]
      }
      replace("71")
      wait(60)
      var drive = child(w, i => i instanceof FolderIcon && i.drive && i.folder.sequence === "71")
      verify(!!drive)
      if (data.menu) w.openFolderMenu(drive)
      else w.toggleFolder(drive)
      waitUntil(function() { return w.overlayLoaded && (data.menu ? w.menuOpen : w.folderOpen) })
      if (!data.menu) w.draggingOut = true
      replace("72")
      waitUntil(function() { return !w.menuOpen && !w.folderOpen && !w.draggingOut && !w.fitFrozen })
    }

    function test_driveReplaced_data() {
      return [{tag: "same mount", path: "/a", move: false},
              {tag: "different mount", path: "/different", move: true}]
    }

    function test_driveReplaced(data) {
      fake.driveFolders = [Object.assign({}, fake.drives[0], {sequence: "71"}), fake.drives[1]]
      wait(60)
      var drive = child(w, i => i instanceof FolderIcon && i.drive && i.folder.dev === "a")
      dragTo(drive)
      verify(drive.dropOver)
      fake.driveFolders = [Object.assign({}, fake.drives[0], {sequence: "72", path: data.path}), fake.drives[1]]
      wait(40)
      if (data.move) { file.x += 1; wait(40) }
      file.Drag.drop()
      compare(fake.lastAction, "")
    }

    function test_dockRelease() {
      fake.windows = [{ key:"v", ws:1 }, {key:"w", ws:1}]
      fake.pins = {"2": ["j","k","l"]}
      w.width = w.fit.width
      checkGeometry()
      var j = child(w, i => i instanceof AppIcon && i.key === "j")
      var pos = centre(child(w, i => i instanceof AppIcon && i.key === "w"))
      w.startDrag("j", 2, centre(j))
      w.moveDrag(pos)
      compare(w.dropTarget, "1")
      fake.windows = []
      wait(75)
      compare(w.targetItem(pos).dropKey, "2")
      w.endDrag(pos)
      compare(fake.lastAction, "")
    }

    function test_dropReadsCtrlFirst() {
      fake.windows = [{ key:"v", ws:1 }]
      fake.pins = {"2": ["j"]}
      w.width = w.fit.width
      checkGeometry()
      var pos = centre(child(w, i => i instanceof AppIcon && i.key === "j"))
      w.startDrag("v", 1, centre(child(w, i => i instanceof AppIcon && i.key === "v")))
      w.moveDrag(pos)
      w.endDrag(pos)
      compare(fake.lastAction, "ctrl;v from 1 to 2")
    }

    function test_trashRelease_data() {
      return [{tag:"app"}, {tag:"folder", folder:true}, {tag:"release elsewhere", release:true}]
    }

    function test_trashRelease(data) {
      var trash = child(w, i => i instanceof TrashIcon)
      var pos = centre(trash)
      var source = data.folder ? child(w, i => i instanceof FolderIcon && !i.drive)
                               : child(w, i => i instanceof AppIcon && i.key === "a")
      if (data.folder) w.startDrag("", -1, centre(source), source.index)
      else w.startDrag("a", 1, centre(source))
      w.moveDrag(pos)
      compare(w.dropTarget, "")
      if (data.release) pos = centre(source)
      else {
        w.width -= 2 * w.cellSize
        wait(30)
      }
      verify(!w.inside(trash, pos))
      w.endDrag(pos)
      compare(fake.lastAction, "")
      verify(!w.iconDragging)
    }

    function test_gapCancel_data() {
      return [{tag:"workspace", key:"1", last:"w"}, {tag:"shelf", key:"shelf", last:"z"}]
    }
    function test_gapCancel(data) {
      var group = child(w, i => i.dropKey === data.key)
      var first = child(group, i => i instanceof AppIcon)
      var last = child(group, i => i instanceof AppIcon && i.key === data.last)
      var right = last.mapToItem(group, last.width, 0).x
      fake.animates = true
      w.gridMove(first.mapToItem(w, 2, 2))
      compare(group.gapIndex, 0)
      waitUntil(function() { return last.mapToItem(group, last.width, 0).x > right + 10 })
      // The gap has already started closing when the launcher cancels.
      w.gridMove(Qt.point(0, 0))
      wait(20)
      w.gridEnd()
      wait(30)
      compare(last.mapToItem(group, last.width, 0).x, right)
      checkGeometry()
      // Starting another drag must not revive the interrupted animation.
      w.gridMove(Qt.point(0, 0))
      wait(30)
      compare(last.mapToItem(group, last.width, 0).x, right)
      w.gridEnd()
    }

    function test_dividerSpacing_data() {
      const cases = []
      for (const density of ["relaxed", "compact", "dense"])
        for (const edge of ["bottom", "left"]) cases.push({tag:density + "-" + edge, density, edge})
      return cases
    }

    function test_dividerSpacing(data) {
      // Let the previous drag finish folding before opening these rows.
      waitUntil(() => w.heldSlotSize === 0)
      const windows = [1, 2, 3, 4].map(n => ({ key:"app", address:"0xa" + n }))
      w.screenWidth = 1800
      w.screenHeight = 1800
      w.width = Qt.binding(() => w.vertical ? w.implicitWidth : w.screenWidth)
      fake.config = fake.normalize(Object.assign({}, fake.defaults, {density:data.density, position:data.edge,
        collapse:true, collapseSingle:true, shelfCollapse:true, tailnetFold:"folded"}))
      fake.pins = {shelf:["x","y"], "1":["a"], "5":["b"]}
      fake.shelf = Model.shelfItems(fake.pins, [])
      function start(item) { return w.along(item.mapToItem(w, 0, 0)) }
      function end(item) { return w.along(item.mapToItem(w, item.width, item.height)) }
      function app(parent, key) { return child(parent, i => i instanceof AppIcon && i.key === key) }
      function card(group, index) {
        const tile = child(group, i => i.key === windows[index].address)
        return child(tile, i => i instanceof Rectangle && i.clip).parent
      }
      try {
        for (const n of [1, 2, 3, 4]) {
          fake.minimizedWindows = windows.slice(0, n)
          if (n === 4) w.openItems = ["shelf", "5", "minimized"]
          waitUntil(() => w.lengthOf(body) === w.fit.width && w.fitInput.available === 1800)
          const gap = w.fit.gap
          const shelf = child(w, i => i.dropKey === "shelf")
          const last = w.workspaceDrag.sections.itemAt(4)
          for (const group of [shelf, last]) {
            const stack = child(group, i => i instanceof IconStack)
            if (n === 4) {
              const icon = app(group, group === shelf ? "y" : "b")
              compare(end(group) - end(icon), 0)
            } else {
              const icons = stack.children.filter(i => i instanceof SmoothIcon)
              compare(start(icons[0]) - start(stack), w.fit.side)
              compare(end(group) - end(icons[icons.length - 1]), w.fit.side)
            }
          }
          const first = w.workspaceDrag.sections.itemAt(0)
          const split = child(first, i => i.line !== undefined && i.visible)
          compare(start(split) - end(app(first, "a")), gap)
          compare(start(app(first, "w")) - end(split), gap)

          // Measure the transformed cards between the painted strokes.
          const cards = child(w, i => i instanceof MinimizedGroup)
          const lead = child(cards.parent, i => i.line !== undefined)
          const strip = w.appsAnchor.parent
          const tail = strip.children.filter(i => i.visible && w.lengthOf(i) === 1).pop().children[0]
          const clearance = gap + w.fit.side + (w.vertical ? 0 : 2)
          compare(cards.collapsed, n === 3)
          fuzzyCompare(start(card(cards, 0)) - end(lead), clearance, 0.001)
          fuzzyCompare(start(tail) - end(card(cards, n - 1)), clearance, 0.001)
          w.devicePixelRatio = 1.5
          for (const stroke of [split, lead, tail]) {
            const pixel = start(stroke) * w.devicePixelRatio
            verify(Math.abs(pixel - Math.round(pixel)) < 0.001)
          }
          w.devicePixelRatio = 1
        }
      } finally {
        w.devicePixelRatio = 1
        fake.minimizedWindows = []
        waitUntil(() => !child(w, i => i instanceof MinimizedGroup))
        fake.config = fake.normalize(fake.defaults)
        w.width = 1800
        w.screenWidth = 0
        w.screenHeight = 480
      }
    }

    function test_foldedArtwork() {
      fake.config = fake.normalize(Object.assign({}, fake.defaults, {collapse:true, shelfCollapse:true}))
      fake.pins = {"2":["a","b","c","d","e"], shelf:["u","v","x","y","z"]}
      fake.shelf = Model.shelfItems(fake.pins, [])
      checkGeometry()
      for (var key of ["shelf","2"]) {
        var group = child(w, item => item.dropKey === key)
        var stack = child(group, item => item instanceof IconStack)
        var icons = stack.children.filter(i => i instanceof SmoothIcon)
        compare(icons.length, 3)
        compare(icons.map(i => i.ownerKey), fake.pins[key].slice(0, 3))
        compare(stack.width, group.stackWidth)
        compare((centre(icons[0]).y + centre(icons[2]).y) / 2, centre(stack).y - w.iconOffset)
        for (var icon of icons) {
          compare(icon.opacity, 1)
          verify(icon.width >= 0.8 * w.iconSize)
          verify(icon.x >= 0 && icon.x + icon.width <= stack.width)
          verify(icon.y >= 0 && icon.y + icon.height <= stack.height)
        }
        // An agent can start working after the stack has already folded.
        stack.agentState = "working"
        var badge = child(stack, i => i instanceof AgentBadge)
        verify(!!badge && badge.width > 0)
        compare(badge.mapToItem(stack, badge.width, 0).x + badge.pulseMargin, stack.width)
      }
    }

    function test_frozenStack_data() {
      return [{tag:"workspace", key:"2"}, {tag:"shelf", key:"shelf"}]
    }
    function test_frozenStack(data) {
      fake.config = fake.normalize(Object.assign({}, fake.defaults, { collapse:true, shelfCollapse:true }))
      fake.pins = {"1":["a"], "2":["j","k"], shelf:["x","y"]}
      fake.shelf = Model.shelfItems(fake.pins, [])
      w.width = w.fit.width
      checkGeometry()
      var group = child(w, item => item.dropKey === data.key)
      var stack = child(group, item => item instanceof IconStack)
      var trash = child(w, item => item instanceof TrashIcon)
      verify(group.collapsed && trash.visible)
      compare(stack.shown, 2)
      w.gridMove(Qt.point(0, 0))
      if (data.key === "shelf") fake.shelf = Model.shelfItems(fake.initialPins, [{key:"z", ws:1}])
      else fake.windows = fake.windows.concat([{key:"extra", ws:2}])
      wait(40)
      verify(w.fitFrozen)
      compare(group.plan.count, 2)
      compare(stack.shown, 2)
      verify(trash.mapToItem(w, trash.width, 0).x <= w.width)
      checkGeometry()
      w.gridEnd()
      checkGeometry()
    }

    function test_gridRelease() {
      fake.pins = {"2": ["j","k","l"]}
      w.width = w.fit.width
      checkGeometry()
      var pos = centre(child(w, i => i instanceof AppIcon && i.key === "w"))
      w.gridMove(pos)
      compare(w.dropTarget, "1")
      fake.windows = []
      wait(40)
      compare(w.targetItem(pos).dropKey, "2")
      w.gridDrop(pos, "app")
      verify(fake.lastAction.startsWith("2/app/"))
      fake.lastAction = ""
      w.gridMove(pos)
      w.width = 200
      w.gridDrop(pos, "app")
      compare(fake.lastAction, "")
      checkGeometry()
    }

    function test_activePriority() {
      fake.pins = {"1": Array.from({length: 14}, (_, i) => "old" + i),
                   "2": Array.from({length: 14}, (_, i) => "new" + i)}
      fake.windows = []
      w.width = 800
      w.openSettingsMenu(body)
      fake.activeWs = 2
      checkGeometry()
      verify(w.openItems.includes("1"))
      compare(w.fitInput.hot, "")
      compare(w.fit.rows["2"].count, 14)
    }

    function test_animationWidth_data() {
      return [{tag:"new", midFold:false}, {tag:"closing", midFold:true}, {tag:"compressed", midFold:true, compress:true}]
    }
    function test_animationWidth(data) {
      w.width = 720
      fake.config = fake.normalize({ collapse:true, shelf:false, menuButton:"hidden", tailnet:false, trash:false, folders:[] })
      fake.windows = []
      fake.driveFolders = []
      var first = Array.from({length: 11}, (_, i) => "pin" + i)
      fake.pins = data.midFold ? {"1": first.slice(0, 1), "2": ["r","s","t"]} : {"1": first}
      if (data.midFold) fake.activeWs = 2
      waitUntil(function() { return !w.fitInput.drives })
      checkGeometry()
      compare(w.fit.level, 0)
      wait(30)
      fake.animates = true
      if (data.midFold) {
        fake.activeWs = 1
        wait(30)
        verify(!w.snapFit && body.width > w.fit.width)
      }
      fake.pins = {"1": data.compress ? first.concat(["extra"]) : first, "2": ["r","s","t"]}
      compare(w.fit.level > 0, !!data.compress)
      for (var i = 0; i < 12; i++) {
        wait(10)
        verify(body.width <= w.width, "animated width " + body.width)
      }
      checkGeometry()
    }

    function overflowRow(kind, key) {
      w.width = 240
      checkGeometry()
      if (!w.overflowOpen) w.toggleOverflow()
      var popup = findChild(w, "spacedockOverflow")
      verify(!!popup)
      var list = child(popup, i => i instanceof ListView)
      waitUntil(function() { return list.activeFocus })
      list.currentIndex = popup.entries.findIndex(e => e.kind === kind && (!key || e.key === key))
      verify(list.currentIndex >= 0)
      waitUntil(function() { return !!list.currentItem })
      return list.currentItem
    }

    function test_overflowRefresh_data() {
      return [{tag:"workspace", key:"1"}, {tag:"shelf", key:"shelf"}, {tag:"replacement", key:"1", replace:true}]
    }

    function test_overflowRefresh(data) {
      var row = overflowRow("app", data.key)
      var pressed = row.value
      if (data.key === "shelf") fake.shelf = Model.shelfItems(fake.pins, fake.windows)
      else if (data.replace && pressed.key !== "w")
        fake.pins = Object.assign({}, fake.pins, {"1": fake.pins["1"].map(k => k === pressed.key ? "other" : k)})
      else fake.windows = [{ key:data.replace ? "other" : "w", ws:1, focused:true }]
      var current = row.value
      verify(current !== pressed)
      w.overflowAction(row.modelData, false, pressed)
      compare(fake.lastAction, data.replace ? "" : data.key + "/" + pressed.key)
      verify(fake.lastItem === (data.replace ? null : current))
      verify(!w.menuOpen)
    }

    function contextMenu(row, context) {
      var overlay = child(w, i => i instanceof DockOverlay)
      verify(overlay.wantsKeyboard)
      menuChanges.clear()
      row.activate(context)
      compare(menuChanges.count, 0)
      verify(overlay.wantsKeyboard && w.menuOpen && !w.overflowOpen)
      var menu = findChild(w, "spacedockMenu")
      waitUntil(function() { return menu && menu.activeFocus })
      return menu
    }

    function test_menuFocus() {
      var menu = contextMenu(overflowRow("app", "1"), true)
      menu.back()
      verify(!w.menuOpen)
      menu = contextMenu(overflowRow("folder"), true)
      compare(menu.currentIndex, 1) // skip the sort header
      menu.moveSelection(-1)
      compare(menu.currentIndex, w.menuEntries.length - 1)
      menu.moveSelection(1)
      compare(menu.currentIndex, 1)
      var entries = [{header:"Options"}]
      for (var i = 0; i < 32; i++) entries.push({text:"Item " + i})
      w.menuEntries = entries
      menu.moveSelection(-1)
      var view = child(menu, item => item instanceof Flickable)
      waitUntil(function() { return view.contentY > 0 && view.contentY + view.height >= view.contentHeight })
      menu.moveSelection(1)
      waitUntil(function() { return view.contentY === 0 })
      menu.back()
      verify(!w.menuOpen)
    }

    // Exercise the same selection and activation functions that the key
    // handlers call, without generating input or touching the system Trash.
    function test_submenuDefault_data() {
      return [{tag:"cancel", cancel:true}, {tag:"back", cancel:false}]
    }
    function test_submenuDefault(data) {
      var menu = contextMenu(overflowRow("device"), false)
      w.menuEntries = [{text:"Open"}, {header:""}, {text:"Empty", submenu:[
        {header:"Confirm"}, {text:"Delete", destructive:true, defaultAction:true, run:() => fake.lastAction = "delete"},
        {text:"Cancel", defaultAction:data.cancel, run:() => fake.lastAction = "cancel"}
      ]}]
      menu.moveSelection(1)
      compare(menu.currentIndex, 2)
      menu.activate(menu.currentIndex)
      verify(menu.activeFocus)
      compare(menu.currentIndex, data.cancel ? 4 : 0)
      menu.activate(menu.currentIndex)
      if (data.cancel) {
        compare(fake.lastAction, "cancel")
        verify(!w.menuOpen)
      } else {
        compare(fake.lastAction, "")
        compare(menu.currentIndex, 2)
        verify(menu.activeFocus)
        menu.back()
        verify(!w.menuOpen)
      }
    }

    function test_clippedMenuRow_data() {
      return [{tag:"visible part"}, {tag:"clipped part", outside:true},
              {tag:"keyboard", keyboard:true}, {tag:"destructive", destructive:true}]
    }

    function test_clippedMenuRow(data) {
      fake.config = fake.normalize({ folders:[{path:"/one"}] })
      fake.driveFolders = []
      fake.tailnet = {devices:[]}
      fake.pins = {"1":["a","b","c"]}
      fake.shelf = []
      w.width = 800
      checkGeometry()
      w.openFolderMenu(child(w, i => i instanceof FolderIcon && !i.drive))
      var menu = findChild(w, "spacedockMenu")
      var view = child(menu, i => i instanceof Flickable)
      var index = w.menuEntries.findIndex(e => e.text === "folder.openInFiles")
      if (data.destructive) {
        var entries = w.menuEntries.slice()
        entries[index] = {text:"Delete", destructive:true, run:() => fake.lastAction = "delete"}
        w.menuEntries = entries
      }
      var row = child(menu, i => i.modelData && i.index === index)
      waitUntil(() => row.y < view.height && row.y + row.height > view.height)
      if (data.keyboard) {
        menu.currentIndex = index
        menu.activate(index)
        compare(fake.lastAction, "")
        verify(w.menuOpen && row.y + row.height <= view.contentY + view.height)
        menu.activate(index)
      } else {
        menu.activate(index, data.outside ? row.height - 1 : row.height / 2)
      }
      compare(fake.lastAction, data.outside || data.destructive ? "" : "/one")
    }

    function test_clippedTrashMenu_data() {
      return [{tag:"scaled", height:336}, {tag:"must scroll", height:248}]
    }

    function test_clippedTrashMenu(data) {
      var style = Commons.Style.spacing
      try {
        w.screenHeight = data.height
        Commons.Style.fontScale = 2
        Commons.Style.spacing = Object.assign({}, style, {sm: 8, md: 12, popupRowHeight: 56})
        var icon = child(w, i => i instanceof TrashIcon)
        icon.openMenu()
        var menu = findChild(w, "spacedockMenu")
        waitUntil(function() { return menu && menu.activeFocus })
        menu.activate(w.menuEntries.findIndex(e => !!e.submenu))
        var view = child(menu, item => item instanceof Flickable)
        var cancel = child(menu, item => item.modelData && item.modelData.defaultAction)
        compare(w.menuEntries[menu.currentIndex].text, "trash.cancel")
        waitUntil(function() {
          var y = cancel.mapToItem(view, 0, 0).y
          return view.contentHeight > view.height && y >= 0 && y + cancel.height <= view.height
        })
        // Even a second activation over Delete cannot confirm immediately.
        menu.activate(w.menuEntries.findIndex(e => e.destructive))
        compare(fake.lastAction, "")
        verify(!w.menuOpen)
      } finally {
        Commons.Style.spacing = style
        Commons.Style.fontScale = 1
        w.screenHeight = 480
      }
    }

    function test_deviceCopy() {
      function addresses(name, v4, v6) {
        fake.tailnet = {devices: fake.peers.map(p => Object.assign({}, p, {name:name, ipv4:v4, ipv6:v6}))}
      }
      addresses("Old", "100.64.0.1", "fd00::1")
      var menu = contextMenu(overflowRow("device"), false)
      var copy = w.menuEntries.findIndex(e => !!e.submenu)
      menu.activate(copy)
      verify(menu.activeFocus)
      compare(menu.currentIndex, 0)
      menu.moveSelection(1)
      compare(w.menuEntries[menu.currentIndex].text, "Old")
      var stale = w.menuEntries.find(e => e.text === "100.64.0.1").run
      addresses("New", "100.64.0.2", "fd00::2")
      stale()
      compare(fake.lastAction, "")
      verify(menu.activeFocus && !!w.menuEntries[0].back)
      verify(w.menuEntries.some(e => e.text === "New"))
      verify(!w.menuEntries.some(e => e.text === "100.64.0.1" || e.text === "fd00::1"))
      menu.back()
      compare(menu.currentIndex, copy)
      verify(menu.activeFocus)
      menu.activate(menu.currentIndex)
      menu.moveSelection(-1)
      compare(w.menuEntries[menu.currentIndex].text, "100.64.0.2")
      menu.activate(menu.currentIndex)
      compare(fake.lastAction, "100.64.0.2")
      verify(!w.menuOpen)
      menu = contextMenu(overflowRow("device"), true)
      addresses("New", "100.64.0.2", "fd00::3")
      menu.activate(copy)
      menu.moveSelection(-1)
      menu.moveSelection(-1)
      menu.activate(menu.currentIndex)
      compare(fake.lastAction, "fd00::3")
    }

    function test_overflowFolder() {
      var row = overflowRow("folder")
      compare(row.Accessible.name, "one")
      var pressed = row.value
      var folders = [{path:"/two"}, {path:"/one"}, {path:"/three"}]
      fake.config = fake.normalize(Object.assign({}, fake.defaults, {folders: folders}))
      wait(30)
      compare(row.Accessible.name, "two")
      w.overflowAction(row.modelData, true, pressed)
      verify(!w.menuOpen)
      overflowRow("folder").activate(false)
      compare(w.openFolderItem.path, "/two")
      w.closeFolder()
      // The folder took keyboard focus in the same still-loaded overlay.
      verify(w.overlayLoaded)
      overflowRow("folder").activate(true)
      verify(w.menuOpen && !w.overflowOpen)
      var remove = w.menuEntries[w.menuEntries.length - 1].run
      w.closeMenu()
      remove()
      compare(fake.lastAction, "removed/two")
      fake.lastAction = ""
      fake.config = fake.normalize(fake.defaults)
      remove()
      compare(fake.lastAction, "")
    }

    function test_duplicateFolders_data() {
      return [{tag:"focus"}, {tag:"reordered", reorder:true}, {tag:"same label", label:true, reorder:true},
              {tag:"identical", same:true}, {tag:"ambiguous", same:true, reorder:true}]
    }
    function test_duplicateFolders(data) {
      var first = {path:"/one", name:"By Name", sort:"name", view:"list"}
      var second = data.same ? first : {path:"/one", name:data.label ? first.name : "Recent", sort:"added", view:"fan"}
      var other = {path:"/two"}
      fake.config = fake.normalize({folders:[first, second, other]})
      overflowRow("folder")
      var popup = findChild(w, "spacedockOverflow")
      var list = child(popup, i => i instanceof ListView)
      list.currentIndex++
      compare(list.currentItem.value.name, second.name)
      var pressed = list.currentItem.value
      var entry = list.currentItem.modelData
      var previous = popup.rowKeys
      if (data.reorder) {
        fake.config = fake.normalize({folders:data.same ? [other, first, second] : [second, first, other]})
        list.currentItem.activate(true)
        verify(w.overflowOpen)
      } else {
        fake.windows = [{key:"w", ws:1, focused:true}]
      }
      waitUntil(() => popup.rowKeys !== previous)
      if (data.same && data.reorder) {
        compare(list.currentIndex, -1)
        verify(!list.currentItem)
        return
      }
      contextMenu(list.currentItem, true)
      compare(w.menuAnchor.index, data.reorder ? 0 : 1)
      compare(w.menuAnchor.folder.name, second.name)
      compare(w.menuAnchor.folder.sort, second.sort)
      if (data.reorder) {
        w.closeMenu()
        w.toggleOverflow()
        w.overflowAction(entry, true, pressed)
        verify(!w.menuOpen)
      }
    }

    function test_windowMenuScope_data() {
      return [{tag: "moved", change: {ws: 2}}, {tag: "reassigned", change: {key: "other"}},
              {tag: "replaced", change: {toplevel: {title: "First"}}}, {tag: "closed"},
              {tag: "shelf replacement", shelf: true, change: {toplevel: {title: "First"}}}]
    }

    function test_windowMenuScope(data) {
      const first = {key: "x", address: "0xa", ws: 1, toplevel: {title: "First"}}
      const second = {key: "x", address: "0xb", ws: 1, toplevel: {title: "Second"}}
      fake.windows = [first, second]
      fake.shelf = Model.shelfItems(fake.pins, fake.windows)
      const item = data.shelf ? fake.shelf[0] : fake.sections[0].items.find(i => i.key === "x")
      w.openMenu(body, item, data.shelf ? -1 : 1)
      compare(w.menuEntries[1].text, data.shelf ? "[1] First" : "First")
      const run = w.menuEntries[1].run
      fake.windows = [second, Object.assign({}, first)]
      verify(w.menuOpen)
      run()
      compare(fake.lastAction, "1/0xa")
      fake.lastAction = ""
      fake.windows = data.change ? [Object.assign({}, first, data.change), second] : [second]
      verify(!w.menuOpen)
      run()
      compare(fake.lastAction, "")
    }

    function test_windowMenuShelf() {
      const first = {key: "x", address: "0xa", ws: 1, toplevel: {title: "First"}}
      const second = {key: "x", address: "0xb", ws: 2, focused: true, toplevel: {title: "Second"}}
      fake.windows = [first, second]
      fake.shelf = Model.shelfItems(fake.pins, fake.windows)
      w.openMenu(body, fake.shelf[0], -1)
      const run = w.menuEntries[1].run
      verify(!!child(w, i => i instanceof Text && i.text === "[1] First"))
      const rows = w.menuEntries
      fake.windows = [second, Object.assign({}, first)]
      verify(w.menuEntries === rows)
      fake.windows = [Object.assign({}, second, {focused: false}), Object.assign({}, first, {ws: 105, focused: true})]
      verify(w.menuOpen)
      compare(w.menuEntries[1].text, "[5] First")
      verify(!!child(w, i => i instanceof Text && i.text === "[5] First"))
      compare(w.menuEntries[1].checked, true)
      compare(w.menuEntries[2].text, "[2] Second")
      compare(w.menuEntries[2].checked, false)
      w.closeMenu()
      run()
      compare(fake.lastAction, "105/0xa")
    }

    function test_menuWidthAndSections() {
      const longTitle = "priard/omarchy-spacedock-light-theme: Spacedock Light for Omarchy. Navy ink on ivory, a morning launch, a ringed planet and matching animations."
      const first = {key: "x", address: "0xa", ws: 1, focused: true, toplevel: {title: longTitle}}
      const second = {key: "x", address: "0xb", ws: 1, focused: false, toplevel: {title: "New Tab"}}
      fake.windows = [first, second]
      fake.shelf = Model.shelfItems(fake.pins, fake.windows)
      w.openMenu(body, fake.shelf[0], -1)
      var menu = findChild(w, "spacedockMenu")
      waitUntil(function() { return menu && menu.activeFocus })
      verify(menu.width <= menu.maxWidth)
      verify(menu.width < 500)
      var winRow = child(menu, i => i.modelData && i.index === 1)
      var sepRow = child(menu, i => i.modelData && i.modelData.header === "")
      var actRow = child(menu, i => i.modelData && i.modelData.text === "menu.closeAll")
      verify(winRow.checks)
      verify(sepRow.separator && sepRow.height === Commons.Style.spacing.sm * 2 + 1)
      verify(!actRow.checks)
      var winLabel = child(winRow, i => i instanceof Text && i.text === w.menuEntries[1].text)
      var actLabel = child(actRow, i => i instanceof Text && i.text === "menu.closeAll")
      verify(winLabel.truncated)
      verify(winLabel.x > actLabel.x)
      compare(actLabel.x, Commons.Style.spacing.rowPaddingX)
      w.closeMenu()
    }

    function test_threadProjectTree() {
      const app = {key: "t3code", address: "0xt", ws: 1, focused: true, toplevel: {title: "T3 Code"}}
      fake.windows = [app]
      fake.agentData = {
        agent: "", state: "working", count: 1,
        rows: [
          { id: "t1", text: "Active work", state: "working", project: "priard.spacedock", projectId: "p1", address: "0xt" },
          { id: "t2", text: "Loose thread", state: "", address: "0xt" },
          { id: "t3", text: "Sibling work", state: "", project: "priard.spacedock", projectId: "p1", address: "0xt" },
          { id: "t4", text: "Light A", state: "", project: "Spacedock Light", projectId: "p2",
            projectIcon: { kind: "emoji", emoji: "🪐" }, address: "0xt" },
          { id: "t5", text: "Light B", state: "", project: "Spacedock Light", projectId: "p2",
            projectIcon: { kind: "emoji", emoji: "🪐" }, address: "0xt" },
          { id: "t6", text: "Solo thread", state: "", project: "omazen", projectId: "p3", address: "0xt" }
        ]
      }
      const height = w.screenHeight
      try {
        // Tall enough for the whole menu, so folding a project shortens it.
        w.screenHeight = 800
        const item = { key: "t3code", windows: [app] }
        w.openMenu(body, item, 1)
        var menu = findChild(w, "spacedockMenu")
        waitUntil(function() { return menu && menu.activeFocus && menu.height > 200 })
        // First thread is preselected, not the collapsible group row.
        compare(w.menuEntries[menu.currentIndex].text, "Active work")
        var group1Idx = w.menuEntries.findIndex(e => e.toggle && e.groupId === "p1")
        var child1Idx = w.menuEntries.findIndex(e => e.text === "Active work")
        var child2Idx = w.menuEntries.findIndex(e => e.text === "Sibling work")
        var group2Idx = w.menuEntries.findIndex(e => e.toggle && e.groupId === "p2")
        var lightAIdx = w.menuEntries.findIndex(e => e.text === "Light A")
        var soloIdx = w.menuEntries.findIndex(e => e.text === "Solo thread")
        verify(group1Idx >= 0 && child1Idx === group1Idx + 1 && child2Idx === group1Idx + 2)
        compare(w.menuEntries[child1Idx].tree, "mid")
        compare(w.menuEntries[child2Idx].tree, "last")
        compare(w.menuEntries[group1Idx].count, "2")
        compare(w.menuEntries[group1Idx].projectIcon.text, "PS")
        compare(w.menuEntries[group2Idx].projectIcon.emoji, "🪐")
        compare(w.menuEntries[soloIdx].projectIcon.text, "ON")
        var group1Row = child(menu, i => i.modelData && i.index === group1Idx)
        var child1Row = child(menu, i => i.modelData && i.index === child1Idx)
        var lightARow = child(menu, i => i.modelData && i.index === lightAIdx)
        var closeRow = child(menu, i => i.modelData && i.modelData.text === "menu.close")
        verify(group1Row.hasProjectBadge)
        verify(!!child(group1Row, i => i instanceof Text && i.text === "PS"))
        verify(child1Row.treeChild && child1Row.checks)
        verify(lightARow.treeChild && !lightARow.checks)
        verify(!closeRow.checks)
        // Collapsing a project hides its children without changing menu width.
        var beforeWidth = menu.width
        var beforeHeight = menu.height
        menu.activate(group1Idx)
        verify(w.menuOpen)
        compare(menu.currentIndex, group1Idx)
        verify(child1Row.hidden)
        compare(menu.width, beforeWidth)
        compare(menu.height, beforeHeight - Commons.Style.spacing.popupRowHeight * 2)
        // Keyboard Down skips hidden children to the loose thread.
        menu.moveSelection(1)
        compare(w.menuEntries[menu.currentIndex].text, "Loose thread")
        // Re-expanding restores children and activating a thread runs its action.
        menu.activate(group1Idx)
        verify(!child1Row.hidden)
        compare(menu.height, beforeHeight)
        menu.activate(child1Idx)
        compare(fake.lastAction, "thread:t1")
        verify(!w.menuOpen)
      } finally {
        fake.agentData = Model.EMPTY_AGENT
        w.closeMenu()
        w.screenHeight = height
      }
    }

    function test_overflowOwner() {
      var row = overflowRow("app", "1")
      var app = row.value
      row.activate(true)
      verify(w.menuOpen && w.menuAnchor === w.overflowButton)
      if (app.key === "w") fake.windows = [{ key:"other", ws:1 }]
      else fake.pins = Object.assign({}, fake.pins, {"1": fake.pins["1"].map(k => k === app.key ? "other" : k)})
      verify(w.fit.overflow && !w.menuOpen)
      overflowRow("app", "shelf").activate(true)
      verify(w.menuOpen)
      fake.shelf = []
      verify(w.fit.overflow && !w.menuOpen)
      row = overflowRow("device")
      var peer = row.value
      row.activate(true)
      verify(w.menuOpen && w.menuAnchor === w.overflowButton)
      fake.tailnet = {devices: fake.peers.map(p => p === peer ? {id:"new", name:p.name, dns:p.dns, canSend:true} : p)}
      verify(w.fit.overflow && !w.menuOpen)
    }

    function checkGeometry() {
      waitUntil(function() { return body.width === w.fit.width }, 500)
      verify(body.x >= 0 && body.x + body.width <= w.width, "body outside " + w.width)
      compare(w.workspaceDrag.sections.count, w.fit.ids.length)
      for (var i = 0; i < w.fit.ids.length; i++) {
        var item = w.workspaceDrag.sections.itemAt(i)
        compare(item.key, w.fit.ids[i])
        verify(item.height > 0 && item.width > 0)
      }
    }

    Component {
      id: testIcon
      SmoothIcon { width: 40; height: 40; metrics: w.iconMetrics }
    }

    function test_opticalFit() {
      function square(x, y, side) {
        return "data:image/svg+xml;utf8," + encodeURIComponent(
          '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40"><rect x="' + x +
          '" y="' + y + '" width="' + side + '" height="' + side + '"/></svg>')
      }
      const full = square(0, 0, 40)
      const icon = createTemporaryObject(testIcon, body.parent, {source: full})
      waitUntil(() => !!icon.frontFit)
      const first = icon.frontFit
      verify(first.scale < 1)
      const rev = w.iconMetrics.revision
      const other = createTemporaryObject(testIcon, body.parent, {source: full, width: 24, height: 24})
      waitUntil(() => !!other.frontFit)
      compare(w.iconMetrics.revision, rev)
      compare(other.frontFit.scale, first.scale)

      // Replacing an icon with an off-centre padded copy keeps the visible
      // square in the same place at the same size, including after a refit.
      icon.source = square(2, 6, 28)
      waitUntil(() => !!icon.frontFit && icon.frontFit.scale > 1)
      for (const size of [40, 64]) {
        icon.width = icon.height = size
        const art = child(icon, item => item instanceof Image && item.visible)
        waitUntil(() => art.status === Image.Ready && !!art.fit)
        const middle = art.mapToItem(icon, size * 0.4, size * 0.5)
        fuzzyCompare(middle.x, size / 2, 0.05)
        fuzzyCompare(middle.y, size / 2, 0.05)
        fuzzyCompare(art.scale * size * 0.7, first.scale * size, 0.05)
      }
      compare(w.iconMetrics.pending.size, 0)
    }

    function checkIndicatorGap(app) {
      const art = child(app, i => i instanceof SmoothIcon)
      const mark = child(app, i => i.bar !== undefined)
      const start = w.across(mark.mapToItem(app, 0, 0))
      const end = w.across(mark.mapToItem(app, mark.width, mark.height))
      // Artwork fills at most 90% of the icon's box.
      const gap = (w.leading ? w.across(art) - end : start - w.across(art) - art.width) + art.width * 0.05
      verify(gap >= 1.5, "Icon to indicator gap: " + gap)
      verify(start > 0 && end < w.slotSize)
      compare(art.width, w.iconSize)
      compare(art.height, w.iconSize)
      verify(w.across(art) >= 0 && w.across(art) + art.width <= w.slotSize)
    }

    function test_windowIndicators() {
      function focus(address) {
        fake.windows = ["a", "other", "b"].map(id => ({
          key: "x", ws: id === "other" ? 2 : 1, address: id, focused: id === address
        }))
        fake.shelf = Model.shelfItems(fake.pins, fake.windows)
      }
      focus("a")
      checkGeometry()
      const section = child(w, i => i instanceof AppIcon && i.key === "x" && i.ws === 1)
      const shelf = child(w, i => i instanceof AppIcon && i.key === "x" && i.ws === -1)
      checkIndicatorGap(section)
      verify(!child(shelf, i => i.bar !== undefined))
      const first = child(section, i => i.bar === true)
      const second = child(section, i => i.bar === false)
      compare(first.index, 0)
      compare(second.index, 1)
      compare(first.width, 10)
      compare(second.width, w.spacing.dot)

      fake.animates = true
      focus("b")
      verify(!first.bar && second.bar)
      // The same two marks animate from their previous lengths.
      compare(first.width, 10)
      compare(second.width, w.spacing.dot)
      waitUntil(() => first.width === w.spacing.dot && second.width === 10)
      verify(first.x < second.x)

      fake.animates = false
      focus("other")
      verify(!child(section, i => i.bar === true))
      compare(second.width, w.spacing.dot)
    }

    function test_foldedShelfKeepsPinOrder() {
      fake.config = fake.normalize(Object.assign({}, fake.defaults, { shelfCollapse: true }))
      fake.shelf = Model.shelfItems(fake.pins, [{ key: "z", ws: 1 }])
      const group = child(w, i => i.dropKey === "shelf")
      const stack = child(group, i => i instanceof IconStack)
      verify(group.collapsed)
      compare(stack.items.map(i => i.key), ["x", "y", "z"])
    }

    // The shelf only launches: the section says what runs and what calls.
    function test_shelfShowsNoState() {
      fake.windows = [{ key: "x", ws: 1, address: "a", focused: true }]
      fake.shelf = Model.shelfItems(fake.pins, fake.windows)
      fake.minimizedWindows = [{ key: "x", originWs: 1, address: "b" }, { key: "y", originWs: 1, address: "c" }]
      fake.urgent = { a: "pulse" }
      fake.agentData = Object.assign({}, Model.EMPTY_AGENT, { agent: "codex", state: "waiting", count: 1 })
      const icon = (key, ws) => child(w, i => i instanceof AppIcon && i.key === key && i.ws === ws)
      const section = icon("x", 1)
      waitUntil(() => section.urgent && section.agentMark)
      verify(child(section, i => i.bar === true))
      for (const key of ["x", "y"]) {
        const shelf = icon(key, -1)
        verify(!shelf.urgent && !shelf.agentMark)
        compare(shelf.agent.state, "")
        verify(!child(shelf, i => i.bar !== undefined))
      }
      fake.minimizedWindows = []
      fake.urgent = {}
      fake.agentData = Model.EMPTY_AGENT
    }

    function test_appearance_data() {
      return [{tag:"compact", density:"compact", slot:48, pitch:42, gap:2}, {tag:"dense", density:"dense", slot:44, pitch:40, gap:1}]
    }

    function test_appearance(data) {
      var relaxed = w.fit.width, height = w.dockThickness
      var flags = Object.assign({}, fake.defaults, { background:"none", density:data.density })
      fake.config = fake.normalize(flags)
      checkGeometry()
      verify(w.fit.width < relaxed && w.dockThickness < height)
      compare(w.cellSize, data.pitch)
      compare(w.iconSize, 36)
      compare(w.slotSize, data.slot)
      compare(w.fit.gap, data.gap)
      // Icons stay centred while their own margin clears the running marks.
      compare(w.iconOffset, 0)
      compare(body.height, data.slot + 2 * data.gap)
      compare(w.exclusiveZone, body.height + w.edgeGap)
      var app = child(w, i => i instanceof AppIcon && i.key === "w")
      checkIndicatorGap(app)
      compare(body.border.width, 0)
      var sec = w.workspaceDrag.sections.itemAt(0)
      compare(w.blurRegion.card, sec.highlight)
      compare(sec.highlight.color, fake.workspaceFill)
      compare(sec.highlight.radius, fake.radius)
      compare(sec.highlight.border.width, 0)
      w.dropTarget = sec.key
      compare(sec.highlight.border.width, 0)
      verify(sec.highlight.color !== fake.workspaceFill)
      w.dropTarget = null
      compare(sec.ink, fake.workspaceInk)
      fake.activeWs = 2
      compare(w.blurRegion.card, w.workspaceDrag.sections.itemAt(1).highlight)
      compare(sec.ink, fake.ink)
      // The fade in and out keeps the fill's hue instead of passing through black.
      compare(sec.highlight.color, Qt.alpha(fake.workspaceFill, 0))
      fake.config = fake.normalize(Object.assign({}, flags, {border:true}))
      compare(body.border.width, 0)
      compare(w.blurRegion.card.border.width, 0)
      for (var width of [840, 480, 200, 80, 32, 1800]) {
        w.width = width
        checkGeometry()
        if (w.blurRegion) {
          var card = w.blurRegion.card
          var point = card.mapToItem(w, 0, 0)
          compare(w.blurRegion.x, point.x)
          compare(w.blurRegion.y, point.y)
          compare(w.blurRegion.width, card.width)
          compare(w.blurRegion.height, card.height)
        }
      }
      fake.config = fake.normalize(fake.defaults)
      checkGeometry()
      verify(body.border.width > 0)
      compare(w.blurRegion, null)
      compare(w.fit.width, relaxed)
    }

    function test_fit() {
      // The previous gesture may still have a delayed fold pending.
      // Let it finish before opening a section without a hover event.
      waitUntil(function() { return w.heldSlotSize === 0 }, 1500)
      for (var width of [1800, 1100, 940, 720, 580, 400, 240, 160, 90, 32, 800]) {
        w.width = width
        checkGeometry()
        if (width === 720) {
          compare(w.iconInset, 4)
          checkIndicatorGap(child(w, i => i instanceof AppIcon && i.key === "w"))
        }
      }
      var sec = w.workspaceDrag.sections.itemAt(1)
      w.openItem(sec)
      checkGeometry()
      verify(!sec.collapsed)
      w.openItem(w.workspaceDrag.sections.itemAt(5))
      checkGeometry()
      w.width = 300
      checkGeometry()
      verify(w.fit.overflow)
      w.toggleOverflow()
      waitUntil(function() { return w.overlayLoaded && w.menuOpen })
      var popup = findChild(w, "spacedockOverflow")
      verify(!!popup)
      verify(popup.width > 100 && popup.x >= 0 && popup.x + popup.width <= w.width)
      verify(popup.height <= w.screen.height - w.dockThickness)
      var hidden = Fit.hidden(w.fitInput, w.fit)
      compare(popup.entries.length, hidden.length)
      verify(popup.height < popup.entries.length * popup.rowHeight)
      var drive = hidden.find(function(e) { return e.kind === "drive" })
      verify(!!drive)
      compare(w.popupAnchor(w.overflowFolder(drive)), w.overflowButton)
      var app = hidden.find(function(e) { return e.kind === "app" && e.key === "1" })
      verify(!!app)
      w.overflowAction(app, true, w.overflowValue(app))
      verify(w.menuOpen && !w.overflowOpen && w.menuAnchor === w.overflowButton)
      w.toggleOverflow()
      w.overflowAction(app, false, w.overflowValue(app))
      compare(fake.lastAction, "1/" + fake.sections[0].items[app.index].key)
      verify(!w.menuOpen)
      w.width = 100
      fake.activeWs = 5
      checkGeometry()
      verify(w.fit.ids.includes("5") && w.fit.ids.includes("12"))
      fake.activeWs = 1
      checkGeometry()
      var old = w.fit
      w.gridMove(Qt.point(0, 0))
      w.width = 2000
      compare(w.fit, old)
      w.gridEnd()
      checkGeometry()
      verify(!w.fit.overflow)
      w.openItems = []
      fake.config = fake.normalize({ collapse: true, shelfCollapse: true, folders: [] })
      checkGeometry()
      var target = w.workspaceDrag.sections.itemAt(1)
      verify(target.collapsed)
      var pos = target.mapToItem(w, 6, 6)
      w.gridMove(pos)
      waitUntil(function() { return !target.collapsed }, 500)
      verify(body.width <= w.width)
      w.gridEnd()
      checkGeometry()
      target = w.workspaceDrag.sections.itemAt(1)
      w.dwell(target)
      verify(!w.canDwell)
      checkGeometry()
      verify(!target.collapsed)
      var before = w.fit
      w.startDrag("a", 1, pos)
      w.openItem(w.workspaceDrag.sections.itemAt(5))
      compare(w.fit, before)
      w.cancelDrag()
      checkGeometry()
      before = w.fit
      w.workspaceDrag.start(target, pos)
      w.width = 400
      verify(w.fitFrozen && w.fit === before)
      w.workspaceDrag.cancel()
      waitUntil(function() { return !w.fitFrozen })
      checkGeometry()
      w.width = 32
      checkGeometry()
      compare(w.fit.ids.length, 0)
      fake.config = fake.normalize({ iconSize: 64, folders: [], menuButton: "hidden", shelf: false,
        trash: false, tailnet: false })
      fake.shelf = []
      fake.driveFolders = []
      w.width = 720
      waitUntil(function() { return !w.fitInput.drives })
      checkGeometry()
      verify(!w.fit.button && !w.fit.trash && !w.fit.drives)
    }

    function test_quickLookPortrait() {
      try {
        w.screenHeight = 960
        w.width = 540
        fake.config = fake.normalize({iconSize:50, folders:[{path:"/one"}]})
        fake.pins = {}
        fake.shelf = []
        fake.windows = []
        fake.driveFolders = []
        fake.tailnet = {devices:[]}
        checkGeometry()
        compare(w.iconSize, 50)
        var icon = child(w, i => i instanceof FolderIcon && !i.drive)
        w.toggleFolder(icon)
        var entries = Array.from({length:10}, (_, i) => ({
          name:i + ".txt", path:"/one/" + i + ".txt", ext:"txt", size:32, dir:false
        }))
        child(icon, i => i instanceof FolderListing).result = {count:10, items:entries, partial:false}
        var grid = child(w, i => i instanceof FolderPopup)
        compare(grid.view, "grid")
        grid.lookEntry = entries[0]
        var look = child(w, i => i instanceof QuickLook)
        function aboveGrid() {
          return look.visible && look.y >= w.gap && look.y + look.height <= grid.y - w.gap &&
            look.x >= w.gap && look.x + look.width <= w.width - w.gap
        }
        verify(aboveGrid())
        look.excerpt = "Text preview"
        verify(aboveGrid())
        verify(look.artW >= 200 && look.artH > 0)
        look.maxW = 1
        look.maxH = 1
        compare(look.innerW, 0)
        compare(look.innerH, 0)
        compare(look.artW, 0)
        compare(look.artH, 0)
      } finally {
        w.screenHeight = 480
      }
    }

    function test_folderFocusAfterMenu_data() { return [{tag:"app"}, {tag:"settings", settings:true}] }
    function test_folderFocusAfterMenu(data) {
      w.toggleFolder(child(w, i => i instanceof FolderIcon && !i.drive))
      var popup = child(w, i => i instanceof FolderPopup)
      var keys = popup.children.find(i => i.focus)
      waitUntil(() => keys.activeFocus)
      if (data.settings) w.openSettingsMenu(body)
      else {
        var icon = child(w, i => i instanceof AppIcon && i.key === "w")
        w.openMenu(icon, icon.item, icon.ws)
      }
      var menu = findChild(w, "spacedockMenu")
      waitUntil(() => menu.activeFocus && !keys.activeFocus)
      w.closeMenu()
      waitUntil(() => w.folderOpen && keys.activeFocus, 500)
    }

    function test_selectedSide_data() {
      return [{tag:"shelf", width:1800}, {tag:"overflow", width:300}, {tag:"section", width:1800, local:true}]
    }
    function test_selectedSide(data) {
      var a = {key:"x", address:"0xa", ws:1, toplevel:{title:"A"}, focused:false}
      var b = {key:"x", address:"0xb", ws:data.local ? 1 : 2, toplevel:{title:"B"}, focused:true}
      fake.windows = [a, b]
      fake.shelf = Model.shelfItems(fake.pins, fake.windows)
      w.width = data.width
      checkGeometry()
      if (data.local) w.openMenu(body, fake.sections[0].items.find(i => i.key === "x"), 1)
      else if (w.fit.overflow) contextMenu(overflowRow("app", "shelf"), true)
      else w.openMenu(child(w, i => i instanceof AppIcon && i.ws === -1 && i.key === "x"), fake.shelf[0], -1)
      var menu = findChild(w, "spacedockMenu")
      waitUntil(() => menu.activeFocus)
      menu.moveSelection(1)
      compare(menu.currentIndex, 2)
      verify(w.menuEntries[2].checked)
      // The check follows focus. The keyboard selection stays with B.
      a = Object.assign({}, a, {focused:true})
      b = Object.assign({}, b, {focused:false})
      fake.windows = [b, a]
      verify(w.menuEntries[1].checked && !w.menuEntries[2].checked)
      compare(menu.currentIndex, 2)
      if (!data.local) {
        fake.windows = [Object.assign({}, a, {ws:3}), b]
        fake.shelf = Model.shelfItems(fake.pins, fake.windows)
        compare(w.menuEntries[1].text, "[3] A")
      }
      menu.activate(menu.currentIndex)
      compare(fake.lastAction, b.ws + "/0xb")
    }

    function test_overflowSelection_data() {
      return [{tag:"count"}, {tag:"reorder", reorder:true}, {tag:"gone", gone:true}]
    }
    function test_overflowSelection(data) {
      overflowRow("app", "shelf")
      var list = child(findChild(w, "spacedockOverflow"), i => i instanceof ListView)
      list.currentIndex++
      compare(list.currentItem.value.key, "y")
      if (data.reorder || data.gone) {
        fake.shelf = [fake.shelf[2], fake.shelf[0], data.gone ? {key:"other", windows:[]} : fake.shelf[1]]
        // Before the list catches up, Enter must not select the new occupant.
        list.currentItem.activate(false)
        compare(fake.lastAction, "")
      } else {
        var count = list.count
        fake.windows = fake.windows.concat([{key:"f", ws:1}])
        waitUntil(() => list.count !== count)
      }
      if (data.gone) {
        waitUntil(() => list.currentIndex === -1, 500)
        verify(!list.currentItem && !fake.lastAction)
        return
      }
      waitUntil(() => list.currentItem && list.currentItem.value?.key === "y", 500)
      list.currentItem.activate(false)
      compare(fake.lastAction, "shelf/y")
    }

    function test_overflowScroll() {
      fake.shelf = Array.from({length:40}, (_, i) => ({key:"app" + i, windows:[]}))
      overflowRow("app", "shelf")
      var list = child(findChild(w, "spacedockOverflow"), i => i instanceof ListView)
      list.currentIndex += 30
      function selectedVisible() {
        var row = list.currentItem
        return row && row.value?.key === "app30" && row.y >= list.contentY
          && row.y + row.height <= list.contentY + list.height
      }
      waitUntil(selectedVisible, 500)
      var count = list.count
      fake.windows = fake.windows.concat([{key:"f", ws:1}])
      waitUntil(() => list.count !== count && selectedVisible(), 500)
      list.contentY = 0
      list.activateSelection(false)
      compare(fake.lastAction, "")
      waitUntil(selectedVisible, 500)
      list.activateSelection(false)
      compare(fake.lastAction, "shelf/app30")
    }

    function test_autoHeight() {
      fake.config = fake.normalize({iconSize:64, folders:[{path:"/one"}], trash:false, menuButton:"hidden", shelf:false})
      fake.pins = {}
      fake.shelf = []
      fake.driveFolders = []
      fake.tailnet = {devices:[]}
      fake.windows = Array.from({length:28}, (_, i) => ({key:"app" + i, ws:1}))
      w.width = 800
      checkGeometry()
      compare(w.iconSize, 24)
      w.toggleOverflow()
      var popup = findChild(w, "spacedockOverflow")
      var list = child(popup, i => i instanceof ListView)
      list.currentIndex = popup.entries.findIndex(e => e.kind === "folder")
      var menu = contextMenu(list.currentItem, true)
      menu.moveSelection(-1)
      var view = child(menu, i => i instanceof Flickable)
      var row = child(menu, i => i.modelData && i.modelData.text === "folder.remove")
      function fullyVisible() {
        var y = row.mapToItem(view, 0, 0).y
        return y >= 0 && y + row.height <= view.height
      }
      waitUntil(() => view.contentY > 0 && fullyVisible())
      var previousHeight = view.height
      fake.activeWs = 2
      waitUntil(() => w.iconSize === 64 && view.height < previousHeight && fullyVisible(), 500)
      compare(w.menuEntries[menu.currentIndex].text, "folder.remove")
      // Scrolling can hide the selection before the next key event.
      view.contentY -= 1
      verify(!fullyVisible())
      menu.activate(menu.currentIndex)
      compare(fake.lastAction, "")
    }

    function test_smartDialog_data() { return test_dockEdge_data() }
    function test_smartDialog(data) {
      var monitor = {name:"test", x:0, y:0, width:1920, height:1080, scale:1, activeWorkspace:{id:1}}
      var other = Object.assign({}, monitor, {name:"other", x:1920, activeWorkspace:{id:11}})
      Hyprland.monitors = {values:[monitor, other]}
      w.screenWidth = monitor.width
      w.screenHeight = monitor.height
      w.width = Qt.binding(() => w.vertical ? w.implicitWidth : w.screenWidth)
      fake.config = fake.normalize({autohide:"smart", position:data.edge})
      var parent = {wayland:{appId:"app"}, workspace:{id:1}, monitor:monitor, lastIpcObject:{at:[240,200], size:[1024,500]}}
      const at = {top:[600,10], bottom:[600,790], left:[10,300], right:[1370,300]}
      var dialog = {wayland:{appId:"app", parent:parent.wayland}, workspace:{id:1}, monitor:monitor,
                    lastIpcObject:{at:at[data.edge], size:[540,280]}}
      try {
        Hyprland.toplevels = {values:[parent, dialog]}
        verify(w.covered)
        waitUntil(() => !w.shown && w.visibleExtent <= 0, 1000)
        compare(w.exclusiveZone, 0)
        for (var change of [{workspace:{id:2}}, {monitor:other},
                            {lastIpcObject:Object.assign({}, dialog.lastIpcObject, {hidden:true})},
                            {lastIpcObject:Object.assign({}, dialog.lastIpcObject, {mapped:false})}]) {
          Hyprland.toplevels = {values:[parent, Object.assign({}, dialog, change)]}
          verify(!w.covered && w.shown)
        }
      } finally {
        Hyprland.toplevels = {values:[]}
        fake.config = fake.normalize(fake.defaults)
        w.width = 1800
        w.screenWidth = 0
        w.screenHeight = 480
      }
    }

    function test_dockEdge_data() {
      return ["bottom", "top", "left", "right"].map(edge => ({tag:edge, edge:edge}))
    }
    function test_dockEdge(data) {
      const side = ["left", "right"].includes(data.edge)
      const first = ["left", "top"].includes(data.edge)
      // Independent dimensions for the window and its output.
      w.screenWidth = side ? 900 : 1800
      w.screenHeight = side ? 1800 : 900
      w.width = Qt.binding(() => w.vertical ? w.implicitWidth : w.screenWidth)
      function inside(item, parent) {
        verify(item.visible && item.width > 0 && item.height > 0)
        verify(item.x >= 0 && item.x + item.width <= parent.width, "horizontal bounds " + item + " " + item.x + "+" + item.width + " of " + parent.width)
        verify(item.y >= 0 && item.y + item.height <= parent.height, "vertical bounds")
        if (first) verify(w.across(item) >= w.dockExtent + w.gap, "overlaps dock")
        else verify(w.across(item) + (side ? item.width : item.height)
          <= (side ? parent.width : parent.height) - w.dockExtent - w.gap, "overlaps dock")
      }
      try {
        fake.config = fake.normalize(Object.assign({}, fake.defaults, {position:data.edge}))
        waitUntil(() => w.lengthOf(body) === w.fit.width && w.fitInput.available === 1800)
        compare(w.vertical, side)
        compare(w.exclusiveZone, w.dockExtent)
        compare(w.across(body), first ? w.edgeGap : w.panelDepth - w.dockExtent)
        compare(w.along(body), Math.round((1800 - w.fit.width) / 2))
        const section = w.workspaceDrag.sections.itemAt(0)
        const next = w.workspaceDrag.sections.itemAt(1)
        const running = child(section, i => i instanceof AppIcon && i.key === "w")
        checkIndicatorGap(running)
        const axis = w.across(centre(child(running, i => i instanceof SmoothIcon)))
        for (const type of [FolderIcon, TrashIcon, TailnetGroup]) {
          const item = child(w, i => i instanceof type)
          const art = child(item, i => i instanceof SmoothIcon && i.visible)
          compare(w.across(centre(art)), axis)
        }
        const a = child(section, i => i instanceof AppIcon && i.key === "a")
        const b = child(section, i => i instanceof AppIcon && i.key === "b")
        compare(w.along(centre(b)) - w.along(centre(a)), w.cellSize)
        compare(w.across(centre(a)), w.across(centre(b)))
        compare(w.targetAt(centre(a)), "1")
        compare(w.targetAt(centre(next)), "2")
        const at = centre(a)
        const away = w.pointAt(w.along(at), w.across(at) + w.inward * 2 * w.slotSize)
        compare(w.targetAt(away), "")
        const slot = w.pointAt(w.along(at) + 1, w.across(at))
        w.gridMove(slot)
        compare(w.dropIndex, 1)
        compare(w.dropTarget, "1")
        w.gridEnd()
        w.workspaceDrag.start(section, at)
        w.workspaceDrag.move(w.pointAt(w.along(at) + next.length, w.across(at)))
        verify(w.workspaceDrag.valid)
        compare(w.workspaceDrag.to, 1)
        w.workspaceDrag.cancel()
        waitUntil(() => !w.dragging)
        w.hoverIcon(a, "Long name ".repeat(80))
        const tip = findChild(w, "nameTip")
        inside(tip, w)
        w.openSettingsMenu(a)
        const overlay = child(w, i => i instanceof DockOverlay)
        const menu = findChild(w, "spacedockMenu")
        inside(menu, overlay)
        const entry = w.menuEntries.find(e => e.submenu)
        compare(entry.submenu.find(e => e.checked).text, "settings.option." + data.edge)
        w.closeMenu()
        w.previewSection = next
        const preview = child(w, i => i instanceof Preview)
        inside(preview, overlay)
        w.closePreview()
        const folder = child(w, i => i instanceof FolderIcon && !i.drive)
        w.toggleFolder(folder)
        const entries = [{ name:"x", path:"/one/x", size:0, dir:false }]
        child(folder, i => i instanceof FolderListing).result = { count:1, items:entries, partial:false }
        const pop = child(w, i => i instanceof FolderPopup)
        compare(pop.view, "fan")
        inside(pop, overlay)
        pop.lookEntry = entries[0]
        const look = child(w, i => i instanceof QuickLook)
        inside(look, overlay)
        verify(look.x + look.width <= pop.x || pop.x + pop.width <= look.x
          || look.y + look.height <= pop.y || pop.y + pop.height <= look.y)
        w.closeFolder()
        file.urls = ["file:///New/"]
        dragTo(folder)
        const check = findChild(w, "folderDropCheck")
        check.exited(0, 0)
        check.running = false
        const zone = findChild(w, "pinFolder")
        dragTo(zone)
        verify(zone.selected)
        compare(file.Drag.drop(), Qt.CopyAction)
        compare(fake.lastAction, "pin:/New")
        fake.minimizedWindows = [
          { key:"editor", address:"0xa1", size:[1200, 800], title:"Draft" },
          { key:"foot", address:"0xa2", size:[800, 1200], title:"Terminal" }
        ]
        waitUntil(() => w.fit.rows.minimized.count === 2 && w.lengthOf(body) === w.fit.width)
        const cards = child(w, i => i instanceof MinimizedGroup)
        const draft = child(cards, i => i.key === "0xa1")
        const terminal = child(cards, i => i.key === "0xa2")
        compare(w.along(centre(terminal)) - w.along(centre(draft)), w.cellSize)
        compare(w.across(centre(terminal)), w.across(centre(draft)))
        verify(!cards.collapsed && draft.enabled && terminal.enabled)
        fake.minimizedWindows = fake.minimizedWindows.concat([{ key:"editor", address:"0xa3", title:"Notes" }])
        waitUntil(() => cards.collapsed && cards.visibleCount === 3 && w.lengthOf(body) === w.fit.width)
        compare(cards.rowLength, Fit.stackWidth(w.fit, 3))
        compare(w.along(centre(terminal)) - w.along(centre(draft)), Fit.stackStep(Fit.stackSize(w.iconSize)))
        compare(w.across(centre(terminal)) - w.across(centre(draft)), w.inward * cards.rise)
        verify(!draft.enabled && !terminal.enabled)
        fake.minimizedWindows = []
        waitUntil(() => !child(w, i => i instanceof MinimizedGroup))
        if (side) w.screenHeight = 300
        else w.screenWidth = 300
        waitUntil(() => w.fit.overflow && w.lengthOf(body) === w.fit.width)
        w.toggleOverflow()
        inside(findChild(w, "spacedockOverflow"), overlay)
      } finally {
        fake.minimizedWindows = []
        w.closePreview()
        w.closeFolder()
        w.closeMenu()
        w.hoverIcon(null, "")
        fake.config = fake.normalize(fake.defaults)
        w.width = 1800
        w.screenWidth = 0
        w.screenHeight = 480
      }
    }

    function test_dockPower_data() {
      return [{tag:"asleep", report:{dpmsStatus:false}}, {tag:"disabled", report:{dpmsStatus:true, disabled:true}}]
    }
    function test_dockPower(data) {
      function output(name, report) {
        return {name:name, x:0, y:0, width:1920, height:1080, scale:1, activeWorkspace:{id:1}, lastIpcObject:report}
      }
      var here = output("test", {dpmsStatus:true}), other = output("other", {dpmsStatus:true})
      Hyprland.monitors = {values:[here, other]}
      w.toggleFolder(child(w, i => i instanceof FolderIcon && !i.drive))
      w.openSettingsMenu(body)
      var grab = child(w, i => i instanceof HyprlandFocusGrab)
      verify(w.menuOpen && w.folderOpen && grab.active)
      Hyprland.monitors = {values:[output("test", {}), output("other", data.report)]}
      verify(w.menuOpen && w.folderOpen && grab.active)
      Hyprland.monitors = {values:[output("test", data.report), other]}
      verify(!w.menuOpen && !w.folderOpen && !w.shown)
      compare(grab.active, false)
      Hyprland.monitors = {values:[here, other]}
      verify(!w.obscured && !w.menuOpen && !w.folderOpen)
    }

    function test_trashBadge() {
      var trash = child(w, i => i instanceof TrashIcon)
      var badge = child(trash, i => i.objectName === "trashCountBadge")
      var label = child(badge, i => i instanceof Text)
      var oldStyleRadius = Commons.Style.cornerRadius
      var oldDockRadius = fake.radius
      var oldCount = fake.trash.count
      var oldPalette = fake.iconPalette
      try {
        fake.iconPalette = {
          background: "#c5cbd0", accent: "#9b3200",
          badgeFill: "#f3e2d3", badgeBorder: "#d7a98f", badgeText: "#9b3200"
        }
        // Manual dock rounding rounds the badge even on a square Omarchy theme.
        Commons.Style.cornerRadius = 0
        fake.radius = 12
        fake.trash.count = 5
        verify(badge.visible)
        compare(badge.radius, badge.height / 2)
        verify(badge.antialiasing)
        compare(badge.width, badge.height)
        compare(label.text, "5")
        verify(!label.font.bold)
        compare(String(badge.color), "#f3e2d3")
        compare(String(badge.border.color), "#d7a98f")
        compare(String(label.color), "#9b3200")
        verify(badge.x >= 0 && badge.y >= 0 && badge.x + badge.width <= trash.width && badge.y + badge.height <= trash.height)

        // Multi-digit counts widen into a pill; square dock corners square the badge.
        fake.trash.count = 120
        compare(label.text, "99+")
        verify(badge.width > badge.height)
        Commons.Style.cornerRadius = 8
        fake.radius = 0
        compare(badge.radius, 0)
        verify(!badge.antialiasing)
      } finally {
        Commons.Style.cornerRadius = oldStyleRadius
        fake.radius = oldDockRadius
        fake.trash.count = oldCount
        fake.iconPalette = oldPalette
      }
    }

    function test_minimizedStack() {
      const windows = Array.from({length: 5}, (_, i) => ({
        key: "editor", address: "0xb" + i, title: "Doc " + i, toplevel: {}
      }))
      try {
        w.width = 1100
        fake.config = fake.normalize({ folders: [], tailnet: false, shelf: false })
        fake.driveFolders = []
        fake.pins = {}
        fake.minimizedWindows = windows
        checkGeometry()
        const group = child(w, i => i instanceof MinimizedGroup)
        const first = child(group, i => i.key === "0xb0")
        const last = child(group, i => i.key === "0xb4")
        verify(group.collapsed && !last.visible && !first.enabled)
        compare(group.visibleCount, 3)
        const start = group.mapToItem(w, 0, 0).x
        const left = body.start
        fake.animates = true
        mouseMove(group, group.width / 2, group.height / 2)
        waitUntil(() => !group.collapsed && group.unfold > 0 && group.unfold < 1, 1200)
        verify(!first.enabled && !last.enabled)
        waitUntil(() => group.unfold === 1 && last.enabled)
        checkGeometry()
        compare(group.visibleCount, windows.length)
        compare(w.anchorItem, group.parent)
        compare(group.mapToItem(w, 0, 0).x, start)
        compare(centre(last).x - centre(first).x, 4 * (w.cellSize))
        mouseMove(last, last.width / 2, last.height / 2)
        waitUntil(() => w.hovered === last)
        compare(w.hoveredName, "editor — Doc 4")
        mouseMove(w, 0, 0)
        waitUntil(() => {
          verify(Math.abs(body.start - left) <= 1, "dock shifted while folding: " + (body.start - left))
          return group.collapsed && group.unfold === 0 && w.centring === 1
        })
        checkGeometry()
        verify(!last.visible && !w.hovered)

        // Removing the front card promotes another window without a second
        // stack or a stale tile. Two remaining windows open on their own.
        fake.minimizedWindows = windows.slice(1)
        waitUntil(() => group.slotCount === 4 && group.visibleCount === 3)
        verify(child(group, i => i.key === "0xb3").visible)
        fake.minimizedWindows = windows.slice(3)
        waitUntil(() => group.slotCount === 2 && !group.collapsed && last.enabled)
        checkGeometry()
      } finally {
        mouseMove(w, 0, 0)
        fake.animates = false
        fake.minimizedWindows = []
        waitUntil(() => !child(w, i => i instanceof MinimizedGroup))
      }
    }

    // A restored window trades its card for an icon of the same length. The
    // dock must hold still meanwhile, even with the pointer on the cards.
    function test_minimizedTransfer() {
      const cards = [1, 2].map(n => ({ key:"editor", address:"0xc" + n, title:"Doc " + n, toplevel:{} }))
      try {
        fake.minimizedWindows = cards
        waitUntil(() => !!child(w, i => i instanceof MinimizedGroup))
        checkGeometry()
        const group = child(w, i => i instanceof MinimizedGroup)
        const start = body.start, length = body.length
        function transfer(windows, minimized, over) {
          fake.windows = windows
          fake.minimizedWindows = minimized
          let frames = 0
          waitUntil(() => {
            verify(Math.abs(body.start - start) <= 1, "dock moved by " + (body.start - start))
            verify(Math.abs(body.length - length) <= 1, "dock resized by " + (body.length - length))
            // A click is rarely perfectly still.
            if (over) w.pickAnchor(group.mapToItem(body, group.width / 2, group.height / 2))
            return ++frames > 5 && w.fit.width === length && body.length === length
              && group.slotCount === minimized.length && !w.workspaceDrag.sections.itemAt(0).changing
          })
        }
        fake.animates = true
        w.holdAnchor(group.parent)
        transfer([{ key:"w", ws:1 }, { key:"editor", ws:1, address:"0xc1" }], [cards[1]], true)
        verify(!!child(w, i => i instanceof AppIcon && i.key === "editor"))
        w.holdAnchor(w.workspaceDrag.sections.itemAt(0))
        transfer([{ key:"w", ws:1 }], [cards[1], cards[0]], false)
      } finally {
        fake.animates = false
        fake.minimizedWindows = []
        waitUntil(() => !child(w, i => i instanceof MinimizedGroup))
      }
    }

    property list<string> originTags: ["omarchy-titlebar*", "omarchy-minimized-from-5"]
    function test_minimizedPin() {
      Hyprland.monitors = {values: [{ name:"test", activeWorkspace:{id:2} }]}
      const handle = {}
      const tags = Model.ipcList(originTags)
      const win = { key:"music", address:"0xab", toplevel:handle, originWs:Model.minimizedOrigin(tags) }
      try {
        compare(win.originWs, 5)
        fake.activeWs = 2
        fake.pins = {"5":["music"]}
        fake.minimizedWindows = [win]
        checkGeometry()
        const pin = child(w, i => i instanceof AppIcon && i.key === "music" && i.ws === 5)
        verify(pin.item.pinned && pin.minimized)
        const mark = child(pin, i => i.hollow === true)
        verify(mark && mark.border.width > 0 && mark.color.a === 0)
        w.openMenu(pin, pin.item, pin.ws)
        const back = w.menuEntries.find(e => e.text === "menu.restoreToSpace")
        verify(!!back)
        back.run()
        compare(fake.lastAction, "restore:5/0xab")
        w.closeMenu()
        const tile = child(w, i => i.key === win.address)
        w.openMinimizedMenu(tile, win)
        w.menuEntries[0].run()
        compare(fake.lastAction, "restore:2/0xab")
        fake.minimizedWindows = []
        fake.windows = [{ key:"music", address:win.address, toplevel:handle, ws:2, focused:true }]
        checkGeometry()
        verify(!pin.minimized && pin.item.pinned && !child(pin, i => i.hollow === true))
        const here = child(w, i => i instanceof AppIcon && i.key === "music" && i.ws === 2)
        verify(!here.item.pinned && here.focused && !!child(here, i => i.bar === true))
        // The pin now leads to workspace 2 and says so with one faint dot.
        compare(pin.awayWs, 2)
        const faint = child(pin, i => i.bar === false)
        verify(faint && !faint.hollow && faint.opacity < 1)
        verify(!child(pin, i => i.bar === true))
        w.openMenu(pin, pin.item, pin.ws)
        compare(w.menuEntries.map(e => e.header !== undefined ? "---" : e.text),
          ["---", "[2] menu.window", "---", "menu.bringHere", "menu.newWindow", "menu.pinHere", "menu.pinShelf"])
        w.menuEntries[1].run()
        compare(fake.lastAction, "2/0xab")
        w.menuEntries[3].run()
        compare(fake.lastAction, "bring:0xab>5")
        w.menuEntries[4].run()
        compare(fake.lastAction, "go:5/launch:music")
        fake.singleWindowApps = {music: true}
        w.openMenu(pin, pin.item, pin.ws)
        verify(!w.menuEntries.some(e => e.text === "menu.newWindow"))
        // With a window at home too, both are listed and only it minimizes.
        const second = { key:"music", address:"0xac", toplevel:{}, ws:5 }
        fake.windows = fake.windows.concat([second])
        checkGeometry()
        compare(pin.awayWs, 0)
        w.openMenu(pin, pin.item, pin.ws)
        compare(w.menuEntries.slice(1, 3).map(e => e.text), ["[5] menu.window", "[2] menu.window"])
        const min = w.menuEntries.find(e => e.text === "menu.minimize")
        verify(!min.submenu)
        min.run()
        compare(fake.lastAction, "min:5/0xac")
      } finally {
        fake.minimizedWindows = []
        fake.singleWindowApps = {}
        w.closeMenu()
      }
    }

    function test_workspaceNumber() {
      const section = child(w, i => i instanceof Section && i.ws === 2)
      const number = child(section, i => i instanceof MouseArea && i.preventStealing)
      function at(item) { return item.mapToItem(w, item.width / 2, item.height / 2) }
      function press(times, button) {
        const p = at(number)
        // QtTest spaces separate clicks out so they never pair up.
        if (times === 2) mouseDoubleClickSequence(w, p.x, p.y)
        else mouseClick(w, p.x, p.y, button || Qt.LeftButton)
        const done = fake.lastAction
        fake.lastAction = ""
        return done
      }
      compare(press(1), "go:2;")
      compare(press(2), "go:2;start:2;")
      fake.config = fake.normalize(Object.assign({}, fake.defaults, {workspaceLaunch: "single"}))
      checkGeometry()
      compare(press(2), "go:2;")
      // The right button offers it apart from the dock's own entries.
      compare(press(1, Qt.RightButton), "")
      verify(w.menuOpen)
      compare(w.menuEntries.map(e => e.header !== undefined ? "---" : e.text).slice(0, 3),
        ["menu.startPins", "---", "settings.position"])
      w.menuEntries[0].run()
      compare(fake.lastAction, "start:2;")
      w.openSettingsMenu(body)
      compare(w.menuEntries[0].text, "settings.position")
    }

    function test_minimized() {
      var here = { name: "test", x: 0, y: 0, width: 1800, height: 1080, scale: 1,
        activeWorkspace: { id: 1 }, lastIpcObject: { solitaryBlockedBy: [], dpmsStatus: true } }
      Hyprland.monitors = { values: [here] }
      try {
        // Nothing minimized: tray stays unloaded.
        fake.minimizedWindows = []
        wait(20)
        verify(!child(w, i => i instanceof MinimizedGroup))

        var t1 = { title: "Draft" }, t2 = { title: "Terminal" }
        var m1 = { key: "editor", ws: 0, minimized: true, originWs: 3, address: "0xa1", size: [1200, 800], title: "Draft", toplevel: t1 }
        var m2 = { key: "foot", ws: 0, minimized: true, originWs: 1, address: "0xa2", size: [800, 1200], title: "Terminal", toplevel: t2 }
        fake.minimizedWindows = [m1, m2]
        waitUntil(() => !!child(w, i => i instanceof MinimizedGroup))
        var group = child(w, i => i instanceof MinimizedGroup)
        verify(group.visible && group.visibleCount === 2)
        compare(w.fit.rows.minimized.count, 2)
        waitUntil(() => Math.round(body.width) === w.fit.width)

        // Context menu for m1 (originWs 3 != monitorWs 1): Restore here, Restore to workspace 3, Close.
        w.openMinimizedMenu(group, m1)
        waitUntil(() => w.menuOpen)
        compare(w.menuEntries.map(e => e.header !== undefined ? "---" : e.text),
          ["---", "menu.restoreHere", "menu.restoreToSpace", "---", "menu.close"])
        compare(w.menuEntries[0].header, "Draft")
        verify(w.menuEntries[1].defaultAction === true)
        fake.lastAction = ""
        w.menuEntries[2].run()
        compare(fake.lastAction, "restore:3/0xa1")

        // Context menu for m2 (originWs 1 == monitorWs 1): omits redundant Restore to workspace 1.
        w.openMinimizedMenu(group, m2)
        compare(w.menuEntries.map(e => e.header !== undefined ? "---" : e.text),
          ["---", "menu.restoreHere", "---", "menu.close"])
        fake.lastAction = ""
        w.menuEntries[1].run()
        compare(fake.lastAction, "restore:1/0xa2")
        w.menuEntries[3].run()
        compare(fake.lastAction, "closeMin:0xa2")

        // Disappearing while menu is open closes the menu.
        fake.minimizedWindows = [m1]
        verify(!w.menuOpen)

        // App menu exposes Minimize (single window and multi-window submenu).
        var w1 = { key: "a", ws: 1, address: "0x1", focused: true, toplevel: { title: "One" } }
        var w2 = { key: "a", ws: 1, address: "0x2", focused: false, toplevel: { title: "Two" } }
        fake.windows = [w1]
        w.openMenu(body, fake.sections[0].items[0], 1)
        var minSingle = w.menuEntries.find(e => e.text === "menu.minimize")
        verify(!!minSingle && !minSingle.submenu)
        fake.lastAction = ""
        minSingle.run()
        compare(fake.lastAction, "min:1/0x1")

        fake.windows = [w1, w2]
        w.openMenu(body, fake.sections[0].items[0], 1)
        var minSub = w.menuEntries.find(e => e.text === "menu.minimize")
        verify(!!minSub && Array.isArray(minSub.submenu))
        compare(minSub.submenu.map(e => e.header !== undefined ? "---" : e.text),
          ["One", "Two", "---", "menu.minimizeAll"])
        fake.lastAction = ""
        minSub.submenu[1].run()
        compare(fake.lastAction, "min:1/0x2")

        // Narrow screen overflows minimized windows into » where they remain actionable.
        fake.minimizedWindows = [m1, m2]
        w.width = 180
        verify(w.fit.overflow)
        var hiddenMin = Fit.hidden(w.fit.source, w.fit).filter(e => e.kind === "minimized")
        compare(hiddenMin.length + w.fit.rows.minimized.count, 2)
        if (hiddenMin.length) {
          w.toggleOverflow()
          verify(w.overflowOpen)
          var targetEntry = hiddenMin[0]
          var targetVal = w.overflowValue(targetEntry)
          fake.lastAction = ""
          w.overflowAction(targetEntry, false, targetVal)
          compare(fake.lastAction, "restore:1/" + targetVal.address)
        }
        w.closeMenu()
        fake.minimizedWindows = []
        waitUntil(() => !child(w, i => i instanceof MinimizedGroup))

        // With animations on, the first minimized tile grows in smoothly and
        // shrinks out without snapping an anchored dock before unloading.
        w.width = 1800
        fake.animates = true
        fake.minimizedWindows = [m1]
        waitUntil(() => !!child(w, i => i instanceof MinimizedGroup))
        group = child(w, i => i instanceof MinimizedGroup)
        verify(group.presence < 1)
        waitUntil(() => group.presence === 1 && Math.round(body.width) === w.fit.width)
        // Anchor on the minimized loader just like hovering over it before click.
        w.holdAnchor(group.parent)
        var beforeStart = body.start
        fake.minimizedWindows = []
        // Anchor releases smoothly via centring instead of teleporting on hide.
        compare(w.anchorItem, null)
        verify(Math.abs(body.start - beforeStart) <= 2)
        // Still mounted while the exit animation runs, then unloaded once finished.
        verify(!!child(w, i => i instanceof MinimizedGroup))
        waitUntil(() => !child(w, i => i instanceof MinimizedGroup) && w.centring === 1)
      } finally {
        fake.animates = false
        fake.minimizedWindows = []
        fake.windows = [{ key: "w", ws: 1 }]
        Hyprland.monitors = { values: [] }
        w.closeMenu()
      }
    }

    function test_onboarding() {
      try {
        // Variant 1: Omarchy dock auto-hidden on first run. The bubble
        // points to the launcher and offers to restore the Omarchy dock.
        fake.config = fake.normalize(Object.assign({}, fake.defaults, { onboardingAutoHid: true }))
        fake.omarchyDockActive = false
        fake.onboardingVisible = true
        fake.lastAction = ""
        waitUntil(() => !!findChild(w, "spacedockOnboarding"))
        var card = findChild(w, "spacedockOnboarding")
        verify(card.visible && card.width > 0 && card.height > 0)
        var primary = findChild(card, "onboardingPrimary")
        var secondary = findChild(card, "onboardingSecondary")
        var body = findChild(card, "onboardingBody")
        var beak = findChild(card, "onboardingBeak")
        var title = findChild(card, "onboardingTitle")
        compare(primary.label, "onboarding.disable")
        compare(secondary.label, "onboarding.restoreDock")
        verify(body.text.includes("onboarding.autoHidBody") && body.text.includes("onboarding.disableHint"))
        verify(body.text.includes("onboarding.settingsBody") && body.text.includes("onboarding.restoreHint"))
        verify(beak.visible)
        compare(title.mapToItem(card, 0, 0).x, body.mapToItem(card, 0, 0).x)
        mouseClick(findChild(card, "onboardingDetails"))
        verify(body.text.includes("onboarding.privacy") && body.text.includes("onboarding.settingsBody"))
        mouseClick(findChild(card, "onboardingDetails"))
        // Beak points at the launcher button's horizontal centre.
        var btnCentreX = w.appsAnchor.mapToItem(w.contentItem, w.appsAnchor.width / 2, 0).x
        var beakCentreX = card.x + beak.x + beak.width / 2
        verify(Math.abs(beakCentreX - btnCentreX) <= 3)
        // Secondary action restores Omarchy dock and dismisses.
        secondary.clicked()
        compare(fake.lastAction, "omarchyDock:on;")
        waitUntil(() => !findChild(w, "spacedockOnboarding"))

        // Variant 2: Omarchy dock still active -> offers to turn it off.
        fake.config = fake.normalize(fake.defaults)
        fake.omarchyDockActive = true
        fake.onboardingVisible = true
        fake.lastAction = ""
        waitUntil(() => !!findChild(w, "spacedockOnboarding"))
        card = findChild(w, "spacedockOnboarding")
        verify(findChild(card, "onboardingBody").text.includes("onboarding.turnOffBody"))
        compare(findChild(card, "onboardingPrimary").label, "onboarding.disable")
        compare(findChild(card, "onboardingKeep").label, "onboarding.keepBoth")
        compare(findChild(card, "onboardingSecondary").label, "onboarding.turnOff")
        findChild(card, "onboardingPrimary").clicked()
        compare(fake.lastAction, "omarchyDock:minimize;")
        waitUntil(() => !findChild(w, "spacedockOnboarding"))

        // Close button (✕) dismisses cleanly.
        fake.omarchyDockActive = false
        fake.onboardingVisible = true
        fake.lastAction = ""
        waitUntil(() => !!findChild(w, "spacedockOnboarding"))
        mouseClick(findChild(findChild(w, "spacedockOnboarding"), "onboardingClose"))
        compare(fake.lastAction, "dismiss;")
        waitUntil(() => !findChild(w, "spacedockOnboarding"))

        // Variant 3: The settings tip omits the hidden apps button.
        fake.config = fake.normalize(Object.assign({}, fake.defaults, { menuButton: "hidden" }))
        fake.omarchyDockActive = false
        fake.onboardingVisible = true
        fake.settingsOpen = false
        fake.lastAction = ""
        waitUntil(() => !!findChild(w, "spacedockOnboarding"))
        card = findChild(w, "spacedockOnboarding")
        compare(findChild(card, "onboardingTitle").text, "onboarding.settingsTitle")
        verify(!findChild(card, "onboardingDetails").visible)
        compare(findChild(card, "onboardingBody").text, "onboarding.settingsBodyNoButton\nonboarding.terminal")
        compare(findChild(card, "onboardingPrimary").label, "onboarding.openSettings")
        compare(findChild(card, "onboardingSecondary").label, "onboarding.gotIt")
        verify(Math.abs(card.x - Math.round(w.bodyStart)) <= 2)

        // Constrained height keeps action buttons inside the card geometry.
        card.maxHeight = 140
        wait(20)
        primary = findChild(card, "onboardingPrimary")
        secondary = findChild(card, "onboardingSecondary")
        verify(primary.mapToItem(card, 0, primary.height).y <= card.height)
        verify(secondary.mapToItem(card, 0, secondary.height).y <= card.height)
        primary.clicked()
        compare(fake.lastAction, "dismiss;")
        verify(fake.settingsOpen)
        compare(fake.settingsPage, "behavior")
        waitUntil(() => !findChild(w, "spacedockOnboarding"))

        // Opening Settings hides onboarding in isolation (without another screen set).
        fake.settingsOpen = true
        fake.onboardingScreen = ""
        fake.onboardingVisible = true
        wait(20)
        verify(!findChild(w, "spacedockOnboarding"))

        // Another screen owning onboarding keeps it hidden on this window.
        fake.settingsOpen = false
        fake.onboardingScreen = "OTHER"
        wait(20)
        verify(!findChild(w, "spacedockOnboarding"))

        // All four dock edges keep the speech bubble and beak inside the overlay.
        fake.onboardingScreen = ""
        for (const edge of ["top", "bottom", "left", "right"]) {
          fake.config = fake.normalize(Object.assign({}, fake.defaults, { position: edge, onboardingAutoHid: true }))
          waitUntil(() => !!findChild(w, "spacedockOnboarding"))
          card = findChild(w, "spacedockOnboarding")
          beak = findChild(card, "onboardingBeak")
          verify(card.x >= 0 && card.y >= 0 && card.width > 0 && card.height > 0 && beak.visible, edge)
        }
      } finally {
        fake.config = fake.normalize(fake.defaults)
        fake.onboardingVisible = false
        fake.onboardingScreen = ""
        fake.omarchyDockActive = false
        fake.settingsOpen = false
        fake.lastAction = ""
      }
    }
  }
}
