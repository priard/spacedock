.pragma library

// Widths measure length along the chosen edge, including on vertical docks.
// All dimensions are logical pixels. Only the original lists, the requested
// folds and the theme enter the solver. Never measure a live (possibly
// hidden, animating, or already compressed) delegate to decide if it fits.
var STACK_MAX = 3
function stackSize(size) { return Math.round(size * 0.82) }
function stackStep(small) { return Math.round(small * 0.42) }
// A fan is one wide slot. Its outer icons keep the same inset as the
// first and last icons of an open row, even when the dock is compressed.
function stackWidth(p, count) {
  var small = stackSize(p.size)
  return count ? 2 * p.inset + small + stackStep(small) * (Math.min(count, STACK_MAX) - 1) : 0
}

// The label needs padding on both sides only when it stands alone.
function sectionWidth(p, label, icons) {
  return p.gap + label + Math.max(p.gap, icons)
}

// Compact already puts slots side by side. Extra compact also trims each
// slot and the dock edges, leaving room below the icon for a running mark.
function spacing(density, sm, md) {
  // Two insets must fit a 4px mark, a 2px gap and a pixel at either edge.
  md = Math.max(4, md)
  if (density === "dense")
    return { compact: true, gap: Math.max(1, Math.round(sm / 4)),
             inset: Math.max(4, Math.round(md * 2 / 3)), dot: 3 }
  if (density === "compact")
    return { compact: true, gap: Math.max(1, Math.round(sm / 2)), inset: md, dot: 4 }
  return { compact: false, gap: sm, inset: md, dot: 4 }
}

function rowWidth(p, count, pins) {
  if (!count) return 0
  return count * p.slot + (count - 1) * p.iconGap + (pins > 0 && pins < count ? p.splitWidth : 0)
}

// A stack can still be closing when its contents or a neighbouring row
// change. Bound every intermediate frame using the full widths at the new
// size, including a split between pinned and running apps.
function animationFits(input, p) {
  if (p.level > 0) return false
  var width = p.width
  for (var g of input.sections.concat([input.shelf, input.tailnet, input.minimized])) {
    var r = p.rows[g.key]
    if (!r.folded || !r.count) continue
    var stack = g.key === "tailnet" ? p.slot : stackWidth(p, r.count)
    if (g.key === "shelf") stack = Math.max(stack, p.slot)
    width += Math.max(0, rowWidth(p, r.count, g.pins) - stack)
  }
  return width <= input.available
}

function metrics(input, p, size, tightness) {
  function space(n, min) { return n - Math.round(Math.max(0, n - min) * tightness) }
  p.size = size
  p.inset = space(input.md, Math.max(4, Math.ceil(size * 0.08)))
  p.slot = size + 2 * p.inset
  // Omarchy's dock places adjacent slots flush, leaving the inset on
  // each side of the icon for hover and running indicators.
  p.iconGap = input.compact ? 0 : space(input.md, 0)
  p.gap = space(input.sm, 2)
  // Round icons fill about 84% of their box. Window frames fill its full
  // width, but already have spare height on a vertical dock.
  p.cardPad = input.vertical ? 0 : space(Math.round(size * 0.08), 0)
  p.sectionGap = space(input.compact ? Math.min(input.sm, input.xs) : input.xs, 1)
  // The row already contributes one icon gap before the pin divider.
  // Centre the stroke in the combined space, including on wide-gap themes.
  p.splitWidth = Math.max(1, 2 * p.gap + 1 - p.iconGap)
  p.splitOffset = (p.splitWidth - 1 - p.iconGap) / 2
  p.font = Math.max(Math.round(12 * input.scale), Math.round(size * 0.36))
  p.moreWidth = p.slot
}

// Mirror the two DockRows in DockWindow, including the separators and their
// gaps. A folded group's count is the number reachable by opening the stack.
function measure(input, p) {
  var width = 2 * p.gap, slots = 0, sections = 0
  function add(w) {
    if (w <= 0) return
    width += w + (slots++ ? p.gap : 0)
  }
  function extras(n) {
    if (!n) return
    add(1)
    add(n * p.slot + (n - 1) * p.gap)
  }

  var shelf = p.rows.shelf, tailnet = p.rows.tailnet
  if (p.button) add(p.slot)
  if (p.button && shelf.count) add(1)
  if (shelf.count) add(shelf.folded ? Math.max(p.slot, stackWidth(p, shelf.count))
                                  : rowWidth(p, shelf.count))
  if (p.button || shelf.count) add(1)
  input.sections.forEach(function(s) {
    var r = p.rows[s.key]
    if (!r.visible) return
    // Leave room for bold, multi-digit labels even at the icon floor.
    r.label = Math.max(Math.round(p.size * 0.45), Math.ceil(p.font * s.digits)) + p.gap
    var icons = r.folded ? stackWidth(p, r.count) : rowWidth(p, r.count, s.pins)
    sections += (sections ? p.sectionGap : 0) + sectionWidth(p, r.label, icons)
  })
  add(sections)
  extras(p.folders)
  if (tailnet.count) {
    add(1)
    add(tailnet.folded ? p.slot : rowWidth(p, tailnet.count))
  }
  extras(p.drives)
  var minimized = p.rows.minimized
  if (minimized.count) {
    add(1)
    add(2 * p.cardPad + (minimized.folded ? stackWidth(p, minimized.count) : rowWidth(p, minimized.count)))
  }
  if (p.trash) { add(1); add(p.slot) }
  if (p.overflow) add(p.moreWidth)
  p.width = width
  return width
}

function plan(input, prev) {
  var room = Math.max(0, input.available)
  var p = { rows: {}, button: input.button, folders: input.folders, drives: input.drives,
            trash: input.trash, overflow: false, level: 0 }
  var groups = input.sections.concat([input.shelf, input.tailnet, input.minimized])
  groups.forEach(function(g) {
    p.rows[g.key] = { count: g.count, folded: g.folded, visible: true }
  })
  // On the way back out require a little headroom. Rebuild every candidate
  // from current data: reusing an old cut could hide a new active workspace.
  var margin = Math.round(8 * input.scale)
  function fits(level) {
    p.level = level
    return measure(input, p) <= room - (prev && level < prev.level ? margin : 0)
  }
  function done() {
    p.ids = input.sections.filter(function(s) { return p.rows[s.key].visible }).map(function(s) { return s.key })
    return p
  }

  // First close up the spaces. Keep the vertical room for the running dots.
  var steps = Math.max(1, input.md, input.xs, input.sm)
  for (var i = 0; i <= steps; i++) {
    metrics(input, p, input.size, i / steps)
    if (fits(i / steps)) return done()
  }

  // Previously visited rows can fold again under pressure, in visit order.
  // Never trade the row being opened or the active one for an idle stack.
  var folds = groups.filter(function(g) {
    return !g.active && g.key !== input.hot && !g.folded && g.foldable !== false && g.count > (g.extra ? 1 : 0)
  }).sort(function(a, b) {
    return a.visit - b.visit || Number(!!a.running) - Number(!!b.running) || b.count - a.count
  })
  for (var j = 0; j < folds.length; j++) {
    p.rows[folds[j].key].folded = true
    if (fits(1 + (j + 1) / groups.length)) return done()
  }

  var floor = Math.min(input.size, Math.round(24 * input.scale))
  for (var size = input.size - 1; size >= floor; size--) {
    metrics(input, p, size, 1)
    if (fits(2 + (input.size - size) / (input.size - floor))) return done()
  }
  // An item disappearing must never *introduce* overflow through hysteresis.
  if (p.width <= room && !(prev && prev.overflow)) return done()
  overflow(input, p, room, prev && prev.overflow ? prev : null, margin)
  return done()
}

// Start with » and buy back the workspace numbers before spending room on
// icons. Keep prefixes, so positions, pin insertion indices and split lines
// agree with the source model. Search long rows without visiting every icon.
function overflow(input, p, room, prev, margin) {
  p.overflow = true
  // Keep the counts used for this cut. Metadata-only updates must not reset
  // the scroll position of a long overflow list.
  p.source = input
  p.level = 4
  p.button = p.trash = false
  p.folders = p.drives = 0
  p.gap = Math.min(p.gap, Math.floor(room / 4))
  p.moreWidth = Math.min(p.slot, room - p.gap * 2)
  Object.keys(p.rows).forEach(function(k) {
    p.rows[k].count = 0
    p.rows[k].visible = false
  })
  // Apply the same hysteresis at individual cut points. A new priority
  // starts fresh, so a hidden workspace can come to the front immediately.
  p.priority = input.hot + "/" + input.sections.filter(function(s) { return s.active }).map(function(s) { return s.key }).join()
  if (prev && p.priority !== prev.priority) prev = null
  function fitsCut(before, after) {
    return measure(input, p) <= room - (prev && after > before ? margin : 0)
  }
  function tryFlag(obj, key, before) {
    obj[key] = true
    if (!fitsCut(before, true)) obj[key] = false
  }
  function fill(obj, key, max, before) {
    var lo = obj[key], hi = max
    while (lo < hi) {
      var mid = Math.ceil((lo + hi) / 2)
      obj[key] = mid
      if (fitsCut(before, mid)) lo = mid
      else hi = mid - 1
    }
    obj[key] = lo
  }
  function priority(g) {
    return g.key === input.hot ? 4 : g.active ? 3 : g.visit >= 0 ? 2 : g.running ? 1 : 0
  }
  var sections = input.sections.slice().sort(function(a, b) { return priority(b) - priority(a) })
  sections.forEach(function(s) {
    var before = prev && prev.rows[s.key]
    tryFlag(p.rows[s.key], "visible", before && before.visible)
  })
  var groups = sections.concat([input.shelf, input.tailnet, input.minimized]).sort(function(a, b) { return priority(b) - priority(a) })
  function keep(g, first) {
    var r = p.rows[g.key]
    if (!g.count || (!g.extra && !r.visible)) return
    var before = prev && prev.rows[g.key]
    if (r.folded) {
      r.count = g.count
      if (!fitsCut(before && before.count, r.count)) r.count = 0
    } else fill(r, "count", first ? 1 : g.count, before && before.count)
  }
  var primary = groups.filter(function(g) { return priority(g) >= 3 })
  primary.forEach(function(g) { keep(g, true) })
  primary.forEach(function(g) { keep(g, false) })
  if (input.button) tryFlag(p, "button", prev && prev.button)
  if (input.trash) tryFlag(p, "trash", prev && prev.trash)
  // An idle stack keeps its place after Trash. On hover it gets the same
  // first pass as the active workspace, even if only one card fits.
  if (priority(input.minimized) < 3) keep(input.minimized, false)
  groups.forEach(function(g) { if (g !== input.minimized && priority(g) < 3) keep(g, false) })
  fill(p, "folders", input.folders, prev && prev.folders)
  fill(p, "drives", input.drives, prev && prev.drives)
  measure(input, p)
}

// The overflow list is built only while open. A hidden number is itself
// actionable, even when the workspace has no apps.
function hidden(input, p) {
  var out = []
  function rest(kind, key, from, count) {
    for (var i = from; i < count; i++) out.push({ kind: kind, key: key, index: i })
  }
  if (input.button && !p.button) out.push({ kind: "button" })
  rest("app", "shelf", p.rows.shelf.count, input.shelf.count)
  input.sections.forEach(function(s) {
    var r = p.rows[s.key]
    if (!r || !r.visible) out.push({ kind: "workspace", key: s.key })
    rest("app", s.key, r ? r.count : 0, s.count)
  })
  rest("folder", "", p.folders, input.folders)
  rest("device", "tailnet", p.rows.tailnet.count, input.tailnet.count)
  rest("drive", "", p.drives, input.drives)
  rest("minimized", "minimized", p.rows.minimized.count, input.minimized.count)
  if (input.trash && !p.trash) out.push({ kind: "trash" })
  return out
}

if (typeof module !== "undefined") module.exports = {
  spacing: spacing, plan: plan, hidden: hidden, rowWidth: rowWidth, stackWidth: stackWidth, sectionWidth: sectionWidth,
  animationFits: animationFits
}
