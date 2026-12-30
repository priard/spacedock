.pragma library

// Pure logic of the dock, shared by the QML and the tests: which workspaces
// get a section, what each section and the shelf show, and where an app is
// pinned. An app is pinned in one place only: on the shelf, or in the
// section of one workspace.
//
// pins:    { shelf: [key, ...], "3": [key, ...], ... }  (keys are desktop ids)
// windows: [{ key, ws, address, focused }]               (ws >= 1 only)

var SHELF = "shelf"
var DENSITIES = ["relaxed", "compact", "dense"]

// Omarchy squares its whole UI when Hyprland's rounding is 0; round to at
// least `min` only when the user keeps rounded corners.
function corner(rounding, min) {
  return rounding > 0 ? Math.max(rounding, min) : 0
}

// The dock's own corners: Theme takes Hyprland's rounding, Rounded the
// radius set in the settings, Square none.
function dockRadius(config, rounding) {
  return config.corners === "square" ? 0 : config.corners === "rounded" ? config.radius : Math.max(0, rounding)
}

// A shape inset by `pad` inside one rounded by `outer`: concentric corners,
// so the gap between the two curves stays `pad` all the way round.
function innerRadius(outer, pad) {
  return Math.max(0, outer - pad)
}

function hasBackground(config) {
  return config.background !== "none" && config.opacity > 0
}

function isSpaceId(id) {
  return /^[1-9][0-9]?$/.test(String(id))
}

// Navigation can reach existing workspaces outside the pin/reorder range.
function canVisit(id) {
  return (typeof id === "number" || typeof id === "string")
    && /^[1-9][0-9]{0,9}$/.test(String(id)) && Number(id) <= 2147483647
}

// Omarchy parks minimized windows on this special workspace and tags them with
// `omarchy-minimized-from-<id>` so they can return where they came from.
var MINIMIZED_WORKSPACE = "special:minimized"
var MINIMIZED_THUMBS = 8
var MINIMIZED_THUMB_SIZE = 128

// Hyprland's lastIpcObject supplies Qt sequences, including tags and size.
// Copy them before retaining them across a refresh of the IPC object.
function ipcList(value) {
  return Array.isArray(value) || value instanceof Array ? Array.from(value) : []
}

// One or two windows stay separate even under pressure. A visited stack
// stays open until the pointer leaves the dock or another row needs room.
// A card on its way out still takes a place, but no longer keeps the stack.
function minimizedGroup(count, visit, staying) {
  var foldable = (staying === undefined ? count : staying) >= 3
  return { key: "minimized", extra: true, count: count, visit: visit,
           foldable: foldable, folded: foldable && visit < 0 }
}

function isMinimizedWorkspace(name) {
  return String(name || "") === MINIMIZED_WORKSPACE
}

function minimizedOrigin(tags) {
  if (!Array.isArray(tags)) return 0
  for (var i = 0; i < tags.length; i++) {
    var m = /^omarchy-minimized-from-([1-9][0-9]{0,9})\*?$/.exec(String(tags[i] || ""))
    if (m && canVisit(Number(m[1]))) return Number(m[1])
  }
  return 0
}

function minimizedOriginTags(tags) {
  if (!Array.isArray(tags)) return []
  var out = []
  for (var i = 0; i < tags.length; i++) {
    var tag = String(tags[i] || "")
    if (/^omarchy-minimized-from-[0-9]+$/.test(tag) && out.indexOf(tag) < 0) out.push(tag)
  }
  return out
}

// Plain-text tooltip for a minimized window: bounded and stripped of control
// or directional characters, avoiding duplication when title matches app name.
function minimizedTooltip(appName, title) {
  function clean(s, max) {
    return clip(String(s || "").replace(/[\x00-\x1f\x7f-\x9f\u061c\u200b-\u200f\u202a-\u202e\u2060-\u206f]/g, " "), max)
  }
  var app = clean(appName, 48)
  var win = clean(title, 96)
  if (app && win) return app.toLowerCase() === win.toLowerCase() ? app : app + " — " + win
  return win || app
}

// Every minimized card shares a 16:10 frame, including icon-only cards.
function minimizedCardSize(iconSize) {
  var width = typeof iconSize === "number" && isFinite(iconSize) && iconSize > 0 ? Math.round(iconSize) : 36
  return { width: width, height: Math.round(width * 10 / 16) }
}

// Re-verify a minimized window by its Wayland handle before acting on it.
function liveMinimized(original, minimizedList) {
  if (!original || !original.toplevel || !Array.isArray(minimizedList)) return null
  for (var i = 0; i < minimizedList.length; i++) {
    var w = minimizedList[i]
    if (w && w.toplevel === original.toplevel) return w
  }
  return null
}

// Find a minimized window matching an app icon click: in a workspace section
// only a window minimized from that workspace matches; on the shelf prefer
// one from the active workspace, else any minimized window of that app.
function minimizedMatch(minimizedList, key, ws, activeWs) {
  if (!key || !Array.isArray(minimizedList) || !minimizedList.length) return null
  if (ws >= 1) {
    for (var i = 0; i < minimizedList.length; i++) {
      var w = minimizedList[i]
      if (w && w.key === key && w.originWs === ws) return w
    }
    return null
  }
  var fallback = null
  for (var j = 0; j < minimizedList.length; j++) {
    var m = minimizedList[j]
    if (!m || m.key !== key) continue
    if (activeWs >= 1 && m.originWs === activeWs) return m
    if (!fallback) fallback = m
  }
  return fallback
}

function awayWindows(windows, key, ws) {
  return windows.filter(function(w) { return w.key === key && w.ws !== ws })
}

// What clicking a pin reaches when it has no window right here. A workspace
// pin is the app's home, so it leads to the app wherever it runs: launching
// a single-window app again would only bounce between the two workspaces.
function pinReach(item, ws, windows, minimizedList, activeWs) {
  if (!item || !item.pinned) return { minimized: null, away: [] }
  var minimized = minimizedMatch(minimizedList, item.key, ws, activeWs)
  if (minimized || ws < 1 || item.windows.length) return { minimized: minimized, away: [] }
  var away = awayWindows(windows, item.key, ws)
  return { minimized: away.length ? null : minimizedMatch(minimizedList, item.key, -1, activeWs), away: away }
}

// How long an animation meant to take `ms` runs: "theme" follows Omarchy's
// animations toggle (`omarchy toggle animations`), "reduced" runs it in half
// the time whatever Omarchy says, "off" skips it.
function motionDuration(mode, ms, themeOff) {
  if (mode === "off" || (mode === "theme" && themeOff)) return 0
  return mode === "reduced" ? Math.round(ms / 2) : ms
}

function validFolderPath(path) {
  return typeof path === "string" && path.length <= 4096 &&
    /^(\/|~(\/|$))/.test(path) && !/[\x00-\x1f\x7f]|\/\.\.(?:\/|$)/.test(path)
}

function folderList(raw) {
  return Array.isArray(raw.folders) ? raw.folders : [{ path: "~/Downloads", name: "Downloads", icon: "folder-download" }]
}

function visibleFolder(f) {
  return f && validFolderPath(f.path)
}

// Only offer a shortcut for a single new local path. Compare the expanded
// names but preserve the exact spelling of the dropped directory on disk.
function pinFolderPath(paths, folders, home) {
  if (!paths || paths.length !== 1 || !validFolderPath(paths[0]) || !paths[0].startsWith("/")) return ""
  var path = paths[0].replace(/\/+$/, "")
  if (!path || folders.some(function(f) {
    return f.path.replace(/^~(?=\/|$)/, function() { return home }).replace(/\/+$/, "") === path
  })) return ""
  return path
}

// Edit the original entry. Hidden entries and keys from other versions survive.
function editFolder(raw, index, patch) {
  var list = folderList(raw).slice()
  for (var i = 0; i < list.length; i++) {
    if (!visibleFolder(list[i]) || index-- !== 0) continue
    if (patch) {
      // Copy "__proto__" as ordinary JSON data, then return a plain record.
      var edited = Object.assign(Object.create(null), list[i], patch)
      list[i] = Object.setPrototypeOf(edited, Object.prototype)
    } else list.splice(i, 1)
    return list
  }
  return null
}

// Only a visible bar reserves an edge. A conflict changes the live position,
// never the preference saved on disk.
var DOCK_EDGES = ["top", "bottom", "left", "right"]

function availablePositions(barEdge) {
  return DOCK_EDGES.filter(function(edge) { return edge !== barEdge })
}

function dockPosition(preferred, barEdge) {
  if (preferred !== barEdge) return preferred
  return { top: "bottom", bottom: "top", left: "right", right: "left" }[preferred]
}

// Config from disk: anything unexpected falls back to the default.
function normalizeConfig(raw) {
  var c = raw && typeof raw === "object" ? raw : {}
  var pins = {}
  var seen = Object.create(null)
  var src = c.pins && typeof c.pins === "object" ? c.pins : {}
  // The shelf first: an app pinned twice stays where it is used everywhere.
  var targets = Object.keys(src).filter(isSpaceId)
  if (src[SHELF]) targets.unshift(SHELF)
  targets.forEach(function(t) {
    if (!Array.isArray(src[t])) return
    var list = src[t].filter(function(k) {
      var ok = typeof k === "string" && k.length > 0 && !seen[k]
      if (ok) seen[k] = true
      return ok
    })
    if (list.length) pins[t] = list
  })
  var folders = folderList(c).filter(visibleFolder).map(function(f) {
    // Keep the original spelling on disk. A dragged child needs a clean URI.
    // "/.." can cross a symlink, so leave such entries hidden and untouched.
    var path = f.path.replace(/\/+/g, "/").replace(/\/\.(?=\/|$)/g, "") || "/"
    return Object.assign({
      path: path,
      name: typeof f.name === "string" && f.name ? f.name : path.replace(/\/+$/, "").split("/").pop(),
      icon: typeof f.icon === "string" && /^[a-z0-9-]+$/.test(f.icon) ? f.icon : "folder"
    }, folderOptions(f))
  })
  function choice(v, list, def) { return list.indexOf(v) >= 0 ? v : def || list[0] }
  function number(v, lo, hi, def) {
    return typeof v === "number" && isFinite(v) ? Math.max(lo, Math.min(hi, Math.round(v))) : def
  }
  return {
    // Appearance: the dock's background and corners.
    background: choice(c.background, ["theme", "bar", "black", "accent", "none"]),
    opacity: number(c.opacity, 0, 100, 36),
    blur: c.blur == null || c.blur === true,
    shadow: c.shadow == null || c.shadow === true,
    border: c.background !== "none" && c.border === true,
    corners: choice(c.corners, ["theme", "rounded", "square"]),
    radius: number(c.radius, 0, 32, 12),
    density: choice(c.density, DENSITIES, "compact"),
    // Icons.
    iconSize: number(c.iconSize, 24, 64, 36),
    iconSet: typeof c.iconSet === "string" && /^[a-z0-9_][a-z0-9._+-]*$/.test(c.iconSet) ? c.iconSet : "",
    hover: choice(c.hover, ["scale", "lift", "glow", "none"]),
    attention: choice(c.attention, ["bounce", "pulse", "off"]),
    // Animations: "theme" follows Omarchy's toggle, "reduced" shortens them.
    motion: choice(c.motion, ["theme", "reduced", "off"]),
    // Behaviour: "smart" hides while a window reaches under the dock.
    position: choice(c.position, DOCK_EDGES, "bottom"),
    autohide: choice(c.autohide, ["off", "smart", "always"], "smart"),
    // The button at the dock's start: "menu" (Omarchy menu), "grid"
    // (Omarchy's app launcher) or "hidden".
    menuButton: choice(c.menuButton, ["menu", "grid", "hidden"], "grid"),
    shelf: c.shelf !== false,
    shelfCollapse: c.shelfCollapse !== false,
    collapse: c.collapse !== false,
    // Workspaces 1-5 (as on Omarchy's bar) get a section even when empty.
    defaultSpaces: c.defaultSpaces !== false,
    // What starts an empty workspace's pinned apps from its number: "double"
    // (a single click only goes there) or "single".
    workspaceLaunch: choice(c.workspaceLaunch, ["double", "single"]),
    // Dropping an app's windows on a workspace also goes there; Ctrl flips it.
    dragFollow: c.dragFollow === true,
    // A section with one app folds too; off, that app shows full size.
    collapseSingle: c.collapseSingle === true,
    previews: c.previews !== false,
    minimizedPreviews: c.minimizedPreviews !== false,
    // Coding agents: their state as a badge, their logo on the terminal.
    agentStatus: c.agentStatus !== false,
    agentIcons: c.agentIcons !== false,
    // Each workspace's layout (tiling, scrolling, floating) under its number.
    layoutIcons: c.layoutIcons === true,
    // The tailnet's machines, as a group at the dock's end.
    tailnet: c.tailnet !== false,
    tailnetFold: choice(c.tailnetFold, TAILNET_FOLDS, "folded"),
    // Plugged-in drives, as folders after the folders; one set of folder
    // options for them all.
    drives: c.drives !== false,
    driveFolder: folderOptions(c.driveFolder),
    trash: c.trash !== false,
    trashCount: c.trashCount === true,
    onboardingSeen: c.onboardingSeen === true,
    onboardingAutoHid: c.onboardingAutoHid === true,
    pins: pins,
    folders: folders
  }
}

// "<id> <mode>" lines, one per workspace, as
// omarchy-hyprland-workspace-layout-current prints each mode: { id: mode }.
function parseLayouts(text) {
  var out = {}
  String(text || "").split("\n").forEach(function(line) {
    var m = /^(\d+) (dwindle|scrolling|floating)$/.exec(line.trim())
    if (m) out[m[1]] = m[2]
  })
  return out
}

// The mark under a workspace's number, as Omarchy's bar marks a layout: a
// square tiles, a circle scrolls, a triangle floats. A solid SVG 24 units
// across; the stroke rounds the triangle's corners.
function layoutMark(mode, color) {
  var a = { fill: color, stroke: color, "stroke-width": 1.6, "stroke-linejoin": "round" }
  var shape = mode === "scrolling" ? svgEl("circle", Object.assign({ cx: 12, cy: 12, r: 10.6 }, a))
    : mode === "floating" ? svgEl("path", Object.assign({ d: "M12 1.6L23 21.4H1Z" }, a))
    : svgEl("rect", Object.assign({ x: 1.6, y: 1.6, width: 20.8, height: 20.8, rx: 4 }, a))
  return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"24\" height=\"24\">" + shape + "</svg>"
}

// Each layout's colour from the theme's colors.toml (tiling blue, scrolling
// green, floating magenta), nudged to read 3:1 on bg as a mark; "" when the
// theme has no such colour.
function layoutColor(mode, colors, bg) {
  var name = mode === "scrolling" ? "green" : mode === "floating" ? "magenta" : "blue"
  var c = parseCss((colors || {})[name])
  return c ? toCss(readable(c, bg, 3)) : ""
}

// Where key is pinned: "shelf", a workspace id as a string, or "".
function pinTarget(pins, key) {
  for (var t in pins) if (pins[t].indexOf(key) >= 0) return t
  return ""
}

// Pins with key moved into target ("" unpins it): before the pin at index
// `at` of target as it is now, or at the end when at is missing or -1.
function placePin(pins, key, target, at) {
  var before = pins[target] || []
  var to = at >= 0 && at < before.length ? at : before.length
  if (before.indexOf(key) >= 0 && before.indexOf(key) < to) to--
  var next = {}
  for (var t in pins) {
    var list = pins[t].filter(function(k) { return k !== key })
    if (list.length) next[t] = list
  }
  if (target) {
    var list = (next[target] || []).slice()
    list.splice(to, 0, key)
    next[target] = list
  }
  return next
}

// The labels keep their numbers. Moving the fourth section to the first
// slot rotates [4, 3, 2, 1]: 4 goes to 1, each other id to its predecessor.
// Only visible slots participate, within one Omarchy monitor's block of ten.
function workspacePath(ids, from, to) {
  if (from === to || from < 0 || to < 0 || from >= ids.length || to >= ids.length) return []
  var path = ids.slice(Math.min(from, to), Math.max(from, to) + 1)
  for (var i = 0; i < path.length; i++) {
    if (!isSpaceId(path[i]) || Math.floor((path[i] - 1) / 10) !== Math.floor((path[0] - 1) / 10)
        || (i && path[i] <= path[i - 1])) return []
  }
  return from > to ? path.reverse() : path
}

function rotateSlots(values, path) {
  var out = Object.assign({}, values)
  for (var i = 0; i < path.length; i++) {
    var from = path[i], to = path[(i + path.length - 1) % path.length]
    if (values[from] !== undefined) out[to] = values[from]
    else delete out[to]
  }
  return out
}

// Compare the handle's travel with the halfway point of each neighbour.
// Use resting widths, never the positions of icons sliding under the mouse.
function workspaceGap(widths, spacing, from, dx) {
  var step = dx < 0 ? -1 : 1
  var offset = 0, to = from
  for (var i = from + step; i >= 0 && i < widths.length; i += step) {
    var distance = widths[i] + spacing
    if (Math.abs(dx) < offset + distance / 2) break
    offset += distance
    to = i
  }
  return { to: to, offset: offset * step }
}

// Omarchy gives every monitor its own block of ten workspaces: the first
// monitor it met has 1-10, the next 11-20, and so on. Super + 3 and the bar
// both speak of the third workspace of the monitor's block.
var SLOTS = 10
function spaceBlock(id) {
  return Math.floor((Number(id) - 1) / SLOTS)
}
function spaceSlot(id) {
  return (Number(id) - 1) % SLOTS + 1
}

// Omarchy's monitors/workspaces file, "block\tconnector\tidentity" per line,
// as connector -> block for the monitors plugged in now.
function parseMonitorBlocks(text) {
  var out = {}
  String(text || "").split("\n").forEach(function(line) {
    var m = /^(\d+)\t([^\t]+)\t.+$/.exec(line)
    if (m) out[m[2]] = Number(m[1])
  })
  return out
}

// Until Omarchy has written its file, the workspace a monitor shows is in
// its own block, as the bar decides.
function monitorBlock(blocks, name, activeWs) {
  if (blocks && name && typeof blocks[name] === "number") return blocks[name]
  return activeWs >= 1 ? spaceBlock(activeWs) : 0
}

// Workspaces that get a section: those with pins or windows, the active one
// and the first `base` (Omarchy's default ones), in number order. With a
// place ({ block, monitor }) only the monitor's own block counts, and the
// workspaces of an unplugged monitor visiting this one, as the bar lists them.
function spaceIds(pins, windows, activeWs, base, place) {
  var ids = {}
  var start = place ? place.block * SLOTS : 0
  var own = function(id) { return !place || spaceBlock(id) === place.block }
  for (var i = 1; i <= (base || 0); i++) ids[start + i] = true
  for (var t in pins) if (t !== SHELF && own(t)) ids[t] = true
  windows.forEach(function(w) {
    if (w.ws >= 1 && (own(w.ws) || (place.monitor && w.output === place.monitor))) ids[w.ws] = true
  })
  if (activeWs >= 1) ids[activeWs] = true
  return Object.keys(ids).map(Number).sort(function(a, b) {
    return own(a) === own(b) ? a - b : own(a) ? -1 : 1
  })
}

// A section: its pins first, in pin order, then apps running there unpinned,
// in window order. Each item carries its windows on that workspace.
function buildSections(pins, windows, activeWs, base, place) {
  var byWs = {}
  for (var i = 0; i < windows.length; i++) {
    var w = windows[i]
    if (w.ws < 1) continue
    var bucket = byWs[w.ws]
    if (!bucket) bucket = byWs[w.ws] = { list: [], byKey: Object.create(null) }
    bucket.list.push(w)
    var kw = bucket.byKey[w.key]
    if (kw) kw.push(w)
    else bucket.byKey[w.key] = [w]
  }
  var ids = spaceIds(pins, windows, activeWs, base, place)
  var out = new Array(ids.length)
  for (var s = 0; s < ids.length; s++) {
    var id = ids[s]
    var bucket = byWs[id]
    var here = bucket ? bucket.list : []
    var byKey = bucket ? bucket.byKey : Object.create(null)
    var pinned = pins[String(id)] || []
    var pinnedSet = Object.create(null)
    var seen = Object.create(null)
    var keys = []
    for (var p = 0; p < pinned.length; p++) {
      var pk = pinned[p]
      pinnedSet[pk] = true
      if (!seen[pk]) { seen[pk] = true; keys.push(pk) }
    }
    for (var h = 0; h < here.length; h++) {
      var hk = here[h].key
      if (!seen[hk]) { seen[hk] = true; keys.push(hk) }
    }
    var items = new Array(keys.length)
    for (var k = 0; k < keys.length; k++) {
      var key = keys[k]
      items[k] = { key: key, pinned: !!pinnedSet[key], windows: byKey[key] || [] }
    }
    out[s] = { id: id, active: id === activeWs, running: here.length > 0, items: items }
  }
  return out
}

// The shelf: its pins, each with its windows on every workspace.
function shelfItems(pins, windows) {
  var list = pins[SHELF] || []
  if (!list.length) return []
  var byKey = Object.create(null)
  for (var i = 0; i < windows.length; i++) {
    var w = windows[i]
    var arr = byKey[w.key]
    if (arr) arr.push(w)
    else byKey[w.key] = [w]
  }
  var out = new Array(list.length)
  for (var j = 0; j < list.length; j++) {
    var k = list[j]
    out[j] = { key: k, pinned: true, windows: byKey[k] || [] }
  }
  return out
}

// A menu or asynchronous save can outlive a window, or even its address.
function liveWindows(original, windows, key, ws) {
  var handles = new Set(original.map(function(w) { return w.toplevel }))
  return windows.filter(function(w) {
    return w.toplevel && handles.has(w.toplevel) && w.key === key && (ws === -1 || w.ws === ws)
  })
}

// Until the compositor catches up, a handle belongs to both the icon
// still showing it and the destination of its last dispatch. Keep the
// dragged workspace too, since the route can expire during a slow save.
function pinMove(key, from, target, windows, previous, routes) {
  var sources = new Map()
  if (from >= 1 && isSpaceId(target) && String(from) !== target) {
    if (previous && previous.target === String(from))
      previous.sources.forEach(function(source, handle) { sources.set(handle, source) })
    windows.forEach(function(w) {
      if (!w.toplevel || w.key !== key) return
      var route = routes && routes.get(w.toplevel)
      var expected = route ? route.path[route.path.length - 1] : w.ws
      if (w.ws === from || expected === from)
        sources.set(w.toplevel, { ws: from, expected: expected, address: w.address })
    })
  }
  return { key: key, target: target, sources: sources }
}

// The compositor may process several dispatches before publishing a new
// snapshot. Only project a handle along its own unconfirmed path. A return
// to the start (1 -> 2 -> 1) can still be showing the original 1.
function trackPinMoves(windows, routes, now, move) {
  var next = new Map(), send = [], nextAt = 0
  windows.forEach(function(w) {
    var route = routes.get(w.toplevel)
    var at = route && route.key === w.key && route.address === w.address && route.until > now
      ? route.path.indexOf(w.ws) : -1
    var path = at < 0 ? [w.ws] : route.path.slice(at)
    var until = at < 0 ? 0 : route.until
    var current = path[path.length - 1]
    var source = move && move.sources.get(w.toplevel)
    if (source && w.toplevel && w.key === move.key && w.address === source.address
        && /^0x[0-9a-f]+$/i.test(w.address) && (current === source.ws || current === source.expected)
        && current !== Number(move.target)) {
      send.push(w)
      path.push(Number(move.target))
      until = now + 2000
    }
    if (path.length === 1) return
    next.set(w.toplevel, { key: w.key, address: w.address, until: until, path: path })
    if (!nextAt || until < nextAt) nextAt = until
  })
  return { routes: next, send: send, nextAt: nextAt }
}

// The window a click on an app brings forward: the one after the focused one,
// so repeated clicks cycle; null when there is none.
function nextWindow(list) {
  if (!list.length) return null
  for (var i = 0; i < list.length; i++) if (list[i].focused) return list[(i + 1) % list.length]
  return list[0]
}

// Use the same window order as nextWindow. The last solid mark covers
// overflow, leaving room for a minimized pin's hollow mark.
function windowIndicators(windows, minimized) {
  var solid = Math.min(windows.length, minimized ? 2 : 3)
  var focused = windows.findIndex(function(w) { return w.focused })
  return {
    count: solid + (minimized ? 1 : 0),
    barIndex: Math.min(focused, solid - 1),
    hollowIndex: minimized ? solid : -1
  }
}

// Read titles only when opening a menu. Title changes in a busy terminal
// should not rebuild every section. Retain the handle to identify the window
// even if another window takes its address while the menu is open.
function windowChoices(windows, ws) {
  var local = ws === -1 ? windows : windows.filter(function(w) { return w.ws === ws })
  return local.map(function(w) {
    return {
      toplevel: w.toplevel,
      title: clip(w.toplevel && w.toplevel.title, 128),
      focused: w.focused,
      ws: ws === -1 ? w.ws : 0
    }
  })
}

// Whether each menu row's section (or tree group) reserves a left gutter for a
// checkmark or status badge. Sections split at empty-header separators, keeping
// dock actions below a separator flush left instead of inheriting an empty
// gutter; tree children check only their own parent group.
function menuSectionChecks(entries) {
  var list = Array.isArray(entries) ? entries : []
  var out = new Array(list.length)
  var start = 0
  while (start < list.length) {
    if (list[start] && list[start].header === "") { out[start++] = false; continue }
    var end = start
    var gutter = false
    var groupGutter = Object.create(null)
    while (end < list.length && !(list[end] && list[end].header === "")) {
      var e = list[end]
      if (e && e.header === undefined && !e.toggle) {
        var marked = e.checked !== undefined || !!e.state
        if (e.parentGroup) {
          if (marked) groupGutter[e.parentGroup] = true
        } else if (marked) {
          gutter = true
        }
      }
      end++
    }
    for (var i = start; i < end; i++) {
      var row = list[i]
      out[i] = row && row.toggle ? false
        : row && row.parentGroup ? !!groupGutter[row.parentGroup]
        : gutter
    }
    start = end
  }
  return out
}

// Measure an aspect-fitted RGBA sample, ignoring faint shadows. Return
// offsets in fractions of the icon box so a stack can reuse the same fit.
function iconOptics(pixels, width, height) {
  var side = Math.max(width, height)
  var left = side, top = side, right = 0, bottom = 0
  var area = 0, sumX = 0, sumY = 0
  for (var y = 0, i = 3; y < height; y++) {
    for (var x = 0; x < width; x++, i += 4) {
      var alpha = pixels[i]
      if (alpha < 48) continue
      left = Math.min(left, x)
      top = Math.min(top, y)
      right = Math.max(right, x + 1)
      bottom = Math.max(bottom, y + 1)
      area += alpha
      sumX += (x + 0.5) * alpha
      sumY += (y + 0.5) * alpha
    }
  }
  if (!area) return null

  // A solid square looks heavier than a circle of the same width. Balance
  // the longest side with the side of a square covering the same area.
  var span = Math.max(right - left, bottom - top)
  var weight = (span + Math.sqrt(area / 255)) / 2
  var scale = Math.min(1.3, 0.84 * side / weight, 0.9 * side / span)
  function offset(mid, sum, length) {
    // Let the centre of mass nudge the outline's centre, keeping even
    // lopsided shapes inside the space reserved for the artwork.
    var nudge = Math.max(-0.04, Math.min(0.04, (mid - sum / area) * scale / (4 * side)))
    return (length / 2 - mid) * scale / side + nudge
  }
  return { scale: scale, dx: offset((left + right) / 2, sumX, width), dy: offset((top + bottom) / 2, sumY, height) }
}

// Names an app's icon may go by in an Omarchy icon set, best first: its own
// icon, then its id and the id's last part, lowercased, as the sets name
// apps ("com.t3tools.T3Code" is drawn as "t3code").
function iconNames(icon, key) {
  var out = []
  key = String(key || "")
  ;[icon, key, key.split(".").pop().toLowerCase(), key.toLowerCase()].forEach(function(n) {
    if (n && out.indexOf(n) < 0) out.push(n)
  })
  return out
}

// ---- folders ----------------------------------------------------------------

// The first of each is the default.
var FOLDER_SORTS = ["added", "modified", "created", "name", "kind"]
var FOLDER_VIEWS = ["auto", "fan", "grid", "list"]
var FOLDER_DISPLAYS = ["folder", "stack"]
// The fan shows at most this many; "auto" fans a folder that fits.
var FAN_MAX = 10
// The most entries a folder popup shows; the rest are in the file manager.
var SHOWN_MAX = 120

// A folder's sort, view and display, each its default when unset or unknown.
function folderOptions(f) {
  f = f && typeof f === "object" ? f : {}
  return {
    sort: FOLDER_SORTS.indexOf(f.sort) >= 0 ? f.sort : FOLDER_SORTS[0],
    view: FOLDER_VIEWS.indexOf(f.view) >= 0 ? f.view : FOLDER_VIEWS[0],
    display: FOLDER_DISPLAYS.indexOf(f.display) >= 0 ? f.display : FOLDER_DISPLAYS[0]
  }
}

// No shell expansion. The worker's shorter soft deadline normally returns a
// partial scan. timeout also covers a blocked filesystem or decoder.
function listCommand(script, dir, sort, limit) {
  if (!dir || !limit) return null
  return ["timeout", "-k", "0.3", "2", "python3", "-BIS", script, dir,
    FOLDER_SORTS.indexOf(sort) >= 0 ? sort : "added", String(limit === 3 ? 3 : SHOWN_MAX)]
}

// Only reconstructed child paths reach open, drag or preview. A malformed,
// killed or missing worker must never masquerade as an empty folder.
function parseListing(text, dir, limit) {
  var failed = { count: 0, failed: true, partial: false, items: [] }
  if (!text || text.length > 131072) return failed
  var data
  try { data = JSON.parse(text) } catch (e) { return failed }
  if (!data || data.failed !== false || typeof data.partial !== "boolean" ||
      !Number.isInteger(data.count) || data.count < 0 || data.count > 20000 ||
      !Array.isArray(data.items) || data.items.length > Math.min(data.count, limit) ||
      (!data.partial && data.items.length !== Math.min(data.count, limit))) return failed
  var base = String(dir).replace(/\/+$/, "")
  for (var i = 0; i < data.items.length; ++i) {
    var item = data.items[i]
    if (!item || typeof item.name !== "string" || !item.name || item.name.length > 255 ||
        item.name[0] === "." || /[\/\0]/.test(item.name) || typeof item.dir !== "boolean" ||
        !Number.isInteger(item.size) || item.size < 0 ||
        (item.key !== undefined && (item.dir || typeof item.key !== "string" || !/^[a-f0-9]{32}$/.test(item.key))) ||
        (item.thumb !== undefined && (!item.key || typeof item.thumb !== "string" ||
          item.thumb !== "local" && !/^(?:normal|large|x-large|xx-large)\/[a-f0-9]{32}\.png$/.test(item.thumb)))) return failed
    item.path = base + "/" + item.name
    var dot = item.name.lastIndexOf(".")
    item.ext = !item.dir && dot > 0 ? item.name.slice(dot + 1).toLowerCase() : ""
  }
  return data
}

// Thumbnail availability can change between scans of the same files.
function sameFolderRows(before, after) {
  return before.length === after.length && before.every(function(e, i) {
    var next = after[i]
    return e.path === next.path && e.dir === next.dir && e.size === next.size && e.key === next.key
  })
}

function previewCommand(script, folder, args, look) {
  if (!args.length) return null
  return ["timeout", "-k", "0.3", look ? "3" : "13", "python3", "-BIS", script,
    look ? "look" : "thumbs", folder].concat(args)
}

function pinnedCount(items) {
  if (!items || !items.length) return 0
  var n = 0
  for (var i = 0; i < items.length; i++) if (items[i].pinned) n++
  return n
}

// Keep the real name untouched for file operations and URI encoding.
function fileLabel(name) {
  var s = String(name)
  return /[\r\n\t\u2028\u2029]/.test(s)
    ? s.replace(/\r\n|[\n\r\u2028\u2029]/g, "↵").replace(/\t/g, "⇥")
    : s
}

function fileUrl(path) {
  return "file://" + String(path).split("/").map(encodeURIComponent).join("/")
}

// Inside a subfolder a fan has no room for the way back: it shows as a grid.
function folderView(view, count, nested) {
  if (nested && view !== "list") return "grid"
  if (view !== "auto") return view
  return count <= FAN_MAX ? "fan" : "grid"
}

function makeMap(groups) {
  var map = Object.create(null)
  for (var k in groups) {
    var list = groups[k]
    for (var i = 0; i < list.length; i++) map[list[i]] = k
  }
  return map
}

var THUMB_KINDS = makeMap({
  image: ["png", "jpg", "jpeg", "webp", "gif", "svg", "bmp", "heic", "heif", "avif", "jxl", "tif", "tiff", "raw", "cr2", "nef", "arw", "dng", "raf", "pdf"],
  video: ["mp4", "mkv", "webm", "mov", "avi"]
})

var FILE_KINDS = makeMap({
  image: ["png", "jpg", "jpeg", "webp", "gif", "svg", "bmp", "heic", "heif", "avif", "jxl", "tif", "tiff", "raw", "cr2", "nef", "arw", "dng", "raf"],
  video: ["mp4", "mkv", "webm", "mov", "avi"],
  audio: ["mp3", "flac", "ogg", "opus", "wav", "m4a"],
  pdf: ["pdf"],
  text: ["txt", "md", "log", "rrdata"],
  document: ["epub", "doc", "docx", "odt", "rtf"],
  code: ["sh", "bash", "zsh", "fish", "py", "js", "mjs", "ts", "rb", "pl", "lua", "qml", "html", "htm", "json", "css", "toml", "yaml", "yml"],
  font: ["ttf", "otf", "woff", "woff2"],
  archive: ["zip", "tar", "gz", "xz", "zst", "7z", "rar", "bz2"],
  package: ["deb", "rpm", "pkg"],
  executable: ["appimage", "exe", "msi", "bin"],
  disc: ["iso", "img", "dmg"],
  database: ["db", "sqlite", "sqlite3"],
  spreadsheet: ["xls", "xlsx", "ods", "csv"],
  presentation: ["ppt", "pptx", "odp"]
})

var KIND_COLORS = {
  pdf: "red", text: "blue", document: "blue", code: "cyan", image: "cyan", disc: "cyan", database: "cyan",
  audio: "magenta", font: "magenta", video: "orange", presentation: "orange",
  archive: "yellow", package: "yellow", spreadsheet: "green", executable: "green"
}

// Keep originals out of Qt's decoders. The worker rechecks type, identity
// and size before opening an input, including after a rename or a symlink swap.
function thumbKind(entry) {
  if (entry.dir || entry.thumb) return ""
  var kind = THUMB_KINDS[entry.ext] || ""
  return entry.size > (kind === "video" ? 512 : 32) * 1024 * 1024 ? "" : kind
}

var LOOK_KINDS = makeMap({
  image: ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif", "tif", "tiff", "ico"],
  text: ["txt", "md", "json", "js", "mjs", "ts", "qml", "py", "sh", "bash", "zsh", "fish", "conf", "cfg", "ini",
    "toml", "yaml", "yml", "xml", "html", "css", "csv", "log", "lua", "c", "h", "cpp", "hpp", "rs", "go", "java",
    "kt", "rb", "php", "sql", "diff", "patch", "desktop", "service", "env", "srt", "tex"]
})

function lookKind(entry) {
  if (!entry || !entry.key || entry.dir) return ""
  var kind = LOOK_KINDS[entry.ext] || ""
  return entry.size > (kind === "text" ? 8 : 32) * 1024 * 1024 ? "" : kind
}

// An entry's kind, in the words of Omarchy's Files.
function fileKind(entry) {
  if (entry.dir) return "folder"
  return FILE_KINDS[entry.ext] || "file"
}

// The theme colour (colors.toml) each kind is drawn in, as in Files.
function kindColorName(kind) {
  return KIND_COLORS[kind] || "muted"
}

// `key = "#hex"` lines of a theme's colors.toml.
function parseThemeColors(text) {
  var out = {}
  String(text || "").split("\n").forEach(function(line) {
    var m = line.match(/^\s*([a-z_]+)\s*=\s*"(#[0-9a-fA-F]{6})"/)
    if (m) out[m[1]] = m[2]
  })
  return out
}

// Line glyphs on a 24-unit grid; these and the art below follow Omarchy's
// Files (folio, MIT).
function glyphBox(x, y, w, h, r) {
  return "M" + (x + r) + " " + y + "H" + (x + w - r) + "Q" + (x + w) + " " + y + " " + (x + w) + " " + (y + r)
    + "V" + (y + h - r) + "Q" + (x + w) + " " + (y + h) + " " + (x + w - r) + " " + (y + h)
    + "H" + (x + r) + "Q" + x + " " + (y + h) + " " + x + " " + (y + h - r) + "V" + (y + r) + "Q" + x + " " + y + " " + (x + r) + " " + y + "Z"
}
function glyphCircle(x, y, r) {
  return "M" + (x - r) + " " + y + "a" + r + " " + r + " 0 1 0 " + 2 * r + " 0a" + r + " " + r + " 0 1 0 " + -2 * r + " 0"
}
var GLYPH_PAGE = "M8 3H14L18 7V19Q18 21 16 21H8Q6 21 6 19V5Q6 3 8 3ZM14 3v4h4"
function glyphPath(name) {
  switch (name) {
  case "documents": return GLYPH_PAGE + "M9 12h6M9 16h6"
  case "downloads": return "M12 4v11M7 10l5 5 5-5M4 20h16"
  case "pictures": return glyphBox(3, 5, 18, 14, 2) + "M3 16l5-5 4 4 3-3 6 6" + glyphCircle(16, 9, 1.5)
  case "music": return "M9 17V5l11-2v12" + glyphCircle(6.5, 17, 2.5) + glyphCircle(17.5, 15, 2.5)
  case "videos": return glyphBox(3, 5, 18, 14, 2) + "M10 9v6l5-3z"
  case "archive": return glyphBox(3, 4, 18, 16, 2) + "M3 9h18M12 9v8M9.5 12h2.5M12 15h2.5"
  case "spreadsheet": return glyphBox(3, 4, 18, 16, 2) + "M3 9.5h18M3 14.5h18M9 9.5v10.5M15 9.5v10.5"
  case "presentation": return glyphBox(3, 4, 18, 12, 2) + "M12 16v3M8 21l4-2 4 2M7.5 13v-2M12 13v-5M16.5 13v-3.5"
  case "font": return "M5.5 20L12 4l6.5 16M7.5 15h9M4 20h3.5M16.5 20h3.5"
  case "database": return "M4.5 6.5a7.5 2.5 0 1 0 15 0a7.5 2.5 0 1 0 -15 0M4.5 6.5v11M19.5 6.5v11M4.5 12a7.5 2.5 0 0 0 15 0M4.5 17.5a7.5 2.5 0 0 0 15 0"
  case "package": return "M12 3l8 4.5v9L12 21l-8-4.5v-9zM12 12l8-4.5M12 12v9M12 12L4 7.5"
  case "executable": return glyphBox(3, 4, 18, 16, 2) + "M7 10l3 2.5L7 15M12 15h5"
  case "play": return "M8 5v14l11-7z"
  case "usb": return "M12 3v15M9.5 5.5L12 3l2.5 2.5M12 15.5l-5-3V9.5M12 13l5-3V8" + glyphBox(5.5, 7, 3, 2.5, 0) + glyphCircle(17, 6.8, 1.3) + glyphCircle(12, 19.8, 1.8)
  default: return GLYPH_PAGE
  }
}

// SVG pieces; colours are "#rrggbb" or "rgb(…)", opacity separate.
function svgAttrs(a) {
  var out = ""
  for (var k in a) out += " " + k + "=\"" + a[k] + "\""
  return out
}
function svgEsc(value) {
  return String(value || "").replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}
function svgEl(tag, a) { return "<" + tag + svgAttrs(a) + "/>" }
// A glyph `size` units across, centred on (cx, cy).
function svgGlyph(name, cx, cy, size, color, stroke) {
  var k = size / 24
  return "<g transform=\"translate(" + (cx - size / 2) + " " + (cy - size / 2) + ") scale(" + k + ")\">"
    + svgEl("path", { d: glyphPath(name), fill: "none", stroke: color, "stroke-width": stroke / k,
      "stroke-linecap": "round", "stroke-linejoin": "round" }) + "</g>"
}
// The extension on a strip of the kind's colour, its left edge or centre at x.
function svgBadge(ext, x, bottom, pal, color, centred) {
  // An extension can contain XML delimiters, line breaks or a surrogate pair.
  var text = String(ext || "").toUpperCase().slice(0, 4).replace(/[\ud800-\udbff]$/, "").replace(/[\x00-\x1f]/g, " ")
  if (!text) return ""
  var w = text.length * 5.6 + 8, h = 12
  var left = centred ? x - w / 2 : x
  text = text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
  var bg = parseCss(color)
  var fg = parseCss(pal.background)
  var ink = bg && fg ? toCss(readable(fg, bg, 4.5)) : pal.background
  return svgEl("rect", { x: left, y: bottom - h, width: w, height: h, fill: color })
    + "<text x=\"" + (left + w / 2) + "\" y=\"" + (bottom - 3) + "\" text-anchor=\"middle\" font-family=\"" + svgEsc(pal.font || "monospace")
    + "\" font-size=\"9\" font-weight=\"bold\" fill=\"" + ink + "\">" + text + "</text>"
}
function svgArt(body) {
  return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 128 92\" width=\"128\" height=\"92\">" + body + "</svg>"
}

// A folder: a card with a tab on its top left edge, corners rounded by r.
function folderPath(r) {
  if (r <= 0) return "M4.5 88.5V0.5H46L50 6.5H123.5V88.5Z"
  var t = Math.min(r, 3)
  return "M4.5 " + (88.5 - r) + "V" + (0.5 + r) + "Q4.5 0.5 " + (4.5 + r) + " 0.5"
    + "H" + (46 - t) + "Q46 0.5 " + (46 + t * 0.6) + " " + (0.5 + t * 0.9) + "L" + (50 - t * 0.6) + " " + (6.5 - t * 0.9)
    + "Q50 6.5 " + (50 + t) + " 6.5H" + (123.5 - r) + "Q123.5 6.5 123.5 " + (6.5 + r)
    + "V" + (88.5 - r) + "Q123.5 88.5 " + (123.5 - r) + " 88.5H" + (4.5 + r) + "Q4.5 88.5 4.5 " + (88.5 - r) + "Z"
}

function iconGradient(pal) {
  return '<defs><linearGradient id="face" x1="0" y1="0" x2="1" y2="1">'
    + svgEl("stop", { "stop-color": pal.accent })
    + svgEl("stop", { offset: 1, "stop-color": pal.end || pal.accent }) + "</linearGradient></defs>"
}

// Keep the Files card in popups. On the dock use a paper insert, a tab,
// a hard shadow and a large contrasting place mark on the front flap.
function folderArt(place, pal, solid) {
  if (!solid) return svgArt(svgEl("path", { d: folderPath(pal.radius), fill: pal.lighter })
    + (place ? svgGlyph(place, 64, 47.5, 36, pal.accent, 2.6) : ""))
  var back = "M8 10Q8 3 15 3H47Q51 3 54 7L59 13H113Q120 13 120 20V80Q120 86 113 86H15Q8 86 8 80Z"
  return svgArt(iconGradient(pal)
    + svgEl("path", { d: back, fill: pal.shadow, transform: "translate(0 4)" })
    + svgEl("path", { d: back, fill: pal.mark, stroke: pal.edge, "stroke-width": 2.5 })
    + svgEl("rect", { x: 18, y: 21, width: 92, height: 45, rx: 4, fill: pal.paper })
    + svgEl("rect", { x: 8, y: 31, width: 112, height: 55, rx: 7, fill: "url(#face)", stroke: pal.edge, "stroke-width": 2.5 })
    + (place ? svgGlyph(place, 64, 58, 46, pal.background, 5)
      : svgEl("rect", { x: 18, y: 71, width: 30, height: 5, rx: 2, fill: pal.background, opacity: 0.45 })))
}

// A stand-in for a file with no thumbnail, on 128×92: a page with text
// lines, a card with its kind's glyph, a disc, a waveform or a reel, as
// Files draws them, with its extension on a badge.
function kindArt(kind, ext, name, pal) {
  if (kind === "folder") return folderArt("", pal)
  var color = (pal.colors || {})[kindColorName(kind)] || pal.muted
  var r = pal.radius
  var edge = { fill: pal.lighter, stroke: pal.foreground, "stroke-opacity": ".16", "stroke-width": 1, rx: r }
  if (kind === "audio") {
    var bars = ""
    for (var i = 0; i < 18; i++) {
      var h = 0
      for (var j = 0; j < name.length; j++) h = (h * 31 + name.charCodeAt(j) + i * 7) % 997
      var bh = 10 + h % 40
      bars += svgEl("rect", { x: 11.5 + i * 6, y: 46 - bh / 2, width: 3, height: bh, fill: color })
    }
    return svgArt(svgEl("rect", { width: 128, height: 92, fill: pal.lighter, rx: r }) + bars)
  }
  if (kind === "video")
    return svgArt(svgEl("rect", { width: 128, height: 92, fill: pal.dark, rx: r }) + svgGlyph("play", 64, 46, 22, color, 1.6))
  if (kind === "disc")
    return svgArt(svgEl("circle", { cx: 64, cy: 46, r: 44, fill: pal.lighter, stroke: color, "stroke-opacity": ".55", "stroke-width": 1.5 })
      + "<g transform=\"translate(20 2)\">" + svgEl("path", { d: "M17.1 41.6A27 27 0 0 1 32.6 19.5M70.6 39.3A27 27 0 0 1 63.1 63.1",
        fill: "none", stroke: color, "stroke-opacity": ".45", "stroke-width": 2, "stroke-linecap": "round" }) + "</g>"
      + svgEl("circle", { cx: 64, cy: 46, r: 16, fill: "none", stroke: color, "stroke-opacity": ".45", "stroke-width": 1 })
      + svgEl("circle", { cx: 64, cy: 46, r: 8, fill: pal.background, stroke: pal.foreground, "stroke-opacity": ".22", "stroke-width": 1.5 })
      + svgBadge(ext, 64, 83, pal, color, true))
  var symbol = { archive: "archive", spreadsheet: "spreadsheet", presentation: "presentation", font: "font",
    database: "database", package: "package", executable: "executable" }[kind]
  if (symbol)
    return svgArt(svgEl("rect", Object.assign({ x: 22.5, y: 0.5, width: 83, height: 91 }, edge))
      + svgGlyph(symbol, 64, ext ? 38 : 46, 40, color, 2.3) + svgBadge(ext, 22, 86, pal, color))
  var lines = [[21, 48], [29, 48], [37, 40], [45, 48], [53, 30]].map(function(l) {
    return svgEl("rect", { x: 40, y: l[0], width: l[1], height: 2, fill: pal.foreground, "fill-opacity": ".3" })
  }).join("")
  return svgArt(svgEl("rect", Object.assign({ x: 31.5, y: 0.5, width: 65, height: 91 }, edge))
    + svgEl("rect", { x: 40, y: 11, width: 34, height: 4, fill: color }) + lines + svgBadge(ext, 31, 86, pal, color))
}

// The glyph a folder's freedesktop icon name stands for ("folder-download"
// is "downloads"), "" for a plain folder.
var DRIVE_ICON = "drive-removable-media"
var PLACE_GLYPHS = { "folder-download": "downloads", "folder-documents": "documents", "folder-pictures": "pictures",
  "folder-music": "music", "folder-videos": "videos" }
function placeGlyph(icon) {
  return PLACE_GLYPHS[icon] || ""
}

// ---- dropping files ----------------------------------------------------------

// A mixed selection is all or nothing for every drop target. Keep the
// authority separate, reject ambiguous separators and decode exactly once.
function droppedPaths(urls) {
  // Keep the entire batch within argv limits for the copy, trash and send helpers.
  if (!urls || urls.length > 1024) return []
  var bytes = 0
  var paths = []
  for (var i = 0; i < urls.length; i++) {
    var match = /^file:\/\/(?:localhost)?(\/[^?#]*)$/i.exec(String(urls[i]))
    if (!match || /%2f|\/\/|[\x00-\x1f\x7f]/i.test(match[1])) return []
    var path
    try {
      path = decodeURIComponent(match[1])
      // Each escape here represents one UTF-8 byte.
      var length = encodeURIComponent(path).replace(/%../g, "_").length
      bytes += length + 1
      if (length >= 4096 || bytes > 128 * 1024) return []
    } catch (e) { return [] }
    if (/^\/+$/.test(path) || /\0|\/\.\.?(?:\/|$)/.test(path)) return []
    paths.push(path)
  }
  return paths
}

// The attribute name from gio info is independent of the desktop language.
// An unreadable Trash is distinct from an empty one.
function trashCount(text) {
  var match = /^\s*trash::item-count:\s*(\d+)\s*$/m.exec(String(text || ""))
  return match ? Number(match[1]) : -1
}

// Intersect the selected edge strip with windows in logical layout coordinates.
function coversEdge(windows, area, edge, depth) {
  var x = area.x, y = area.y, right = x + area.width, bottom = y + area.height
  if (edge === "left") right = Math.min(right, x + depth)
  else if (edge === "right") x = Math.max(x, right - depth)
  else if (edge === "top") bottom = Math.min(bottom, y + depth)
  else y = Math.max(y, bottom - depth)
  return windows.some(function(w) {
    return !!w.at && !!w.size && w.at[0] + w.size[0] > x && w.at[0] < right
      && w.at[1] + w.size[1] > y && w.at[1] < bottom
  })
}

// ---- previews ---------------------------------------------------------------

// A disappearing connector can outlive its Wayland screen or vice versa.
// Presence is enough for the popup and its icons, never for a capture.
function outputPresent(monitor, screens, monitors) {
  if (!monitor || !monitor.name || monitor.name === "FALLBACK") return false
  if (!screens || !monitors || monitors.indexOf(monitor) < 0) return false
  if (!(monitor.width > 0 && monitor.height > 0)) return false
  return screens.some(function(s) { return s && s.name === monitor.name && s.width > 0 && s.height > 0 })
}

// Enforce a byte ceiling before the QML collector and keep dynamic input in argv.
// Read one extra byte so consumers can reject an overlong response.
function boundedCommand(args, limit, seconds) {
  return ["/usr/bin/timeout", "-k", "1", String(seconds), "/usr/bin/bash", "-o", "pipefail", "-c",
    'cap=$1; shift; "$@" | /usr/bin/head -c "$cap"', "bounded", String(limit + 1)].concat(args)
}

// hyprctl JSON contains arrays. Quickshell's lastIpcObject exposes Qt
// sequences that inherit from Array but fail Array.isArray().
function lockReasons(report) {
  var reasons = report && report.solitaryBlockedBy
  return Array.isArray(reasons) || reasons instanceof Array ? reasons : null
}

function monitorLocked(monitor) {
  var reasons = lockReasons(monitor && monitor.lastIpcObject)
  return !!reasons && reasons.indexOf("LOCK") >= 0
}

// WORKSPACE short-circuits Hyprland's lock check, so its absence of LOCK
// proves nothing. Missing or malformed reports also block capture.
function unlocked(report) {
  var reasons = lockReasons(report)
  return !!reasons && reasons.every(function(reason) {
    return typeof reason === "string" && reason !== "LOCK" && reason !== "WORKSPACE"
  })
}

function awake(report) {
  return !!report && report.dpmsStatus === true && (report.disabled === undefined || report.disabled === false)
}

function outputAwake(monitor, screens, monitors) {
  return outputPresent(monitor, screens, monitors) && awake(monitor.lastIpcObject)
    && monitors.every(function(m) { return m && unlocked(m.lastIpcObject) })
}

// The cached monitor objects can predate the hover. Require both outputs
// in the same reply to this preview's own request, including their ids.
function previewOutputs(text) {
  if (!text || text.length > 1048576) return false
  var outputs
  try { outputs = JSON.parse(text) } catch (e) { return false }
  if (!Array.isArray(outputs) || outputs.length > 128 || !outputs.every(unlocked)) return false
  return outputs
}

function previewOutputsAwake(text, dock, source) {
  return checkedOutputsAwake(previewOutputs(text), dock, source)
}

function checkedOutputsAwake(outputs, dock, source) {
  if (!outputs) return false
  return [dock, source].every(function(m) {
    if (!m || !m.name || !Number.isInteger(m.id) || m.id < 0) return false
    var match = outputs.filter(function(o) { return o && (o.name === m.name || o.id === m.id) })
    return match.length === 1 && match[0].name === m.name && match[0].id === m.id && awake(match[0])
  })
}

function scratchpadOpen(monitor) {
  var ipc = monitor && monitor.lastIpcObject
  var special = ipc && ipc.specialWorkspace
  return !!special && (special.name === "special:scratchpad" || special.name === "scratchpad")
}

// Fit both the workspace and the actual captured frame without stretching.
// Until the first frame arrives the source size can be empty.
function fitSize(width, height, maxWidth, maxHeight) {
  if (!(width > 0 && height > 0 && maxWidth > 0 && maxHeight > 0)) return { width: 0, height: 0 }
  var scale = Math.min(maxWidth / width, maxHeight / height)
  return { width: width * scale, height: height * scale }
}

// The monitor's area in layout coordinates (logical pixels), turned with it.
function monitorArea(monitor) {
  var scale = monitor.scale > 0 ? monitor.scale : 1
  var turned = monitor.transform % 2 === 1
  var w = (turned ? monitor.height : monitor.width) / scale
  var h = (turned ? monitor.width : monitor.height) / scale
  return { x: monitor.x, y: monitor.y, width: w, height: h }
}

// Windows of a workspace placed in a box of boxW x boxH that stands for the
// monitor: [{ address, x, y, width, height, z }], the most recently focused
// on top. Windows without a known place are left out.
// Each tile gives up `inset` on every side: scaled down, the gaps between
// windows are under a pixel and the tiles would run together.
function previewLayout(windows, area, boxW, boxH, inset) {
  if (!(area.width > 0 && area.height > 0 && boxW > 0 && boxH > 0)) return []
  var sx = boxW / area.width
  var sy = boxH / area.height
  var g = inset || 0
  return windows.filter(function(w) {
    return w.at && w.size && w.size[0] > 0 && w.size[1] > 0
  }).map(function(w) {
    return {
      address: w.address,
      x: Math.round((w.at[0] - area.x) * sx) + g,
      y: Math.round((w.at[1] - area.y) * sy) + g,
      width: Math.max(1, Math.round(w.size[0] * sx) - g * 2),
      height: Math.max(1, Math.round(w.size[1] * sy) - g * 2),
      z: -(Number.isFinite(w.focusHistory) && w.focusHistory >= 0 ? w.focusHistory : Number.MAX_SAFE_INTEGER)
    }
  })
}

// Keep the full layout and click targets. Only the most recently used
// visible tiles get streams, and only while their monitor still agrees
// with the workspace. A scrolling workspace can have many offscreen tiles.
var LIVE_PREVIEWS = 4
function previewCaptures(layout, byAddress, monitor, boxW, boxH) {
  var live = {}
  if (!monitor) return live
  layout.filter(function(t) {
    var w = byAddress[t.address]
    return w && w.toplevel && w.monitor === monitor
      && t.x < boxW && t.y < boxH && t.x + t.width > 0 && t.y + t.height > 0
  }).sort(function(a, b) { return b.z - a.z })
    .slice(0, LIVE_PREVIEWS).forEach(function(t) { live[t.address] = byAddress[t.address].toplevel })
  return live
}

// ---- agents -----------------------------------------------------------------

// Coding agents report "working", "waiting" or "done" with their process and
// its ancestors (nearest first). An agent belongs to the nearest ancestor
// that owns a window: the terminal it runs in.
var AGENT_RANK = { done: 1, working: 2, waiting: 3 }

function strongerAgentState(a, b) {
  return (AGENT_RANK[b] || 0) > (AGENT_RANK[a] || 0) ? b : a
}

function isT3Code(key) {
  return /^(?:com\.t3tools\.)?t3code(?:\.desktop)?$/i.test(key)
}

// A PID identifies a process, not necessarily a single window. A null
// owner is a boundary: neither attribute its children nor try an ancestor.
function agentOwners(windows) {
  var byPid = Object.create(null)
  windows.forEach(function(w) {
    if (!(w.pid > 1)) return
    byPid[w.pid] = w.pid in byPid || !w.address || w.minimized || isT3Code(w.key) ? null : w
  })
  return byPid
}

function reportedWindow(agent, byPid) {
  for (var i = 0; i < agent.pids.length; i++) {
    var pid = agent.pids[i]
    if (pid in byPid) return byPid[pid] ? byPid[pid].address : ""
  }
  return ""
}

// { address: state } for windows with an agent in them.
function agentWindows(agents, byPid) {
  var out = {}
  for (var session of Object.keys(agents)) {
    var agent = agents[session]
    var address = reportedWindow(agent, byPid)
    if (address) out[address] = strongerAgentState(out[address] || "", agent.state)
  }
  return out
}

// A focused outer window must not dismiss a nested terminal's completion.
function acknowledgeAgents(agents, windows, address) {
  var byPid = agentOwners(windows)
  var next = agents
  for (var session of Object.keys(agents)) {
    var agent = agents[session]
    if (agent.state !== "done" || reportedWindow(agent, byPid) !== address) continue
    if (next === agents) next = Object.assign(Object.create(null), agents)
    delete next[session]
  }
  return next
}

// Reports are immutable. Replacing one, even for the same PID and state,
// gives it a new identity that an earlier liveness check cannot dismiss.
function pruneAgentReports(agents, checked, text) {
  var alive = new Set(String(text).trim().split(/\s+/).map(Number))
  var next = agents
  for (var session of Object.keys(checked)) {
    var report = checked[session]
    if (agents[session] !== report || alive.has(report.pids[0])) continue
    if (next === agents) next = Object.assign(Object.create(null), agents)
    delete next[session]
  }
  return next
}

// An agent report from the command line: null when it does not parse.
function parseAgentReport(session, state, pids) {
  session = String(session || "")
  state = String(state || "")
  if (!/^[A-Za-z0-9._:-]{1,128}$/.test(session)) return null
  if (["working", "waiting", "done", "end"].indexOf(state) < 0) return null
  pids = String(pids || "")
  if (pids.length > 512) return null
  var list = pids.split(",").map(Number).filter(function(p) { return Number.isInteger(p) && p > 1 && p <= 4194304 })
  if (!list.length && state !== "end") return null
  return { session: session, state: state, pids: list.slice(0, 32) }
}

// A stable signature avoids scanning again on focus and workspace changes.
// Other window roots, including T3 Code, stop the scanner at nested windows.
function agentScanArgs(owners, status, icons, onlyPid) {
  if (!status && !icons) return []
  var roots = [], skip = []
  Object.keys(owners).forEach(function(pid) {
    if (owners[pid] && (!onlyPid || Number(pid) === onlyPid)) roots.push(pid)
    else skip.push(pid)
  })
  if (!roots.length) return []
  if (!icons) roots.unshift("--status-only")
  if (!status) roots.unshift("--icons-only")
  return skip.length ? roots.concat(["--skip"], skip) : roots
}

// herdr's names for agents whose command is named otherwise.
var HERDR_AGENTS = { "antigravity-cli": "agy", cursor: "cursor-agent" }

// herdr's agent_status as a badge: "blocked" waits on an answer, "done" has
// not been looked at yet, "idle" says nothing.
function herdrState(status) {
  return status === "working" ? "working" : status === "blocked" ? "waiting" : status === "done" ? "done" : ""
}

function clip(s, n) {
  s = String(s || "").replace(/\s+/g, " ").trim()
  return s.length > n ? s.slice(0, n - 1) + "…" : s
}

// scripts/agents.py's output: null when it does not parse.
function parseAgentScan(text) {
  var raw
  try { raw = JSON.parse(text) } catch (e) { return null }
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null
  function obj(v) { return v && typeof v === "object" && !Array.isArray(v) ? v : {} }
  return {
    procs: obj(raw.procs),
    herdr: obj(raw.herdr),
    sessions: Object.assign(Object.create(null), obj(raw.sessions)),
    trees: obj(raw.trees),
    deferred: Array.isArray(raw.deferred) ? raw.deferred : [],
    deferredSessions: Array.isArray(raw.deferredSessions) ? raw.deferredSessions : [],
    after: Number.isInteger(raw.after) && raw.after > 1 ? raw.after : 0,
    t3: Array.isArray(raw.t3) ? raw.t3 : null
  }
}

function sameAgentWindow(a, b) {
  return a && b && a.toplevel === b.toplevel && a.pid === b.pid && a.address === b.address && a.key === b.key
}

// Only changes in this subtree can affect its ownership. An unrelated
// window may have opened or closed while herdr was preparing its reply.
function validAgentTree(owner, tree, current) {
  return owner && sameAgentWindow(owner, current[owner.pid]) && tree
    && Array.isArray(tree.children) && Array.isArray(tree.boundaries)
    && tree.children.every(function(pid) { return !(pid in current) })
    && tree.boundaries.every(function(pid) { return pid in current })
}

function emptyAgentScan() {
  return { procs: {}, herdr: {}, sessions: Object.create(null), stale: Object.create(null), owners: {}, trees: {} }
}

// Skipped windows and sessions retain their last result. Allow one failed
// snapshot before expiring its rows. A successful empty result clears them now.
// With no new scan, immediately evict stale owners on a window model change.
function mergeAgentScan(previous, scan, requested, current) {
  var old = previous.owners
  function stillValid(pid) { return validAgentTree(old[pid], previous.trees[pid], current) }
  if (!scan && Object.keys(old).every(stillValid)) return previous
  var next = emptyAgentScan()
  var deferred = new Set(scan ? scan.deferred : [])
  var attempted = new Set(scan ? Object.values(scan.herdr) : [])
  if (scan) for (var name of scan.deferredSessions || []) attempted.delete(name)
  for (var pid of Object.keys(current)) {
    if (!current[pid]) continue
    var fresh = scan && requested[pid] && !deferred.has(Number(pid))
    var data = fresh ? scan : previous
    var owner = fresh ? requested[pid] : old[pid]
    if (!owner || !validAgentTree(owner, data.trees[pid], current)) continue
    next.owners[pid] = owner
    next.trees[pid] = data.trees[pid]
    if (data.procs[pid]) next.procs[pid] = data.procs[pid]
    var session = data.herdr[pid]
    if (!session) continue
    next.herdr[pid] = session
    var rows = scan && scan.sessions[session]
    if (!rows && previous.herdr[pid] === session && stillValid(pid)) {
      var failed = attempted.has(session)
      if (failed && previous.stale[session]) continue
      rows = previous.sessions[session]
      if (rows && rows.length && (failed || previous.stale[session])) next.stale[session] = true
    }
    if (Array.isArray(rows)) next.sessions[session] = rows
  }
  return next
}

// Only an actual array can replace the last successful query, including [].
function parseT3Threads(text) {
  if (!text || text.length > 2097152) return null
  try {
    var rows = JSON.parse(text)
    if (Array.isArray(rows) && rows.length <= 12 && rows.every(function(r) { return r && typeof r === "object" })) return rows
  } catch (e) {}
  return null
}

// A T3 Code thread as T3's own awareness reads it: a pending question or
// approval waits on you, a live run works, a finished or failed run you have
// not opened since is "done" or "waiting", and a settled thread is quiet.
var T3_LIVE = ["queued", "preparing", "starting", "running", "waiting"]
function t3ThreadState(t) {
  if (t.pending > 0 || t.run === "waiting") return "waiting"
  if (T3_LIVE.indexOf(t.run) >= 0) return "working"
  if (t.settledAt || !t.completedAt || (t.lastVisitedAt && t.lastVisitedAt >= t.completedAt)) return ""
  return t.run === "failed" ? "waiting" : t.run === "completed" ? "done" : ""
}

// T3 Code project icon palette and deterministic monogram generator, matching
// T3 Code's sidebar badges (dark -400 / light -600 Tailwind shades).
var T3_ICON_COLORS = [
  "gray", "red", "orange", "amber", "yellow", "lime", "green", "emerald", "teal",
  "cyan", "sky", "blue", "indigo", "violet", "purple", "fuchsia", "pink", "rose"
]
var T3_ICON_DARK = {
  gray: "#9ca3af", red: "#f87171", orange: "#fb923c", amber: "#fbbf24",
  yellow: "#facc15", lime: "#a3e635", green: "#4ade80", emerald: "#34d399",
  teal: "#2dd4bf", cyan: "#22d3ee", sky: "#38bdf8", blue: "#60a5fa",
  indigo: "#818cf8", violet: "#a78bfa", purple: "#c084fc", fuchsia: "#e879f9",
  pink: "#f472b6", rose: "#fb7185"
}
var T3_ICON_LIGHT = {
  gray: "#4b5563", red: "#dc2626", orange: "#ea580c", amber: "#d97706",
  yellow: "#ca8a04", lime: "#65a30d", green: "#16a34a", emerald: "#059669",
  teal: "#0d9488", cyan: "#0891b2", sky: "#0284c7", blue: "#2563eb",
  indigo: "#4f46e5", violet: "#7c3aed", purple: "#9333ea", fuchsia: "#c026d3",
  pink: "#db2777", rose: "#e11d48"
}

function t3ProjectMonogram(title) {
  var s = String(title || "")
  if (typeof s.normalize === "function") s = s.normalize("NFKC")
  var words = s.trim().split(/[\s._\-/\\:,;|()\[\]{}<>@#$%^&*+=~`"'!?]+/).filter(Boolean)
  if (!words.length) return "PR"
  var chars = Array.from(words[0])
  var first = chars[0] || "P"
  if (/^[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/.test(first)) return first
  var second = chars.slice(1).find(function(c) { return /^[0-9]$/.test(c) })
    || (words.length > 1 ? Array.from(words[words.length - 1])[0] : chars[chars.length - 1])
    || first
  return (first + second).toUpperCase()
}

function t3ProjectColorName(title) {
  var s = String(title || "")
  if (typeof s.normalize === "function") s = s.normalize("NFKC")
  s = s.trim().toLowerCase() || "project"
  var n = 0
  for (var i = 0; i < s.length; i++) {
    var cp = s.codePointAt(i)
    if (cp > 0xffff) i++
    n = (n * 31 + cp) % T3_ICON_COLORS.length
  }
  return T3_ICON_COLORS[n] || "blue"
}

function t3ProjectColorHex(colorName, surface) {
  var name = Object.prototype.hasOwnProperty.call(T3_ICON_DARK, colorName) ? colorName : "blue"
  var s = typeof surface === "string" ? parseCss(surface) : surface
  var rgb = s && typeof s.r === "number" && typeof s.g === "number" && typeof s.b === "number"
    ? { r: s.r, g: s.g, b: s.b } : { r: 0, g: 0, b: 0 }
  var lum = luminance(rgb)
  var light = contrastFromLum(0, lum) > contrastFromLum(1, lum)
  return light ? T3_ICON_LIGHT[name] : T3_ICON_DARK[name]
}

function t3ProjectIcon(title, raw) {
  var fallbackText = t3ProjectMonogram(title)
  var fallbackColor = t3ProjectColorName(title)
  if (raw && typeof raw === "object") {
    if (raw.kind === "emoji" && typeof raw.emoji === "string") {
      var emoji = raw.emoji.trim()
      if (emoji.length >= 1 && emoji.length <= 16 && !/[\x00-\x1f]/.test(emoji))
        return { kind: "emoji", emoji: emoji }
    }
    if (raw.kind === "png" && typeof raw.data === "string" && raw.data.length <= 87384
        && /^iVBORw0KGgo[A-Za-z0-9+/]+=*$/.test(raw.data)) {
      return { kind: "png", url: "data:image/png;base64," + raw.data, text: fallbackText, color: fallbackColor }
    }
    if (raw.kind === "monogram") {
      var color = typeof raw.color === "string" && Object.prototype.hasOwnProperty.call(T3_ICON_DARK, raw.color)
        ? raw.color : fallbackColor
      var text = typeof raw.text === "string" ? raw.text.trim() : ""
      if (!text || text.length > 8 || /[\x00-\x1f]/.test(text)) text = fallbackText
      return { kind: "monogram", text: text, color: color }
    }
  }
  return { kind: "monogram", text: fallbackText, color: fallbackColor }
}

// Pending decisions share the badge with failures but come first in the menu.
function t3MenuRank(t) {
  if (t.pending > 0 || t.run === "waiting") return 4
  return AGENT_RANK[t3ThreadState(t)] || 0
}

// { address: { agent, state, count, rows } } for windows with an agent in
// them. `reports` is agentWindows' { address: state } from the hooks; rows
// are what the window's menu lists (herdr's agents, T3 Code's threads). T3
// Code's windows share one badge and the same recent threads.
var MENU_ROWS = 8
function agentInfo(scan, windows, reports, owners = agentOwners(windows), limit = MENU_ROWS) {
  var out = {}
  function put(address, agent, state) {
    var cur = out[address] || (out[address] = { agent: "", state: "", count: 0, rows: [] })
    if (agent && (!cur.agent || strongerAgentState(cur.state, state) !== cur.state)) cur.agent = agent
    cur.state = strongerAgentState(cur.state, state)
    return cur
  }
  for (var address in reports || {}) put(address, "", reports[address])
  if (!scan) return out
  var recent = scan.t3 || []
  if (recent.length > limit) recent = recent.slice().sort(function(a, b) { return t3MenuRank(b) - t3MenuRank(a) })
  var threads = recent.map(function(t) {
    var row = { id: t.id, text: clip(t.title, 128), state: t3ThreadState(t) }
    var project = clip(t.project, 64)
    if (project) {
      row.project = project
      row.projectId = typeof t.projectId === "string" && t.projectId ? t.projectId.slice(0, 128) : project
      row.projectIcon = t3ProjectIcon(project, t.projectIcon)
    }
    return row
  })
  windows.forEach(function(w) {
    var key = String(w.pid)
    if (isT3Code(w.key)) {
      if (!scan.t3) return
      var cur = put(w.address, "", "")
      threads.forEach(function(t) {
        cur.state = strongerAgentState(cur.state, t.state)
        if (t.state === "working") cur.count++
      })
      // The scanner aggregates all threads before returning the recent rows.
      var totals = scan.t3[0]
      if (totals) {
        cur.state = strongerAgentState(cur.state, ["", "done", "working", "waiting"][totals.strongest])
        cur.count = Math.max(cur.count, totals.workingCount || 0)
      }
      cur.rows = threads.slice(0, limit).map(function(t) { return Object.assign({ address: w.address }, t) })
      return
    }
    // A previous scan may still contain a PID that has since become shared.
    if (!owners[key]) return
    var agent = scan.procs[key]
    if (typeof agent === "string" && /^[a-z0-9-]{1,64}$/.test(agent)) put(w.address, agent, "")
    var session = scan.herdr[key]
    var list = typeof session === "string" && Object.prototype.hasOwnProperty.call(scan.sessions, session)
      && Array.isArray(scan.sessions[session]) ? scan.sessions[session] : []
    if (list.length > limit) {
      function rank(a) { return AGENT_RANK[herdrState(a && a.agent_status)] || 0 }
      list = list.slice().sort(function(a, b) { return rank(b) - rank(a) })
    }
    list.forEach(function(a) {
      if (!a || typeof a !== "object") return
      var id = String(a.agent || "")
      var logo = Object.prototype.hasOwnProperty.call(HERDR_AGENTS, id) ? HERDR_AGENTS[id] : id
      var cur = put(w.address, logo, herdrState(a.agent_status))
      if (scan.stale && scan.stale[session]) cur.stale = true
      if (cur.rows.length < limit)
        cur.rows.push({ agent: id, text: clip(a.title || id, 128), state: herdrState(a.agent_status),
          session: session, pane: String(a.pane_id || ""), address: w.address })
    })
  })
  return out
}

// Group T3 Code threads that share a project (2+ threads) into tree groups,
// ordered by each group's first (highest-priority, most recent) thread.
// Single-thread projects stay flat with the project name as a subtle note;
// unassigned threads stay flat without a note.
function groupThreadRows(rows) {
  var list = Array.isArray(rows) ? rows : []
  var counts = Object.create(null)
  var grouped = Object.create(null)
  list.forEach(function(r) {
    if (!r || !r.project) return
    var key = r.projectId || r.project
    counts[key] = (counts[key] || 0) + 1
    if (!grouped[key]) grouped[key] = []
    grouped[key].push(r)
  })
  var emitted = Object.create(null)
  var out = []
  list.forEach(function(r) {
    if (!r) return
    var key = r.project ? (r.projectId || r.project) : ""
    if (key && counts[key] >= 2) {
      if (emitted[key]) return
      emitted[key] = true
      var members = grouped[key]
      var state = ""
      members.forEach(function(m) { state = strongerAgentState(state, m.state || "") })
      out.push({ kind: "group", id: key, title: r.project, count: members.length, state: state,
        icon: r.projectIcon || t3ProjectIcon(r.project, null), rows: members })
    } else {
      out.push({ kind: "row", row: r, note: r.project || "",
        icon: r.project ? (r.projectIcon || t3ProjectIcon(r.project, null)) : null })
    }
  })
  return out
}

// A ranking change can move a valid target out of the cached menu. Check
// ownership before asking for the selected ID independently of that menu.
function liveAgentOwner(row, owner, ws, mapped) {
  if (!row || !owner || !owner.toplevel || !(owner.pid > 1) || row.address !== owner.address) return null
  var current = liveWindows([owner], mapped, owner.key, ws)[0]
  if (!sameAgentWindow(owner, current)) return null
  if (isT3Code(current.key)) {
    if (typeof row.id !== "string" && !Number.isSafeInteger(row.id)) return null
    if (!/^[^\0]{1,256}$/.test(String(row.id))) return null
  } else {
    if (!/^[a-zA-Z0-9][a-zA-Z0-9:._-]{0,63}$/.test(row.pane || "")) return null
    if (agentOwners(mapped)[current.pid] !== current) return null
  }
  return current
}

function liveAgentWindow(row, owner, ws, mapped, info) {
  var current = liveAgentOwner(row, owner, ws, mapped)
  if (!current) return null
  var entry = info[current.address]
  if (!entry) return null
  if (isT3Code(current.key))
    return entry.rows.some(function(r) { return r.id === row.id }) ? current : null
  return entry.rows.some(function(r) {
    return r.session === row.session && r.pane === row.pane && r.agent === row.agent
  }) ? current : null
}

// Deep link to a specific T3 Code thread on the local environment, matching
// T3 Code's desktop URL handler (t3code://threads/<environmentId>/<threadId>).
function t3ThreadUrl(envId, threadId) {
  if (typeof envId !== "string" || !/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(envId)) return ""
  if (typeof threadId !== "string" && !Number.isSafeInteger(threadId)) return ""
  var id = String(threadId)
  if (!/^[^\0\r\n]{1,256}$/.test(id) || id === "." || id === "..") return ""
  return "t3code://threads/" + encodeURIComponent(envId) + "/" + encodeURIComponent(id)
}

// What an icon standing for some windows shows: the strongest state, the
// agent of the window that has it, the count of T3 Code's working threads
// and the menu of the strongest window with rows.
var EMPTY_AGENT = { agent: "", state: "", count: 0, rows: [] }
function agentSummary(windows, info) {
  if (!windows || !windows.length || !info) return EMPTY_AGENT
  var out = null
  var menu = null
  for (var j = 0; j < windows.length; j++) {
    var i = info[windows[j].address]
    if (!i) continue
    if (!out) out = { agent: "", state: "", count: 0, rows: [] }
    if (i.agent && (!out.agent || strongerAgentState(out.state, i.state) !== out.state)) out.agent = i.agent
    out.state = strongerAgentState(out.state, i.state)
    if (i.count > out.count) out.count = i.count
    if (i.rows.length && (!menu || (menu.stale && !i.stale)
        || (!!menu.stale === !!i.stale && strongerAgentState(menu.state, i.state) !== menu.state))) {
      out.rows = i.rows
      menu = i
    }
  }
  return out || EMPTY_AGENT
}

// Strongest agent state across a list of section/shelf items without allocating.
function itemsAgentState(items, info) {
  if (!items || !items.length || !info) return ""
  var state = ""
  for (var i = 0; i < items.length; i++) {
    var ws = items[i].windows
    if (!ws) continue
    for (var j = 0; j < ws.length; j++) {
      var entry = info[ws[j].address]
      if (entry && entry.state) {
        state = strongerAgentState(state, entry.state)
        if (state === "waiting") return state
      }
    }
  }
  return state
}

// Hyprland can report urgency just before the same window gains focus.
// Keep the original deadline per address so one app cannot delay another
// or keep its own pulse alive by repeating the event.
function updateAttention(current, windows, now, event, data) {
  var requests = current.requests
  var focus = current.focus
  // An empty workspace has an explicit focus change but no window address.
  // Keep it distinct from a missing IPC report until Wayland catches up.
  if (event === "activewindowv2" && data === "") focus = "none"
  else if (event) {
    var hex = String(data || "").trim().replace(/^0x/i, "").toLowerCase()
    if (!/^[0-9a-f]+$/.test(hex)) return current
    var addr = "0x" + hex
    var requested = requests[addr] !== undefined
    if (event === "activewindowv2") focus = addr
    if (event === "closewindow" && addr === focus) focus = undefined
    if (event === "urgent" ? !requested : requested) {
      requests = Object.assign({}, requests)
      if (event === "urgent") requests[addr] = now
      else delete requests[addr]
    }
  }

  // An IPC focus change can precede Wayland deactivating the old client.
  // Remember the conflict even if urgency has not arrived yet, and forget
  // it as soon as the model catches up.
  if (focus && !windows.some(function(w) { return w.focused && w.address !== focus })) focus = undefined
  if (event && requests === current.requests && focus === current.focus) return current
  var next = { requests: {}, urgent: {}, nextAt: 0 }
  if (focus) next.focus = focus
  for (var address in requests) {
    var w = windows.find(function(win) { return win.address === address })
    var showAt = requests[address] + 150
    // Wait out a missing handle or disputed focus only during the grace period.
    var disputed = focus && focus !== address && now < showAt
    if (w ? w.focused && !disputed : now >= showAt) continue
    var stopAt = showAt + 4800 // Four 1200 ms pulse cycles.
    next.requests[address] = requests[address]
    if (now >= showAt) next.urgent[address] = now < stopAt ? "pulse" : "steady"
    var deadline = now < showAt ? showAt : stopAt
    if (deadline > now && (!next.nextAt || deadline < next.nextAt)) next.nextAt = deadline
  }
  return next
}

function windowUrgency(windows, urgent) {
  var result = ""
  for (var i = 0; i < windows.length; i++) {
    var state = urgent[windows[i].address]
    if (state === "pulse") return state
    if (state) result = state
  }
  return result
}

// Whether any window in a list of section/shelf items is marked urgent.
function itemsUrgent(items, urgent) {
  if (!items || !items.length || !urgent) return false
  for (var i = 0; i < items.length; i++) {
    var ws = items[i].windows
    if (!ws) continue
    for (var j = 0; j < ws.length; j++) if (urgent[ws[j].address]) return true
  }
  return false
}

// A 135-degree spinner arc on 24x24, replacing a per-badge Canvas buffer.
function agentSpinnerSvg(color) {
  return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"24\" height=\"24\">"
    + "<path d=\"M12 2.4A9.6 9.6 0 0 1 18.79 18.79\" fill=\"none\" stroke=\"" + color
    + "\" stroke-width=\"3.2\" stroke-linecap=\"round\"/></svg>"
}

function chevronSvg(color) {
  return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 12 12\" width=\"12\" height=\"12\">"
    + "<path d=\"M4.25 2.5L7.75 6L4.25 9.5\" fill=\"none\" stroke=\"" + color
    + "\" stroke-width=\"1.5\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></svg>"
}

// Omarchy's dock visibility modes that show it. Turning it back on restores
// the saved one; anything else read from the config falls back to Omarchy's default.
// `omarchy dock pinned`: one desktop id per line, in dock order. The shelf
// takes them once, without ".desktop", each only the first time it appears.
function omarchyPins(text) {
  var out = []
  String(text || "").split("\n").forEach(function(line) {
    var id = line.trim().replace(/\.desktop$/, "")
    if (id && /^[^\s/]+$/.test(id) && out.indexOf(id) < 0) out.push(id)
  })
  return out
}

var omarchyDockModes = ["always", "first-app", "hidden"]
var OMARCHY_DOCK_CHOICES = ["off", "minimize", "on"]

// Hiding the built-in dock changes shared settings and restores windows.
// Only an explicit one-time request can authorize it before the welcome dialog.
function hideDockOnSetup(revision, saved) {
  return !!revision && revision !== "missing" && saved.onboardingHideDock === true
    && saved.onboardingSeen !== true && saved.onboardingAutoHid !== true
}

function omarchyDockMode(on, saved) {
  if (!on) return "off"
  return omarchyDockModes.indexOf(saved) >= 0 ? saved : "first-app"
}

function omarchyDockBackgroundRestore(saved) {
  return saved === "auto" || saved === "glassy" ? saved : ""
}

// Parse `omarchy plugin list --json` and return true/false for `id`'s enabled
// state, or null when the output cannot be read or omits that plugin.
// Note: Omarchy's `active` field only applies to bar plugins, so service
// plugins like `omarchy.dock` always report `active: false`.
function parsePluginEnabled(text, id) {
  if (!text || text.length > 524288 || !id) return null
  var list
  try { list = JSON.parse(text) } catch (e) { return null }
  if (!Array.isArray(list)) return null
  for (var i = 0; i < list.length; i++) {
    var p = list[i]
    if (p && p.id === id && typeof p.enabled === "boolean") return p.enabled
  }
  return null
}

// Derive the 3-way Omarchy dock state from live reads:
//   - `choice`:            configured mode ("off" | "minimize" | "on", or "" if unknown)
//   - `active`:            true only when Omarchy's dock is actually on screen
//   - `minimizeReady`:     built-in plugin disabled while visibility != "off"
//   - `needsRestart`:      plugin enabled in config yet fails to answer IPC
//   - `needsVisibility`:   plugin disabled outside Spacedock while visibility is "off"
function omarchyDockState(pluginEnabled, visibility, pluginLoaded) {
  var vis = String(visibility || "").trim()
  var visOn = omarchyDockModes.indexOf(vis) >= 0
  var known = vis === "off" || visOn
  var needsRestart = pluginEnabled === true && pluginLoaded === false
  var needsVisibility = pluginEnabled === false && vis === "off"
  var minimizeReady = pluginEnabled === false && visOn
  var active = visOn && pluginEnabled === true && pluginLoaded === true
  var choice = !known ? "" : pluginEnabled === false ? "minimize" : visOn ? "on" : "off"
  return {
    known: known,
    active: active,
    minimizeReady: minimizeReady,
    choice: choice,
    needsRestart: needsRestart,
    needsVisibility: needsVisibility
  }
}

// Ordered `omarchy` CLI steps and pre/post config patches to move Omarchy's
// dock to target ("off" | "minimize" | "on").
//   - `prePatch`:  saved BEFORE running CLI steps; abort if saving fails so
//                  restore preferences are never lost.
//   - `postPatch`: saved AFTER all CLI steps succeed (e.g., clearing a saved
//                  background only once it has been restored).
// Minimize-only keeps the glass toggle off. Leaving that mode restores
// the previous background unless the user has already changed it.
function omarchyDockPlan(target, state) {
  var vis = String((state && state.visibility) || "").trim()
  var bg = String((state && state.background) || "").trim()
  var enabled = state ? state.pluginEnabled : null
  var mode = omarchyDockMode(true, state ? state.savedMode : "")
  var savedBg = omarchyDockBackgroundRestore(state ? state.savedBg : "")
  var curBg = omarchyDockBackgroundRestore(bg)
  var steps = []
  var prePatch = {}
  var postPatch = {}

  if (target === "off") {
    if (omarchyDockModes.indexOf(vis) >= 0) prePatch.omarchyDockRestore = vis
    if (vis !== "off") steps.push(["omarchy", "dock", "visibility", "off"])
    if (savedBg && bg === "none") steps.push(["omarchy", "dock", "background", savedBg])
    if (savedBg) postPatch.omarchyDockBackgroundRestore = ""
    if (enabled === false) steps.push(["omarchy", "plugin", "enable", "omarchy.dock"])
    return { steps: steps, prePatch: prePatch, postPatch: postPatch, ensureActive: false }
  }

  if (target === "minimize") {
    if (omarchyDockModes.indexOf(vis) >= 0) prePatch.omarchyDockRestore = vis
    if (bg !== "none" && curBg) prePatch.omarchyDockBackgroundRestore = curBg
    if (enabled !== false) steps.push(["omarchy", "plugin", "disable", "omarchy.dock"])
    if (bg !== "none") steps.push(["omarchy", "dock", "background", "none"])
    if (vis === "off") steps.push(["omarchy", "dock", "visibility", mode])
    return { steps: steps, prePatch: prePatch, postPatch: postPatch, ensureActive: false }
  }

  if (target === "on") {
    if (savedBg && bg === "none") steps.push(["omarchy", "dock", "background", savedBg])
    if (savedBg) postPatch.omarchyDockBackgroundRestore = ""
    if (vis === "off") steps.push(["omarchy", "dock", "visibility", mode])
    if (enabled === false) steps.push(["omarchy", "plugin", "enable", "omarchy.dock"])
    return { steps: steps, prePatch: prePatch, postPatch: postPatch, ensureActive: true }
  }

  return { steps: steps, prePatch: prePatch, postPatch: postPatch, ensureActive: false }
}

// ---- contrast ---------------------------------------------------------------
// Colours are { r, g, b[, a] } in 0..1, as QML's color gives them.

// WCAG 2 relative luminance and contrast ratio (1..21).
function luminance(c) {
  function channel(v) { return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
}
function contrastFromLum(x, y) {
  return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)
}
function contrast(a, b) {
  return contrastFromLum(luminance(a), luminance(b))
}

function mix(a, b, t) {
  return { r: a.r + (b.r - a.r) * t, g: a.g + (b.g - a.g) * t, b: a.b + (b.b - a.b) * t }
}

// What shows for a see-through fill laid over the colour under it.
function over(fill, under) {
  return mix(under, fill, fill.a === undefined ? 1 : fill.a)
}

// The colour itself when it reads on bg at the ratio given, else the least
// step of it toward white or black (whichever bg leaves more room for) that
// does, so a theme's hue survives wherever it can.
function readable(fg, bg, ratio) {
  var lb = luminance(bg)
  if (contrastFromLum(luminance(fg), lb) >= ratio) return fg
  var to = contrastFromLum(1, lb) >= contrastFromLum(0, lb)
    ? { r: 1, g: 1, b: 1 } : { r: 0, g: 0, b: 0 }
  var lo = 0, hi = 1
  for (var i = 0; i < 16; i++) {
    var t = (lo + hi) / 2
    if (contrastFromLum(luminance(mix(fg, to, t)), lb) >= ratio) hi = t
    else lo = t
  }
  return mix(fg, to, hi)
}

// "#rrggbb" or "rgb(r,g,b)" (0..255) to a colour, and back to "#rrggbb".
function parseCss(s) {
  s = String(s || "")
  var m = s.match(/^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i)
  if (m) return { r: parseInt(m[1], 16) / 255, g: parseInt(m[2], 16) / 255, b: parseInt(m[3], 16) / 255 }
  m = s.match(/^rgb\((\d+),\s*(\d+),\s*(\d+)\)$/)
  return m ? { r: m[1] / 255, g: m[2] / 255, b: m[3] / 255 } : null
}
function toCss(c) {
  return "#" + [c.r, c.g, c.b].map(function(v) {
    var h = Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16)
    return h.length < 2 ? "0" + h : h
  }).join("")
}

function fitCss(css, bg, ratio) {
  var c = parseCss(css)
  return c ? toCss(readable(c, bg, ratio)) : css
}

// The art palette (folderArt, kindArt) fitted to the surface it lies on:
// the paper (lighter, dark) stands off it at 2:1, so a folder or a card
// keeps its shape, and the accent and kind colours drawn on the paper read
// there at 3:1.
function fitPalette(pal, surface) {
  var out = Object.assign({}, pal)
  out.lighter = fitCss(pal.lighter, surface, 2)
  out.dark = fitCss(pal.dark, surface, 2)
  var paper = parseCss(out.lighter) || surface
  out.accent = fitCss(pal.accent, paper, 3)
  out.muted = fitCss(pal.muted, paper, 3)
  out.colors = {}
  for (var k in pal.colors || {}) out.colors[k] = fitCss(pal.colors[k], paper, 3)
  return out
}

// Flat dock icons (drives and tailnet machines) fill their shape in
// the accent directly over the dock's backdrop, with their glyph cut out in
// the background colour: fit the fill against the dock and the glyph against
// the fill to keep the smaller symbols legible.
function fitSolidPalette(pal, surface) {
  var out = Object.assign({}, pal)
  out.accent = fitCss(pal.accent, surface, 3)
  var fill = parseCss(out.accent) || surface
  out.background = fitCss(pal.background, fill, 3)
  return out
}

// Keep Omarchy's icon colours independent of the wallpaper. When the main
// colour blends into it, adjust the silhouette instead of tinting the face.
function dockIconPalette(pal, roles, surface) {
  var accent = roles.icon_main || toCss(parseCss(pal.accent))
  var fill = parseCss(accent)
  var ink = fitCss(roles.icon_contrast || pal.background, fill, 4.5)
  var end = roles.icon_main_end || accent
  var shadow = roles.icon_shadow || pal.dark
  // The count badge sits over the icon rather than cutting through its face:
  // gently tint the theme background toward the icon accent and mix an opaque
  // border so Qt's non-overlapping border strip stays solid on every surface.
  var base = parseCss(pal.background) || parseCss(ink)
  var badgeFill = base && fill ? mix(base, fill, 0.12) : base
  var badgeText = fill && badgeFill ? readable(fill, badgeFill, 4.5) : fill
  var badgeBorder = badgeFill && badgeText ? mix(badgeFill, badgeText, 0.32) : badgeText
  return {
    accent: accent,
    end: contrast(parseCss(end), parseCss(ink)) >= 3 ? end : accent,
    background: ink,
    shadow: shadow,
    edge: contrast(fill, surface) < 2 ? fitCss(shadow, surface, 3) : "none",
    paper: roles.icon_paper || pal.foreground,
    mark: roles.icon_mark || pal.muted,
    badgeFill: badgeFill ? toCss(badgeFill) : ink,
    badgeBorder: badgeBorder ? toCss(badgeBorder) : accent,
    badgeText: badgeText ? toCss(badgeText) : accent
  }
}

// Hyprland's ignore_alpha threshold for the dock's blur rule: high enough
// that anti-aliased rounded-corner pixels (including faint shadow strokes)
// stay below the cutoff instead of catching a dark blur rim, yet safely
// below the dock fill's own quantized alpha and translucent popups.
function blurIgnoreAlpha(fillAlpha) {
  var a = typeof fillAlpha === "number" && isFinite(fillAlpha) ? fillAlpha : 0
  if (a <= 0) return 0.05
  var cutoff = Math.min(a * 0.88, a - 0.02)
  return Math.round(Math.max(0.01, Math.min(0.65, cutoff)) * 100) / 100
}

// Tonal stroke for a surface: deepens light surfaces in their own hue and
// lifts dark ones toward white, keeping warm themes warm and cool ones cool.
function surfaceStroke(surface) {
  function clamp01(v) { return typeof v === "number" && isFinite(v) ? Math.max(0, Math.min(1, v)) : 0 }
  function shade(v) { return Math.pow(clamp01(v), 2.4) * 0.35 }
  var s = { r: clamp01(surface && surface.r), g: clamp01(surface && surface.g), b: clamp01(surface && surface.b) }
  var lum = luminance(s)
  var light = contrastFromLum(0, lum) > contrastFromLum(1, lum)
  return {
    surface: s,
    lum: lum,
    light: light,
    color: light ? { r: shade(s.r), g: shade(s.g), b: shade(s.b) } : mix(s, { r: 1, g: 1, b: 1 }, 0.85)
  }
}

// Tonal border fitted to the dock's active surface (fill over wallpaper):
// deepens light surfaces in their own hue and lifts dark ones toward white
// until the rendered stroke stands off both the card and the wallpaper at a
// subtle contrast. Composited over fill so Qt's non-overlapping border strip
// stays opaque on opaque docks and matches glass opacity on translucent ones.
function dockBorder(fill, wallpaper) {
  function clamp01(v) { return typeof v === "number" && isFinite(v) ? Math.max(0, Math.min(1, v)) : 0 }
  var f = fill || { r: 0, g: 0, b: 0, a: 0 }
  var fr = clamp01(f.r), fg = clamp01(f.g), fb = clamp01(f.b)
  var fa = typeof f.a === "number" && isFinite(f.a) ? clamp01(f.a) : 1
  var w = wallpaper ? { r: clamp01(wallpaper.r), g: clamp01(wallpaper.g), b: clamp01(wallpaper.b) }
    : { r: fr, g: fg, b: fb }
  var tone = surfaceStroke(over({ r: fr, g: fg, b: fb, a: fa }, w))
  var surface = tone.surface, lumSurf = tone.lum, lumWall = luminance(w), light = tone.light, stroke = tone.color
  var targetSurf = fa === 0 ? 1.6 : light ? 1.38 : 1.45
  var targetWall = fa === 0 ? 1.6 : 1.28
  var sa = 0.34, best = -1
  for (var i = 12; i <= 34; i++) {
    var t = i / 100
    var lSeen = luminance(mix(surface, stroke, t))
    var cs = contrastFromLum(lSeen, lumSurf)
    var cw = contrastFromLum(lSeen, lumWall)
    if (cs >= targetSurf && cw >= targetWall) { sa = t; break }
    var score = Math.min(cs / targetSurf, cw / targetWall)
    if (score > best) { best = score; sa = t }
  }
  var a = sa + fa * (1 - sa)
  return {
    r: a > 0 ? (sa * stroke.r + fa * (1 - sa) * fr) / a : stroke.r,
    g: a > 0 ? (sa * stroke.g + fa * (1 - sa) * fg) / a : stroke.g,
    b: a > 0 ? (sa * stroke.b + fa * (1 - sa) * fb) / a : stroke.b,
    a: a
  }
}

// Tonal divider drawn over a dock surface (card backdrop or workspace pill):
// shares dockBorder's hue at a slightly gentler contrast so crisp rounded-pixel
// dividers match the visual weight of the outer border without overpowering it.
function dockDivider(surface) {
  var tone = surfaceStroke(surface)
  var s = tone.surface, lumSurf = tone.lum, stroke = tone.color
  var target = tone.light ? 1.28 : 1.35
  var sa = 0.34
  for (var i = 10; i <= 34; i++) {
    var t = i / 100
    if (contrastFromLum(luminance(mix(s, stroke, t)), lumSurf) >= target) {
      sa = t
      break
    }
  }
  return { r: stroke.r, g: stroke.g, b: stroke.b, a: sa }
}

// The current workspace's fill when no dock card lies under it: kept as it is
// where it stands off the wallpaper, else shifted toward the wallpaper's own
// tonal stroke by the least step that does.
function workspacePill(fill, wallpaper) {
  var stroke = surfaceStroke(wallpaper).color
  var c = fill
  for (var i = 0; i <= 50; i++) {
    c = mix(fill, stroke, i / 50)
    c.a = fill.a
    if (contrast(over(c, wallpaper), wallpaper) >= 1.25) break
  }
  return c
}

// Spacedock's own settings window is a regular Quickshell toplevel. Identify
// it by app id and translated title so the dock can focus or hide it cleanly.
function isSettingsWindow(w, title) {
  return !!(w && w.toplevel && w.toplevel.appId === "org.quickshell" && title && w.toplevel.title === title)
}

// Hyprland Lua rule that opens Spacedock's settings floating and centered
// (picking up Omarchy's native floating titlebar and theme borders). Escapes
// both RE2 regex syntax and Lua string delimiters.
function settingsWindowRule(title) {
  var t = String(title || "")
  if (!t || /[\x00-\x1f\x7f]/.test(t)) return ""
  var pattern = "^" + t.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "$"
  var lua = pattern.replace(/\\/g, "\\\\").replace(/"/g, '\\"')
  return "if hl and hl.window_rule and _G.spacedock_settings_sig ~= \"" + lua + "\" then "
    + "if _G.spacedock_settings_rule then _G.spacedock_settings_rule:set_enabled(false) end "
    + "_G.spacedock_settings_rule = hl.window_rule({ match = { class = \"^org\\\\.quickshell$\", title = \"" + lua + "\" }, float = true, center = true }) "
    + "_G.spacedock_settings_sig = \"" + lua + "\" end"
}

// A border width in whole device pixels. At scale 1.25 a border of 1 covers
// 1.25 pixels, and each side rounds to one or two depending on where it falls.
// Needs border.pixelAligned: false, or Qt rounds the width back.
function stroke(width, scale) {
  var s = typeof scale === "number" && isFinite(scale) && scale > 0 ? scale : 1
  return width > 0 ? Math.max(1, Math.round(width * s)) / s : 0
}

// Snap a 1 px logical divider to an exact device-pixel column centred on its
// slot so fractional scales never draw neighbouring dividers at uneven widths.
function hairline(globalX, scale) {
  var s = typeof scale === "number" && isFinite(scale) && scale > 0 ? scale : 1
  var x = typeof globalX === "number" && isFinite(globalX) ? globalX : 0
  var phys = Math.max(1, Math.round(s))
  var width = phys / s
  var snapped = Math.round((x + (1 - width) / 2) * s) / s
  return { offset: snapped - x, width: width }
}

// ---- tailnet ----------------------------------------------------------------

// "auto" folds the group once it holds more than TAILNET_FOLD_OVER machines.
var TAILNET_FOLDS = ["auto", "open", "folded"]
var TAILNET_FOLD_OVER = 3

function tailnetFolded(mode, count) {
  return mode === "folded" || (mode === "auto" && count > TAILNET_FOLD_OVER)
}

// The online machines of `tailscale status --json`, by name, and whether
// Taildrop is on for this tailnet; nothing when Tailscale is not running.
function parseTailnet(raw) {
  var none = { devices: [], fileSharing: false }
  if (!raw || raw.length > 8388608) return none
  var s
  try { s = JSON.parse(raw || "") } catch (e) { return none }
  if (!s || s.BackendState !== "Running") return none
  if (!s.Peer || typeof s.Peer !== "object" || Array.isArray(s.Peer) || Object.keys(s.Peer).length > 4096) return none
  var self = s.Self || {}
  if (self.Capabilities && !Array.isArray(self.Capabilities)) return none
  var cap = "https://tailscale.com/cap/file-sharing"
  var fileSharing = !!(self.CapMap && self.CapMap[cap] !== undefined) || (self.Capabilities || []).indexOf(cap) >= 0
  var devices = []
  for (var id in s.Peer || {}) {
    var p = s.Peer[id] || {}
    if (p.Online !== true || id.length > 256 || typeof p.DNSName !== "string"
        || p.DNSName.length > 254 || (p.HostName && (typeof p.HostName !== "string" || p.HostName.length > 255))
        || (p.OS && (typeof p.OS !== "string" || p.OS.length > 64))) continue
    var dns = String(p.DNSName || "").replace(/\.$/, "")
    if (/\.mullvad\.ts\.net$/i.test(dns)) continue
    var ips = p.TailscaleIPs || []
    if (!Array.isArray(ips) || ips.length > 64 || !ips.every(function(ip) { return typeof ip === "string" && ip.length <= 64 })) continue
    if (devices.length >= 512) return none
    var host = String(p.HostName || "")
    // Tailscale grades each peer for Taildrop; older daemons say nothing, then same owner.
    var target = typeof p.TaildropTarget === "number" && p.TaildropTarget !== 0 ? p.TaildropTarget === 1
      : String(p.UserID || "") !== "" && String(p.UserID) === String(self.UserID || "")
    devices.push({
      id: id,
      name: host && host.toLowerCase() !== "localhost" ? host : dns.split(".")[0] || host,
      dns: dns,
      ipv4: ips.find(function(ip) { return /^100\./.test(ip) }) || "",
      ipv6: ips.find(function(ip) { return /^fd7a:115c:a1e0:/i.test(ip) }) || "",
      os: String(p.OS || "").toLowerCase(),
      canSend: fileSharing && target
    })
  }
  devices.sort(function(a, b) { return a.name.toLowerCase().localeCompare(b.name.toLowerCase()) })
  return { devices: devices, fileSharing: fileSharing }
}

// The sender resolves a DNS name. A menu or drag can outlive that name's
// original owner, so also require the same peer id in the current snapshot.
function currentPeer(devices, selected) {
  if (!selected || !selected.id || !selected.dns || selected.dns.length > 253
      || !selected.dns.split(".").every(function(part) { return /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/i.test(part) })) return null
  var dns = selected.dns.toLowerCase()
  var matches = devices.filter(function(d) { return d.dns.toLowerCase() === dns })
  return matches.length === 1 && matches[0].id === selected.id ? matches[0] : null
}

// A machine's OS as a Nerd Font glyph, as Omarchy's Tailscale panel shows it.
function osGlyph(os) {
  if (os === "linux") return "󰌽"
  if (os === "macos" || os === "ios") return "󰀵"
  if (os === "windows") return "󰍲"
  if (os === "android") return "󰀲"
  return "󰟀"
}

// A tapered wastebasket. The open rim and paper above it distinguish the
// two states even at the smallest dock size.
function trashArt(full, pal) {
  var ink = pal.background, shadow = pal.shadow || ink
  var body = "M20 39H108L98 108Q97 116 88 116H40Q31 116 30 108Z"
  var paper = full ? svgEl("path", { d: "M34 38L21 15 48 5 59 23 69 5 94 14 90 24 106 21 96 39Z",
    fill: pal.paper || ink, stroke: shadow, "stroke-width": 3, "stroke-linejoin": "round" })
    + svgEl("path", { d: "M48 6L63 32M94 14L86 32", stroke: shadow, "stroke-width": 3 }) : ""
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">'
    + iconGradient(pal) + paper
    + svgEl("path", { d: body, fill: shadow, transform: "translate(0 4)" })
    + svgEl("path", { d: body, fill: "url(#face)", stroke: pal.edge || "none", "stroke-width": 3 })
    + svgEl("rect", { x: 13, y: 32, width: 102, height: 14, rx: 5, fill: pal.accent, stroke: shadow, "stroke-width": 3 })
    + svgEl("path", { d: "M43 60L47 100M64 60V100M85 60L81 100", fill: "none", stroke: ink,
      "stroke-width": 7, "stroke-linecap": "round" }) + "</svg>"
}

// A drive on 128×92, as a folder on the dock is drawn: a USB stick in the
// accent, its plug paler, the USB mark cut into it in the background colour.
function driveArt(pal) {
  var r = pal.radius
  return svgArt(svgEl("rect", { x: 0.5, y: 14.5, width: 103, height: 63, rx: r, fill: pal.accent })
    + svgEl("rect", { x: 103.5, y: 28.5, width: 24, height: 35, rx: Math.min(r, 3), fill: pal.accent, "fill-opacity": ".6" })
    + svgGlyph("usb", 52, 46, 44, pal.background, 3))
}

// Labels and mountpoint names can be chosen by the author of the drive.
// Strip markup, control and directional characters before any UI uses them.
function driveLabel(value) {
  return String(value || "").replace(/[\r\n\t]/g, " ")
    .replace(/[\x00-\x1f\x7f-\x9f\u061c\u200b-\u200f\u202a-\u202e\u2060-\u206f<>&]/g, "")
    .replace(/\s+/g, " ").slice(0, 64).replace(/[\ud800-\udbff]$/, "").trim()
}

// The mounted filesystems of hot-plugged disks (USB sticks and drives, SD
// cards). Keep the disk sequence from discovery: a replacement can reuse
// the same device name and mount point before the user chooses Eject.
function parseDrives(raw) {
  if (!raw || raw.length > 4194304) return null
  var list
  // Only a valid inventory can tell us that a drive was unplugged.
  try { list = JSON.parse(raw).blockdevices } catch (e) { return null }
  if (!Array.isArray(list) || list.length > 4096) return null
  var byPath = Object.create(null)
  list.forEach(function(b) { if (b && b.path) byPath[b.path] = b })
  function top(b) {
    for (var n = 0; b.pkname && byPath[b.pkname] && n < 8; n++) b = byPath[b.pkname]
    return !b.pkname && b.type === "disk" && b.hotplug === true ? b.path : ""
  }
  return list.filter(function(b) {
    return b && b.path && typeof b.mountpoint === "string" && b.mountpoint.charAt(0) === "/" && top(b)
  }).map(function(b) {
    var name = driveLabel(b.label) || driveLabel(b.mountpoint.split("/").pop()) || driveLabel(b.path)
    var disk = top(b)
    return { dev: b.path, disk: disk, sequence: String(byPath[disk]["disk-seq"] || ""),
      mountId: String(b.mountId || ""), path: b.mountpoint, name: name }
  })
}

// A tailnet machine on 128×92, as a folder on the dock is drawn: a screen
// card in the accent on a stand, the machine's OS glyph cut into it in the
// background colour. pal as for folderArt, plus glyphFont (a Nerd Font).
function deviceArt(glyph, pal) {
  var r = pal.radius
  return svgArt(svgEl("rect", { x: 6.5, y: 0.5, width: 115, height: 70, rx: r, fill: pal.accent })
    + svgEl("rect", { x: 56, y: 70.5, width: 16, height: 13, fill: pal.accent, "fill-opacity": ".6" })
    + svgEl("rect", { x: 36.5, y: 83.5, width: 55, height: 8, rx: Math.min(r, 4), fill: pal.accent })
    + "<text x=\"64\" y=\"55\" text-anchor=\"middle\" font-family=\"" + svgEsc(pal.glyphFont || "monospace")
    + "\" font-size=\"56\" fill=\"" + pal.background + "\">" + glyph + "</text>")
}

if (typeof module !== "undefined") module.exports = {
  iconOptics: iconOptics,
  trashCount: trashCount, trashArt: trashArt,
  driveArt: driveArt, parseDrives: parseDrives, DRIVE_ICON: DRIVE_ICON,
  deviceArt: deviceArt, TAILNET_FOLDS: TAILNET_FOLDS, tailnetFolded: tailnetFolded, parseTailnet: parseTailnet, currentPeer: currentPeer, osGlyph: osGlyph,
  contrast: contrast, over: over, readable: readable, parseCss: parseCss, fitPalette: fitPalette, fitSolidPalette: fitSolidPalette, dockIconPalette: dockIconPalette, blurIgnoreAlpha: blurIgnoreAlpha, dockBorder: dockBorder, dockDivider: dockDivider, workspacePill: workspacePill, hairline: hairline, stroke: stroke, isSettingsWindow: isSettingsWindow, settingsWindowRule: settingsWindowRule,
  omarchyDockModes: omarchyDockModes, OMARCHY_DOCK_CHOICES: OMARCHY_DOCK_CHOICES, omarchyDockMode: omarchyDockMode, omarchyDockBackgroundRestore: omarchyDockBackgroundRestore, omarchyPins: omarchyPins,
  parsePluginEnabled: parsePluginEnabled, hideDockOnSetup: hideDockOnSetup,
  omarchyDockState: omarchyDockState, omarchyDockPlan: omarchyDockPlan,
  MINIMIZED_WORKSPACE: MINIMIZED_WORKSPACE, MINIMIZED_THUMBS: MINIMIZED_THUMBS,
  MINIMIZED_THUMB_SIZE: MINIMIZED_THUMB_SIZE, ipcList: ipcList, clip: clip,
  minimizedGroup: minimizedGroup, isMinimizedWorkspace: isMinimizedWorkspace, minimizedOrigin: minimizedOrigin, minimizedOriginTags: minimizedOriginTags,
  minimizedTooltip: minimizedTooltip, minimizedCardSize: minimizedCardSize, liveMinimized: liveMinimized,
  minimizedMatch: minimizedMatch, awayWindows: awayWindows, pinReach: pinReach,
  pinMove: pinMove, trackPinMoves: trackPinMoves,
  isSpaceId: isSpaceId, canVisit: canVisit, liveWindows: liveWindows, folderList: folderList, editFolder: editFolder, validFolderPath: validFolderPath,
  pinFolderPath: pinFolderPath, hasBackground: hasBackground,
  SHELF: SHELF, normalizeConfig: normalizeConfig, motionDuration: motionDuration, parseLayouts: parseLayouts, layoutMark: layoutMark, layoutColor: layoutColor, pinTarget: pinTarget, placePin: placePin,
  workspacePath: workspacePath, rotateSlots: rotateSlots, workspaceGap: workspaceGap,
  SLOTS: SLOTS, spaceBlock: spaceBlock, spaceSlot: spaceSlot, parseMonitorBlocks: parseMonitorBlocks, monitorBlock: monitorBlock,
  spaceIds: spaceIds, buildSections: buildSections, shelfItems: shelfItems, pinnedCount: pinnedCount, nextWindow: nextWindow,
  windowIndicators: windowIndicators, windowChoices: windowChoices, menuSectionChecks: menuSectionChecks, updateAttention: updateAttention, windowUrgency: windowUrgency,
  monitorArea: monitorArea, coversEdge: coversEdge, availablePositions: availablePositions, dockPosition: dockPosition, outputAwake: outputAwake, scratchpadOpen: scratchpadOpen,
  outputPresent: outputPresent, monitorLocked: monitorLocked, previewOutputsAwake: previewOutputsAwake,
  fitSize: fitSize, previewCaptures: previewCaptures,
  parseListing: parseListing, sameFolderRows: sameFolderRows,
  droppedPaths: droppedPaths, folderView: folderView, listCommand: listCommand, SHOWN_MAX: SHOWN_MAX, iconNames: iconNames, fileKind: fileKind, kindColorName: kindColorName, parseThemeColors: parseThemeColors, kindArt: kindArt, folderArt: folderArt, placeGlyph: placeGlyph, thumbKind: thumbKind, previewLayout: previewLayout, agentWindows: agentWindows,
  parseAgentReport: parseAgentReport, agentScanArgs: agentScanArgs,
  pruneAgentReports: pruneAgentReports, agentOwners: agentOwners, mergeAgentScan: mergeAgentScan,
  liveAgentOwner: liveAgentOwner, liveAgentWindow: liveAgentWindow, t3ThreadUrl: t3ThreadUrl, groupThreadRows: groupThreadRows, t3ProjectMonogram: t3ProjectMonogram, t3ProjectColorName: t3ProjectColorName, t3ProjectColorHex: t3ProjectColorHex, t3ProjectIcon: t3ProjectIcon, parseT3Threads: parseT3Threads, emptyAgentScan: emptyAgentScan,
  acknowledgeAgents: acknowledgeAgents, herdrState: herdrState, isT3Code: isT3Code,
  fileLabel: fileLabel, fileUrl: fileUrl, previewCommand: previewCommand, lookKind: lookKind,
  parseAgentScan: parseAgentScan, t3ThreadState: t3ThreadState, agentInfo: agentInfo, agentSummary: agentSummary,
  itemsAgentState: itemsAgentState, itemsUrgent: itemsUrgent, agentSpinnerSvg: agentSpinnerSvg, chevronSvg: chevronSvg,
  corner: corner, dockRadius: dockRadius, innerRadius: innerRadius
}
