import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"

// Model.js is a QML library; drop its pragma and load it as CommonJS.
const src = readFileSync(new URL("../Model.js", import.meta.url), "utf8").replace(".pragma library", "")
const module = { exports: {} }
new Function("module", src)(module)
const M = module.exports

const win = (key, ws, extra = {}) => ({ key, ws, address: key + ws, focused: false, ...extra })

test("normalizeConfig keeps one pin per app, validates switches, folders and defaults", () => {
  const c = M.normalizeConfig({ pins: { shelf: ["zen", "zen", 3], "3": ["zen", "mail"], "0": ["x"], bad: ["y"] } })
  assert.deepEqual(c.pins, { shelf: ["zen"], "3": ["mail"] })
  assert.equal(c.shelf, true)
  assert.equal(c.collapse, true)
  assert.equal(c.defaultSpaces, true)
  assert.equal(M.normalizeConfig({ defaultSpaces: false }).defaultSpaces, false)
  assert.equal(c.shelfCollapse, true)
  assert.equal(M.normalizeConfig({ shelfCollapse: false }).shelfCollapse, false)
  assert.equal(c.collapseSingle, false)
  assert.equal(c.dragFollow, false)
  assert.equal(M.normalizeConfig({ dragFollow: true }).dragFollow, true)
  assert.equal(M.normalizeConfig({ collapseSingle: true }).collapseSingle, true)
  assert.equal(c.folders[0].path, "~/Downloads")
  assert.equal(c.agentStatus, true)
  assert.equal(M.normalizeConfig({ agentIcons: false }).agentIcons, false)
  assert.equal(c.trash, true)
  assert.equal(c.trashCount, false)
  assert.equal(c.drives, true)
  assert.deepEqual(c.driveFolder, { sort: "added", view: "auto", display: "folder" })
  assert.equal(c.layoutIcons, false)

  const custom = M.normalizeConfig({ shelf: false, collapse: false, layoutIcons: true,
    trash: false, trashCount: true, tailnetFold: "folded", drives: false,
    driveFolder: { sort: "name", view: "bad" },
    folders: [{ path: "~/omazen/" }, { name: "no path" }, { path: "~/Videos", icon: "../x" }] })
  assert.equal(custom.shelf, false)
  assert.equal(custom.collapse, false)
  assert.equal(custom.layoutIcons, true)
  assert.equal(custom.trash, false)
  assert.equal(custom.trashCount, true)
  assert.equal(custom.tailnetFold, "folded")
  assert.deepEqual(custom.driveFolder, { sort: "name", view: "auto", display: "folder" })
  assert.equal(M.normalizeConfig({ trashCount: "true" }).trashCount, false)
  assert.deepEqual(custom.folders, [
    { path: "~/omazen/", name: "omazen", icon: "folder", sort: "added", view: "auto", display: "folder" },
    { path: "~/Videos", name: "Videos", icon: "folder", sort: "added", view: "auto", display: "folder" }
  ])
  const paths = ["/", "~/Downloads", "~", "/A + B", "..", "-rf", "ftp://files", "~alex", "/foo\0", "/x\ny"]
  assert.deepEqual(M.normalizeConfig({ folders: paths.map(path => ({ path })) }).folders.map(f => f.path), paths.slice(0, 4))
})

test("folder pins use exact local paths and ignore shortcuts already on the dock", () => {
  const dirs = M.normalizeConfig({ folders: [{path:"~/Downloads/"}, {path:"/a//./b"}] }).folders
  const pin = paths => M.pinFolderPath(paths, dirs, "/home/user")
  for (const input of [null, [], ["/"], ["/home/user/Downloads"], ["/a/b/"], ["/a", "/b"],
    ["/abc\n"], ["../abc"], ["~/docs"], ["/a/../b"]]) assert.equal(pin(input), "")
  assert.equal(pin(M.droppedPaths(["file:///Pr%C3%B3ba%20%20/"])), "/Próba  ")
})

test("the dock starts compact and borderless, and choosing no background disables the border", () => {
  for (const density of [undefined, false, "small", "compact"])
    assert.equal(M.normalizeConfig({density}).density, "compact")
  assert.equal(M.normalizeConfig({density:"relaxed"}).density, "relaxed")
  assert.equal(M.normalizeConfig({density:"dense"}).density, "dense")
  const none = M.normalizeConfig({background:"none", density:"compact", opacity:78, blur:true})
  assert.equal(none.density, "compact")
  assert.equal(none.opacity, 78)
  assert.ok(none.blur && !none.border && !M.hasBackground(none))
  assert.equal(M.normalizeConfig({background:"none", border:true}).border, false)
  assert.equal(M.normalizeConfig({background:"theme", border:false}).border, false)
  assert.equal(M.normalizeConfig({background:"theme"}).border, false)
  assert.equal(M.normalizeConfig({background:"theme", border:true}).border, true)
  assert.ok(!M.hasBackground(M.normalizeConfig({opacity:0})))
  assert.ok(M.hasBackground(M.normalizeConfig({})))
})

test("parseLayouts reads each workspace's mode and skips the rest", () => {
  assert.deepEqual(M.parseLayouts("1 dwindle\n3 scrolling\n4 floating\nx dwindle\n5 \n6 monocle\n"),
    { "1": "dwindle", "3": "scrolling", "4": "floating" })
  assert.deepEqual(M.parseLayouts(""), {})
  assert.match(M.layoutMark("scrolling", "#fff"), /<circle /)
  assert.match(M.layoutMark("floating", "#fff"), /<path d="M12 1.6L23 21.4H1Z"/)
  assert.match(M.layoutMark(undefined, "#f00"), /<rect .*fill="#f00" stroke="#f00"/)
})

test("layoutColor takes the layout's theme colour and keeps it readable", () => {
  const colors = { blue: "#009eda", green: "#4bb249", magenta: "#0a0a0a" }
  const dark = { r: 0.2, g: 0.17, b: 0.12 }
  assert.equal(M.layoutColor("dwindle", colors, dark), "#009eda")
  assert.equal(M.layoutColor("scrolling", colors, dark), "#4bb249")
  // Too dark to read on the dock: lifted until it does.
  const floating = M.layoutColor("floating", colors, dark)
  assert.notEqual(floating, "#0a0a0a")
  assert.ok(M.contrast(M.parseCss(floating), dark) >= 3)
  assert.equal(M.layoutColor("dwindle", {}, dark), "")
})

test("placePin moves, inserts and unpins apps", () => {
  const pins = { shelf: ["zen", "folio"], "3": ["mail"] }
  assert.deepEqual(M.placePin(pins, "zen", "3"), { shelf: ["folio"], "3": ["mail", "zen"] })
  assert.deepEqual(M.placePin(pins, "mail", ""), { shelf: ["zen", "folio"] })
  assert.equal(M.pinTarget(pins, "mail"), "3")
  assert.equal(M.pinTarget(pins, "nope"), "")
  const ordered = { shelf: ["a", "b", "c"], "2": ["x"] }
  assert.deepEqual(M.placePin(ordered, "x", "shelf", 1).shelf, ["a", "x", "b", "c"])
  assert.deepEqual(M.placePin(ordered, "a", "shelf", 2).shelf, ["b", "a", "c"])
  assert.deepEqual(M.placePin(ordered, "c", "shelf", 0).shelf, ["c", "a", "b"])
  assert.deepEqual(M.placePin(ordered, "a", "shelf", -1).shelf, ["b", "c", "a"])
  assert.deepEqual(M.placePin(ordered, "n", "3", 0)["3"], ["n"])
})

test("sections: pinned and running workspaces plus the active one, in order", () => {
  const pins = { shelf: ["zen"], "9": ["spotify"], "3": ["mail", "chat"] }
  const windows = [win("zen", 1), win("foot", 1), win("chat", 3), win("foot", 4)]
  const s = M.buildSections(pins, windows, 2)
  assert.deepEqual(s.map(x => x.id), [1, 2, 3, 4, 9])
  assert.equal(s[1].active, true)
  assert.equal(s[1].items.length, 0)
  const three = s[2]
  assert.deepEqual(three.items.map(i => [i.key, i.pinned, i.windows.length]), [["mail", true, 0], ["chat", true, 1]])
  assert.equal(three.running, true)
  assert.equal(s[4].running, false)
  // Omarchy's default workspaces show even when empty.
  assert.deepEqual(M.buildSections(pins, windows, 2, 5).map(x => x.id), [1, 2, 3, 4, 5, 9])
  // The shelf's app shows in the section where its window is, unpinned.
  assert.deepEqual(s[0].items.map(i => [i.key, i.pinned]), [["zen", false], ["foot", false]])
})

test("sections: each monitor shows its own Omarchy block of ten", () => {
  const blocks = M.parseMonitorBlocks("0\t\teDP-1\n1\teDP-1\tApple Panel 45c\n2\tDP-3\tDell U2720Q\nbroken\n")
  assert.deepEqual(blocks, { "eDP-1": 1, "DP-3": 2 })
  assert.equal(M.monitorBlock(blocks, "eDP-1", 3), 1)
  // Before Omarchy writes the file, the shown workspace names the block.
  assert.equal(M.monitorBlock({}, "HDMI-A-1", 13), 1)
  assert.equal(M.monitorBlock({}, "HDMI-A-1", -1), 0)
  assert.deepEqual([1, 10, 11, 13, 20, 21].map(M.spaceSlot), [1, 10, 1, 3, 10, 1])
  assert.deepEqual([1, 10, 11, 20, 21].map(M.spaceBlock), [0, 0, 1, 1, 2])

  const pins = { shelf: ["zen"], "2": ["mail"], "14": ["chat"], "23": ["notes"] }
  const windows = [
    Object.assign(win("zen", 12), { output: "eDP-1" }),
    Object.assign(win("foot", 13), { output: "eDP-1" }),
    Object.assign(win("mail", 21), { output: "DP-3" }),
    // A workspace of an unplugged monitor, visiting this one.
    Object.assign(win("chat", 35), { output: "eDP-1" })
  ]
  const laptop = M.buildSections(pins, windows, 13, 5, { block: 1, monitor: "eDP-1" })
  assert.deepEqual(laptop.map(x => x.id), [11, 12, 13, 14, 15, 35])
  assert.equal(laptop[2].active, true)
  const desk = M.buildSections(pins, windows, 21, 5, { block: 2, monitor: "DP-3" })
  assert.deepEqual(desk.map(x => x.id), [21, 22, 23, 24, 25])
  assert.equal(desk[0].active, true)
})

test("Omarchy's dock pins become the shelf in their order, once each", () => {
  assert.deepEqual(M.omarchyPins("folio\ngoogle-chrome.desktop\n\n foot \nfolio\nX\nbad id\n../x\n"),
    ["folio", "google-chrome", "foot", "X"])
  assert.deepEqual(M.omarchyPins(""), [])
  assert.deepEqual(M.omarchyPins(undefined), [])
})

test("shelf items know their windows on every workspace", () => {
  const items = M.shelfItems({ shelf: ["zen"] }, [win("zen", 1), win("zen", 4)])
  assert.deepEqual(items[0].windows.map(w => w.ws), [1, 4])
})

test("nextWindow cycles from the focused window", () => {
  const list = [win("a", 1), win("a", 1, { focused: true, address: "f" }), win("a", 1, { address: "z" })]
  assert.equal(M.nextWindow(list).address, "z")
  assert.equal(M.nextWindow([list[0]]).address, "a1")
  assert.equal(M.nextWindow([]), null)
})

test("the focus bar follows window order and shares the last solid dot on overflow", () => {
  const marks = (count, focus, minimized = false) => M.windowIndicators(
    Array.from({ length: count }, (_, i) => win("a", 1, { focused: i === focus })), minimized)
  assert.deepEqual(marks(0, -1), { count: 0, barIndex: -1, hollowIndex: -1 })
  assert.deepEqual(marks(0, -1, true), { count: 1, barIndex: -1, hollowIndex: 0 })
  assert.deepEqual(marks(2, -1), { count: 2, barIndex: -1, hollowIndex: -1 })
  for (const i of [0, 1, 2])
    assert.deepEqual(marks(3, i), { count: 3, barIndex: i, hollowIndex: -1 })
  assert.deepEqual(marks(5, 4), { count: 3, barIndex: 2, hollowIndex: -1 })
  assert.deepEqual(marks(5, 4, true), { count: 3, barIndex: 1, hollowIndex: 2 })
})

test("monitorArea is logical and follows rotation", () => {
  assert.deepEqual(M.monitorArea({ x: 0, y: 0, width: 7680, height: 2160, scale: 1.5, transform: 0 }),
    { x: 0, y: 0, width: 5120, height: 1440 })
  assert.deepEqual(M.monitorArea({ x: 10, y: 0, width: 1920, height: 1080, scale: 1, transform: 1 }),
    { x: 10, y: 0, width: 1080, height: 1920 })
})

test("previewLayout scales windows into the box, latest focus on top", () => {
  const area = { x: 100, y: 0, width: 1000, height: 500 }
  const out = M.previewLayout([
    { address: "a", at: [100, 0], size: [500, 500], focusHistory: 1 },
    { address: "b", at: [600, 250], size: [500, 250], focusHistory: 0 },
    { address: "c", at: null, size: [1, 1] }
  ], area, 200, 100)
  assert.deepEqual(out, [
    { address: "a", x: 0, y: 0, width: 100, height: 100, z: -1 },
    { address: "b", x: 100, y: 50, width: 100, height: 50, z: -0 }
  ])
  const inset = M.previewLayout([{ address: "a", at: [100, 0], size: [500, 500], focusHistory: 0 }], area, 200, 100, 3)
  assert.deepEqual(inset[0], { address: "a", x: 3, y: 3, width: 94, height: 94, z: -0 })
})

test("agents land on the nearest window up their process tree", () => {
  const windows = [{ address: "term", pid: 50 }, { address: "outer", pid: 10 }]
  const agents = {
    s1: { state: "working", pids: [70, 60, 50, 10] },
    s2: { state: "waiting", pids: [80, 50] },
    s3: { state: "done", pids: [90, 10] },
    s4: { state: "working", pids: [99] }
  }
  const byWindow = M.agentWindows(agents, M.agentOwners(windows))
  assert.deepEqual(byWindow, { term: "waiting", outer: "done" })
  const info = M.agentInfo(null, windows, byWindow)
  assert.equal(M.agentSummary(windows, info).state, "waiting")
  assert.equal(M.agentSummary([], info).state, "")
})

test("shared window PIDs never guess a process, herdr pane or hook owner", () => {
  const outer = { address: "outer", pid: 10 }
  const a = { address: "a", pid: 20, focused: true }
  const b = { address: "b", pid: 20 }
  const inner = { address: "inner", pid: 30 }
  const windows = [outer, a, b, inner]
  const shared = { state: "done", pids: [70, 20, 10] }
  const nested = { state: "done", pids: [80, 30, 20, 10] }
  const agents = { shared, nested, outer: { state: "done", pids: [10] } }
  const scan = M.parseAgentScan(JSON.stringify({
    procs: { 20: "claude" }, herdr: { 20: "default" },
    sessions: { default: [{ agent: "codex", agent_status: "blocked", pane_id: "w1:p1" }] }
  }))
  for (const list of [windows, windows.toReversed()]) {
    assert.deepEqual(M.agentScanArgs(M.agentOwners(list), true, true), ["10", "30", "--skip", "20"])
    assert.deepEqual(M.agentWindows(agents, M.agentOwners(list)), { inner: "done", outer: "done" })
    assert.deepEqual(M.agentInfo(scan, list, {}), {})
    assert.equal(M.acknowledgeAgents(agents, list, "a"), agents)
    const remaining = M.acknowledgeAgents(agents, list, "outer")
    assert.equal(Object.getPrototypeOf(remaining), null)
    assert.deepEqual({ ...remaining }, { shared, nested })
  }
  assert.deepEqual(M.agentWindows({ shared }, M.agentOwners([outer, b])), { b: "done" })
  assert.equal(M.agentInfo(scan, [outer, b], {}).b.rows[0].address, "b")
})

test("a scratchpad window still blocks ambiguous scans, hooks and stale menu rows", () => {
  const qml = readFileSync(new URL("../Spacedock.qml", import.meta.url), "utf8")
  const mapped = new Function("root", "Hyprland", "Model", qml.match(/property var mappedWindows: \{([\s\S]*?)\n  \}/)[1])
  const visible = new Function("root", "return " + qml.match(/property var windows: (.*)/)[1])
  const window = (address, pid, id) => ({
    address, lastIpcObject: { pid }, workspace: { id }, wayland: { appId: "kitty" }
  })
  const a = window("a", 20, 1), b = window("b", 20, 2), outer = window("c", 30, 2)
  const agents = { shared: { state: "done", pids: [70, 20, 30] } }
  const scan = M.parseAgentScan(JSON.stringify({
    procs: { 20: "claude" }, herdr: { 20: "work" },
    sessions: { work: [{ agent: "pi", agent_status: "blocked", pane_id: "w1:p1" }] }
  }))
  for (const ws of [2, -99, -98]) {
    b.workspace.id = ws
    if (ws === -98) b.wayland = null
    for (const values of [[a, b, outer], [outer, b, a]]) {
      a.wayland.activated = !a.wayland.activated
      const windows = mapped({ windowKey: id => id }, { toplevels: { values } }, M)
      assert.equal(visible({ mappedWindows: windows }).length, ws > 0 ? 3 : 2)
      assert.deepEqual(M.agentScanArgs(M.agentOwners(windows), true, true), ["30", "--skip", "20"])
      assert.deepEqual(M.agentWindows(agents, M.agentOwners(windows)), {})
      assert.deepEqual(M.agentInfo(scan, windows, {}), {})
      assert.equal(M.acknowledgeAgents(agents, windows, "0xa"), agents)
    }
  }
})

test("agent scans respect settings and leave T3 Code to its own threads", () => {
  const t = { address: "t", pid: 31, key: "com.t3tools.T3Code" }
  const u = { address: "u", pid: 31, key: "t3code" }
  const a = { address: "a", pid: 20 }
  assert.deepEqual(M.agentScanArgs(M.agentOwners([t, u]), true, true), [])
  assert.deepEqual(M.agentScanArgs(M.agentOwners([a, t]), false, false), [])
  assert.deepEqual(M.agentScanArgs(M.agentOwners([a, t]), true, false), ["--status-only", "20", "--skip", "31"])
  assert.deepEqual(M.agentScanArgs(M.agentOwners([t, a]), false, true), ["--icons-only", "20", "--skip", "31"])
  const scan = { procs: { 31: "codex" }, herdr: { 31: "other" },
    sessions: { other: [{ agent: "claude", agent_status: "blocked" }] },
    t3: [{ title: "Work", run: "running" }] }
  const info = M.agentInfo(scan, [t, u], {})
  assert.equal(info.t.agent, "")
  assert.equal(info.u.state, "working")
  assert.equal(M.agentSummary([t, u], info).count, 1)
})

test("only known T3 Code ids receive thread data, including totals outside the menu", () => {
  const app = { address: "t", pid: 31, key: "com.t3tools.T3Code" }
  const web = { address: "w", pid: 32, key: "chrome-t3code.example__home" }
  const windows = [app, web]
  for (const id of ["T3Code", "com.t3tools.T3Code", "t3code.desktop"]) assert.ok(M.isT3Code(id))
  for (const id of [web.key, "not-t3code", "t3code.dev", "com.t3tools.T3Code.other"])
    assert.equal(M.isT3Code(id), false)
  assert.deepEqual(M.agentScanArgs(M.agentOwners(windows), true, true), ["32", "--skip", "31"])
  assert.deepEqual(M.agentWindows({ hook: { state: "working", pids: [31, 32] } }, M.agentOwners(windows)), {})
  const t3 = Array.from({ length: 12 }, (_, i) => ({ title: "Work " + i, run: "running" }))
  t3[0].strongest = 3
  t3[0].workingCount = 15
  const info = M.agentInfo(M.parseAgentScan(JSON.stringify({ t3 })), windows, {})
  assert.equal(info.w, undefined)
  assert.equal(info.t.state, "waiting")
  assert.equal(info.t.count, 15)
  assert.equal(info.t.rows.length, 8)
  assert.ok(info.t.rows.every(row => row.address === "t" && row.state === "working"))
})

test("grouped terminals open the herdr menu belonging to the strongest badge", () => {
  const a = { address: "a", pid: 10 }, b = { address: "b", pid: 20 }
  const info = M.agentInfo({
    procs: {}, herdr: { 10: "one", 20: "two" },
    sessions: {
      one: [{ agent: "claude", agent_status: "working", pane_id: "w1:p1" }],
      two: [{ agent: "pi", agent_status: "blocked", pane_id: "w2:p1" }]
    }
  }, [a, b], {})
  for (const list of [[a, b], [b, a]]) {
    const result = M.agentSummary(list, info)
    assert.equal(result.agent, "pi")
    assert.equal(result.state, "waiting")
    assert.deepEqual(result.rows, [{ agent: "pi", text: "pi", state: "waiting", session: "two", pane: "w2:p1", address: "b" }])
  }
})

test("herdrState and t3ThreadState map agent states to dock badges", () => {
  assert.equal(M.herdrState("working"), "working")
  assert.equal(M.herdrState("blocked"), "waiting")
  assert.equal(M.herdrState("done"), "done")
  assert.equal(M.herdrState("idle"), "")
  const t = (o) => M.t3ThreadState({ run: "completed", pending: 0, completedAt: "2026-12-11T10:00:00Z", lastVisitedAt: "2026-12-11T09:00:00Z", settledAt: null, ...o })
  assert.equal(t({ run: "running" }), "working")
  assert.equal(t({ run: "running", pending: 1 }), "waiting")
  assert.equal(t({}), "done")
  assert.equal(t({ lastVisitedAt: "2026-12-11T10:00:01Z" }), "")
  assert.equal(t({ settledAt: "2026-12-11T10:05:00Z" }), "")
  assert.equal(t({ run: "failed" }), "waiting")
  assert.equal(t({ run: "interrupted" }), "")
  assert.equal(t({ run: null, completedAt: null }), "")
})

test("pending T3 decisions outrank unread failures at the eight-row menu limit", () => {
  const app = { address: "t", pid: 31, key: "t3code" }
  const t3 = Array.from({ length: 10 }, (_, id) => ({ id, run: "failed", completedAt: "2026" }))
  t3.push({ id: 10, pending: 1 }, { id: 11, run: "waiting" })
  const info = M.agentInfo({ t3 }, [app], {}).t
  assert.equal(info.state, "waiting")
  assert.deepEqual(info.rows.map(row => row.id), [10, 11, 0, 1, 2, 3, 4, 5])
})

test("agentInfo joins hooks, processes, herdr and T3 Code per window", () => {
  const windows = [
    { address: "a", pid: 10, key: "Alacritty" },
    { address: "h", pid: 20, key: "Alacritty" },
    { address: "t", pid: 30, key: "com.t3tools.T3Code" },
    { address: "x", pid: 40, key: "firefox" }]
  const scan = M.parseAgentScan(JSON.stringify({
    procs: { 10: "codex", 30: "claude", 40: "claude" },
    herdr: { 20: "default" },
    sessions: { default: [
      { agent: "claude", agent_status: "idle", title: "Fix the bar", pane_id: "w1:p1" },
      { agent: "antigravity-cli", agent_status: "blocked", title: "site", pane_id: "w2:p1" }] },
    t3: [
      { id: "1", title: "Ship it", run: "running", pending: 0 },
      { id: "2", title: "Ask", run: "running", pending: 1 },
      { id: "3", title: "Old", run: "completed", completedAt: "b", lastVisitedAt: "c" }]
  }))
  const info = M.agentInfo(scan, windows, { a: "working" })
  assert.deepEqual(info.a, { agent: "codex", state: "working", count: 0, rows: [] })
  assert.equal(info.h.agent, "agy")
  assert.equal(info.h.state, "waiting")
  assert.deepEqual(info.h.rows.map(r => [r.text, r.state, r.pane]), [["Fix the bar", "", "w1:p1"], ["site", "waiting", "w2:p1"]])
  assert.equal(info.t.state, "waiting")
  assert.equal(info.t.agent, "")
  assert.equal(info.t.count, 1)
  assert.deepEqual(info.t.rows.map(r => r.state), ["working", "waiting", ""])
  assert.equal(info.x.agent, "claude")
  assert.equal(info.h.rows[0].address, "h")
  const both = M.agentSummary([windows[0], windows[1]], info)
  assert.deepEqual([both.agent, both.state, both.rows.length], ["agy", "waiting", 2])
  assert.deepEqual(M.agentSummary([windows[3]], {}), { agent: "", state: "", count: 0, rows: [] })
  assert.equal(M.parseAgentScan("nope"), null)
  assert.deepEqual(M.agentInfo(null, windows, {}), {})
})

test("parseAgentReport validates what the hook sends", () => {
  assert.deepEqual(M.parseAgentReport("abc-1", "working", "70,60,x,1"), { session: "abc-1", state: "working", pids: [70, 60] })
  assert.deepEqual(M.parseAgentReport("abc", "end", ""), { session: "abc", state: "end", pids: [] })
  assert.equal(M.parseAgentReport("a b", "working", "5"), null)
  assert.equal(M.parseAgentReport("abc", "dance", "5"), null)
  assert.equal(M.parseAgentReport("abc", "done", ""), null)
  assert.equal(M.parseAgentReport("abc", "done", "Infinity"), null)
  assert.equal(M.parseAgentReport("abc", "done", "42,".repeat(256)), null)
})

test("late hook checks remove only their own unchanged reports, including special keys", () => {
  const checked = Object.create(null)
  checked.__proto__ = { state: "working", pids: [81, 10] }
  checked.constructor = { state: "working", pids: [83, 10] }
  checked.gone = { state: "waiting", pids: [84, 20] }
  checked.alive = { state: "done", pids: [85, 30] }
  const current = Object.assign(Object.create(null), checked)
  current.new = { state: "working", pids: [82, 10] }
  current.constructor = { ...checked.constructor }
  current.__proto__ = { state: "waiting", pids: [86, 10] }
  const kept = M.pruneAgentReports(current, checked, "85\n")
  assert.equal(Object.getPrototypeOf(kept), null)
  assert.deepEqual(Object.keys(kept).sort(), ["__proto__", "alive", "constructor", "new"])
  const windows = [{ pid: 10, address: "outer" }, { pid: 30, address: "other" }]
  assert.deepEqual(M.agentWindows(kept, M.agentOwners(windows)), { outer: "waiting", other: "done" })
  assert.equal(M.acknowledgeAgents(kept, windows, "other").__proto__, current.__proto__)
  assert.deepEqual(M.agentWindows(Object.create({ inherited: checked.alive }), M.agentOwners(windows)), {})
})

test("unrelated PID churn preserves valid results but nested boundaries and owner changes invalidate them", () => {
  const a = { address: "a", pid: 10, key: "kitty", ws: 1, toplevel: {} }
  const b = { address: "b", pid: 20, key: "foot", ws: 2, toplevel: {} }
  const hidden = { pid: 30 }
  const before = M.agentOwners([a, b, hidden, { pid: 40 }])
  const scan = M.parseAgentScan(JSON.stringify({
    procs: { 10: "pi", 20: "claude" },
    trees: { 10: { children: [11, 12], boundaries: [30] }, 20: { children: [21], boundaries: [] } }
  }))
  const current = M.agentOwners([{ ...a, ws: 2 }, b, hidden, { pid: 50 }])
  const saved = M.mergeAgentScan(M.emptyAgentScan(), scan, before, current)
  assert.deepEqual(saved.procs, scan.procs)
  assert.equal(M.mergeAgentScan(saved, null, null, current), saved)
  for (const windows of [
    [a, b], [a, b, hidden, { pid: 12 }], [a, b, hidden, { pid: 10 }], [b, hidden],
    [{ ...a, toplevel: {} }, b, hidden], [{ ...a, address: "z" }, b, hidden],
    [{ ...a, key: "other" }, b, hidden], [{ ...a, pid: 60 }, b, hidden]
  ]) {
    const changed = M.agentOwners(windows)
    assert.deepEqual(M.mergeAgentScan(M.emptyAgentScan(), scan, before, changed).procs, { 20: "claude" })
    assert.deepEqual(M.mergeAgentScan(saved, null, null, changed).procs, { 20: "claude" })
  }
})

test("rotating windows and sessions retain only live data and distinguish an empty response", () => {
  const w = { address: "a", pid: 10, key: "foot", ws: 1, toplevel: {} }
  const owners = M.agentOwners([w])
  const panes = Array.from({ length: 8 }, (_, i) => ({ agent: "pi", pane_id: "p" + i }))
  panes.push({ agent: "cursor", agent_status: "blocked", pane_id: "p8" })
  const scan = (sessions, name = "__proto__") => M.parseAgentScan(JSON.stringify({
    herdr: { 10: name }, sessions, trees: { 10: { children: [11], boundaries: [] } }
  }))
  const full = scan({ ["__proto__"]: panes })
  const saved = M.mergeAgentScan(M.emptyAgentScan(), full, owners, owners)
  const skipped = M.mergeAgentScan(saved, M.parseAgentScan('{"deferred":[10]}'), owners, owners)
  const timedOut = M.mergeAgentScan(skipped, scan({}), owners, owners)
  for (const value of [saved, skipped, timedOut]) {
    assert.equal(Object.getPrototypeOf(value.sessions), null)
    const entry = M.agentInfo(value, [w], {}).a
    assert.equal(entry.rows.length, 8)
    assert.equal(entry.rows[0].pane, "p8")
    assert.equal(entry.rows[0].session, "__proto__")
    assert.equal(entry.agent, "cursor-agent")
  }
  for (const fresh of [scan({ ["__proto__"]: [] }), scan({}, "other"), M.parseAgentScan("{}")]) {
    const next = M.mergeAgentScan(saved, fresh, owners, owners)
    assert.deepEqual(M.agentInfo(next, [w], {}), {})
  }
})

test("agent actions stay with their handle, owner PID, app, workspace and row", () => {
  const w = { address: "a", pid: 10, key: "kitty", ws: 1, toplevel: {} }
  const pane = { session: "default", pane: "w1:p1", agent: "pi", address: "a" }
  const app = { ...w, key: "T3Code" }
  const thread = { id: "thread", address: "a" }
  const info = row => ({ a: { rows: [row] } })
  for (const [owner, row] of [[w, pane], [app, thread]]) {
    const moved = { ...owner, ws: 2 }
    assert.equal(M.liveAgentWindow(row, owner, 1, [moved], info(row)), null)
    assert.equal(M.liveAgentWindow(row, owner, -1, [moved], info(row)), moved)
    for (const patch of [{ toplevel: {} }, { address: "new" }, { pid: 20 }, { key: "other" }]) {
      assert.equal(M.liveAgentWindow(row, owner, 1, [{ ...owner, ...patch }], info(row)), null)
    }
    assert.equal(M.liveAgentWindow(row, owner, 1, [], info(row)), null)
    assert.equal(M.liveAgentWindow(row, owner, 1, [owner], {}), null)
    assert.equal(M.liveAgentWindow(row, owner, 1, [owner], info({ ...row, state: "done" })), owner)
  }
  assert.equal(M.liveAgentWindow(pane, w, 1, [w, { pid: 10 }], info(pane)), null)
  for (const patch of [{ session: "else" }, { pane: "w2:p1" }, { agent: "codex" }]) {
    assert.equal(M.liveAgentWindow(pane, w, 1, [w], info({ ...pane, ...patch })), null)
  }
  assert.equal(M.liveAgentWindow(thread, app, 1, [app], info({ ...thread, id: "other" })), null)
})

test("t3ThreadUrl builds bounded deep links and rejects unsafe ids", () => {
  assert.equal(M.t3ThreadUrl("8b92cbdd-b3d0-4ac6-9317-f3b7e2c3cbc5", "bbab9f48-143f-42dc-8059-5e8357792b85"),
    "t3code://threads/8b92cbdd-b3d0-4ac6-9317-f3b7e2c3cbc5/bbab9f48-143f-42dc-8059-5e8357792b85")
  assert.equal(M.t3ThreadUrl("env1", "mcp:launch:abc"), "t3code://threads/env1/mcp%3Alaunch%3Aabc")
  assert.equal(M.t3ThreadUrl("env1", 42), "t3code://threads/env1/42")
  for (const [env, id] of [
    ["", "th"], [null, "th"], ["-bad", "th"], ["../etc", "th"], ["a/b", "th"], ["a\nb", "th"], ["a".repeat(129), "th"],
    ["env1", ""], ["env1", null], ["env1", "."], ["env1", ".."], ["env1", "a\nb"], ["env1", "a\0b"], ["env1", "x".repeat(257)]
  ]) {
    assert.equal(M.t3ThreadUrl(env, id), "")
  }
})

test("groupThreadRows groups multi-thread projects in priority order and leaves singletons flat", () => {
  const rows = [
    { id: "1", text: "One", state: "working", project: "spacedock", projectId: "p1" },
    { id: "2", text: "Loose", state: "", project: "", projectId: "" },
    { id: "3", text: "Two", state: "waiting", project: "spacedock", projectId: "p1" },
    { id: "4", text: "Solo", state: "", project: "omazen", projectId: "p2" },
    { id: "5", text: "Proto A", state: "", project: "constructor", projectId: "constructor" },
    { id: "6", text: "Proto B", state: "done", project: "constructor", projectId: "constructor" },
    { id: "7", text: "Same Name", state: "", project: "spacedock", projectId: "p3" }
  ]
  const out = M.groupThreadRows(rows)
  assert.equal(out.length, 5)
  assert.equal(out[0].kind, "group")
  assert.equal(out[0].title, "spacedock")
  assert.equal(out[0].count, 2)
  assert.equal(out[0].state, "waiting")
  assert.equal(out[0].icon.kind, "monogram")
  assert.deepEqual(out[0].rows.map(r => r.id), ["1", "3"])
  assert.deepEqual(out[1], { kind: "row", row: rows[1], note: "", icon: null })
  assert.deepEqual(out[2], { kind: "row", row: rows[3], note: "omazen",
    icon: { kind: "monogram", text: "ON", color: M.t3ProjectColorName("omazen") } })
  assert.equal(out[3].kind, "group")
  assert.equal(out[3].id, "constructor")
  assert.equal(out[3].state, "done")
  assert.deepEqual(out[4], { kind: "row", row: rows[6], note: "spacedock",
    icon: { kind: "monogram", text: "SK", color: M.t3ProjectColorName("spacedock") } })
})

test("t3 project monograms, colors and icon normalization match T3 Code", () => {
  assert.equal(M.t3ProjectMonogram("priard.spacedock"), "PS")
  assert.equal(M.t3ProjectMonogram("priard.before-sunset"), "PS")
  assert.equal(M.t3ProjectMonogram("priselp"), "PP")
  assert.equal(M.t3ProjectMonogram("unlost"), "UT")
  assert.equal(M.t3ProjectMonogram("t3code"), "T3")
  assert.equal(M.t3ProjectMonogram("日本語"), "日")
  assert.equal(M.t3ProjectMonogram("..."), "PR")
  assert.equal(M.t3ProjectColorName("priard.spacedock"), "cyan")
  assert.equal(M.t3ProjectColorName("priselp"), "lime")
  assert.equal(M.t3ProjectColorName("unlost"), "blue")
  assert.equal(M.t3ProjectColorName("priard.before-sunset"), "green")
  assert.equal(M.t3ProjectColorHex("cyan", "#0e1726"), "#22d3ee")
  assert.equal(M.t3ProjectColorHex("cyan", "#f8f5ec"), "#0891b2")
  assert.deepEqual(M.t3ProjectIcon("Spacedock Light", { kind: "emoji", emoji: "🪐" }), { kind: "emoji", emoji: "🪐" })
  assert.deepEqual(M.t3ProjectIcon("Web", { kind: "file", path: "/tmp/a b/favicon.png" }),
    { kind: "monogram", text: "WB", color: M.t3ProjectColorName("Web") })
  assert.equal(M.t3ProjectIcon("Web", { kind: "png", data: "iVBORw0KGgoAAA==" }).url, "data:image/png;base64,iVBORw0KGgoAAA==")
  assert.deepEqual(M.t3ProjectIcon("Web", { kind: "file", path: "relative/favicon.png" }),
    { kind: "monogram", text: "WB", color: M.t3ProjectColorName("Web") })
  assert.deepEqual(M.t3ProjectIcon("Web", { kind: "monogram", color: "emerald" }),
    { kind: "monogram", text: "WB", color: "emerald" })
})

test("normalizeConfig clamps appearance, motion, corners and tailnet fold choices", () => {
  const d = M.normalizeConfig({})
  assert.equal(d.background, "theme")
  assert.equal(d.opacity, 36)
  assert.equal(d.blur, true)
  assert.equal(d.shadow, true)
  assert.equal(d.menuButton, "grid")
  assert.equal(d.autohide, "smart")
  assert.equal(M.normalizeConfig({ autohide: "off" }).autohide, "off")
  assert.equal(M.normalizeConfig({ autohide: "sometimes" }).autohide, "smart")
  assert.equal(d.iconSet, "")
  assert.equal(d.motion, "theme")
  assert.equal(d.corners, "theme")
  assert.equal(d.tailnet, true)
  assert.equal(d.tailnetFold, "folded")
  const c = M.normalizeConfig({ background: "pink", opacity: 140, radius: -3, iconSize: 40.4,
    hover: "glow", attention: "nope", autohide: "smart", iconSet: "../etc", blur: true })
  assert.equal(c.background, "theme")
  assert.equal(c.opacity, 100)
  assert.equal(c.radius, 0)
  assert.equal(c.iconSize, 40)
  assert.equal(c.hover, "glow")
  assert.equal(c.attention, "bounce")
  assert.equal(c.autohide, "smart")
  assert.equal(c.iconSet, "")
  assert.equal(c.blur, true)
  assert.equal(M.normalizeConfig({ motion: "fast" }).motion, "theme")
  assert.equal(M.normalizeConfig({ motion: "reduced" }).motion, "reduced")
  assert.equal(M.normalizeConfig({ corners: "bogus" }).corners, "theme")
  assert.equal(M.normalizeConfig({ tailnetFold: "nope" }).tailnetFold, "folded")
  assert.equal(M.normalizeConfig({ blur: false, shadow: false }).blur, false)
  assert.equal(M.normalizeConfig({ blur: false, shadow: false }).shadow, false)
  assert.equal(M.normalizeConfig({ menuButton: "menu" }).menuButton, "menu")

  assert.equal(M.motionDuration("theme", 180, false), 180)
  assert.equal(M.motionDuration("theme", 180, true), 0)
  assert.equal(M.motionDuration("reduced", 180, false), 90)
  assert.equal(M.motionDuration("reduced", 180, true), 90)
  assert.equal(M.motionDuration("off", 180, false), 0)

  assert.equal(M.tailnetFolded("auto", 3), false)
  assert.equal(M.tailnetFolded("auto", 4), true)
  assert.equal(M.tailnetFolded("open", 9), false)
  assert.equal(M.tailnetFolded("folded", 1), true)

  assert.equal(M.corner(0, 8), 0)
  assert.equal(M.corner(4, 8), 8)
  assert.equal(M.corner(14, 8), 14)
  assert.equal(M.innerRadius(12, 4), 8)
  assert.equal(M.innerRadius(4, 4), 0)
  assert.equal(M.innerRadius(0, 4), 0)
  assert.equal(M.dockRadius(d, 0), 0)
  assert.equal(M.dockRadius(d, 10), 10)
  assert.equal(M.dockRadius(M.normalizeConfig({ corners: "rounded", radius: 20 }), 0), 20)
  assert.equal(M.dockRadius(M.normalizeConfig({ corners: "square", radius: 20 }), 10), 0)
  assert.equal(M.blurIgnoreAlpha(0), 0.05)
  assert.equal(M.blurIgnoreAlpha(0.05), 0.03)
  assert.equal(M.blurIgnoreAlpha(0.08), 0.06)
  assert.equal(M.blurIgnoreAlpha(0.36), 0.32)
  assert.equal(M.blurIgnoreAlpha(0.5), 0.44)
  assert.equal(M.blurIgnoreAlpha(1), 0.65)
  for (const a of [0.02, 0.05, 0.1, 0.2, 0.36, 0.5, 0.75, 1]) {
    const cutoff = M.blurIgnoreAlpha(a)
    const quantized = Math.round(a * 255) / 255
    const innerShadow = Math.min(0.14, a * 0.3)
    assert.ok(quantized > cutoff, `interior alpha ${a} > ${cutoff}`)
    assert.ok(innerShadow < cutoff, `shadow ${innerShadow} < ${cutoff}`)
  }
})

test("dock position follows the preference whenever the bar leaves it free", () => {
  for (const bad of [undefined, null, 2, "Left", "side", ["left"]])
    assert.equal(M.normalizeConfig({ position: bad }).position, "bottom")
  const opposite = { top: "bottom", bottom: "top", left: "right", right: "left" }
  const edges = Object.keys(opposite)
  assert.deepEqual(M.availablePositions(""), edges)
  for (const edge of edges) {
    assert.equal(M.normalizeConfig({ position: edge }).position, edge)
    assert.deepEqual(M.availablePositions(edge), edges.filter(e => e !== edge))
    for (const bar of ["", ...edges])
      assert.equal(M.dockPosition(edge, bar), edge === bar ? opposite[edge] : edge)
  }
})

test("smart hiding checks only the chosen strip on a rotated and scaled output", () => {
  const area = M.monitorArea({ x: -720, y: 120, width: 1920, height: 1080, scale: 1.5, transform: 1 })
  const at = { left: [-720, 600], right: [-20, 600], top: [-400, 120], bottom: [-400, 1380] }
  for (const [edge, point] of Object.entries(at)) {
    for (const other of Object.keys(at))
      assert.equal(M.coversEdge([{ at: point, size: [20, 20] }], area, other, 64), edge === other)
    assert.ok(!M.coversEdge([{ at: [-656, 184], size: [592, 1152] }], area, edge, 64))
  }
})

test("coversEdge sees only windows that reach the strip", () => {
  const area = { x: 100, y: 0, width: 1000, height: 800 }
  assert.equal(M.coversEdge([{ at: [100, 0], size: [500, 700] }], area, "bottom", 80), false)
  assert.equal(M.coversEdge([{ at: [100, 0], size: [500, 760] }], area, "bottom", 80), true)
  assert.equal(M.coversEdge([{ at: [1200, 0], size: [500, 800] }], area, "bottom", 80), false)
  assert.equal(M.coversEdge([{ at: null, size: null }], area, "bottom", 80), false)
})

test("folder listings preserve paths, labels, views and file kinds", () => {
  const name = "b\n\thello #%?.PDF"
  const text = JSON.stringify({ count: 2, failed: false, partial: false, items: [
    { name, dir: false, size: 10, path: "/elsewhere" },
    { name: "docs", dir: true, size: 0 }
  ] })
  const { items: list } = M.parseListing(text, "/home/x/Downloads/", M.SHOWN_MAX)
  assert.deepEqual(list[0], { name, path: "/home/x/Downloads/" + name, dir: false, size: 10, ext: "pdf" })
  assert.equal(M.fileLabel(name), "b↵⇥hello #%?.PDF")
  assert.equal(M.fileUrl(list[0].path), "file:///home/x/Downloads/b%0A%09hello%20%23%25%3F.PDF")
  assert.equal(M.folderView("auto", 10), "fan")
  assert.equal(M.folderView("auto", 11), "grid")
  assert.equal(M.folderView("list", 3), "list")
  assert.equal(M.folderView("fan", 3, true), "grid")
  assert.equal(M.folderView("auto", 3, true), "grid")
  assert.equal(M.folderView("list", 3, true), "list")
  assert.equal(M.fileKind(list[0]), "pdf")
  assert.equal(M.fileKind(list[1]), "folder")
  assert.equal(M.thumbKind(list[0]), "image")
  assert.equal(M.thumbKind(list[1]), "")
  assert.equal(M.thumbKind({ dir: false, ext: "heic" }), "image")
  assert.equal(M.thumbKind({ dir: false, ext: "mkv" }), "video")
  assert.equal(M.thumbKind({ dir: false, ext: "zip" }), "")
})

test("invalid folder output never becomes an empty directory or an unsafe path", () => {
  const valid = { name: "file", dir: false, size: 0 }
  const format = (files, count = files.length) => JSON.stringify({ count, failed: false, partial: false, items: files })
  const parse = text => M.parseListing(text, "/", 3)
  for (const value of ["", "{}", "bad", format([], 1), format([valid, valid, valid, valid]), " ".repeat(131072) + format([])])
    assert.equal(parse(value).failed, true)
  for (const item of [{ name: "" }, { name: ".." }, { name: "a/\nb" }, { name: "a\0b" }, { name: "a".repeat(256) },
    { dir: 1 }, { size: -1 }, { key: "../evil" }, { key: "a".repeat(32), thumb: "../../outside.png" }])
    assert.equal(parse(format([{ ...valid, ...item }])).failed, true)
  assert.equal(parse(format([])).failed, false)
  assert.equal(parse(format([valid])).items[0].path, "/file")
  assert.equal(M.listCommand("/tool", "/folder", "name", 0), null)
  assert.deepEqual(M.listCommand("/tool", "/folder\nname", "created", 3).slice(-3), ["/folder\nname", "created", "3"])
})

test("only bounded, regular, uncached inputs need preview work", () => {
  const image = { key: "a".repeat(32), ext: "png", size: 1 }
  assert.equal(M.lookKind(image), "image")
  assert.equal(M.lookKind({ ...image, key: undefined }), "")
  assert.equal(M.lookKind({ ...image, dir: true }), "")
  assert.equal(M.lookKind({ ...image, ext: "txt", size: 9 * 1024 ** 2 }), "")
  assert.equal(M.thumbKind({ ...image, thumb: "large/example.png" }), "")
  for (const entry of [{ ...image, ext: "constructor" }, { ...image, size: 33 * 1024 ** 2 }]) {
    assert.equal(M.lookKind(entry), "")
    assert.equal(M.thumbKind(entry), "")
  }
  assert.equal(M.fileKind({ ext: "__proto__" }), "file")
})

test("All drop targets decode local URLs once and reject ambiguous or non-local paths", () => {
  assert.deepEqual(M.droppedPaths([
    "file:///tmp/za%C5%BC%C3%B3%C5%82%C4%87%20%23%3F",
    "file://localhost/home/me/dir/",
    "file:///tmp/%2520%20%24(test)%3B%20--empty", "FILE://LOCALHOST/tmp/a%0Ab"
  ]), ["/tmp/zażółć #?", "/home/me/dir/", "/tmp/%20 $(test); --empty", "/tmp/a\nb"])
  for (const bad of ["file://other/tmp/doc", "https://example.org", "trash:///file", "file:///",
    "file:////host/file", "file://localhost//host/file", "file:///bad\nurl", "file://user@localhost/file",
    "file:////", "file:///tmp/%2e%2e", "file:///a/./b", "file:///dir%2Fname", "file:///a%00b",
    "file:///invalid%ff", "file:///unfinished%", "file:///tmp/a#anchor", "file:///tmp/a?query", "--empty"]) {
    assert.deepEqual(M.droppedPaths(["file:///tmp/first", bad]), [], bad)
  }
  assert.deepEqual(M.droppedPaths(null), [])
})

test("Trash distinguishes an empty basket from a failed count and draws both states", () => {
  assert.equal(M.trashCount("uri: trash:///\natrybuty:\n  trash::item-count: 0\n"), 0)
  assert.equal(M.trashCount("  trash::item-count: 806\n"), 806)
  for (const bad of ["", "trash::item-count: -1", "trash::item-count: 2 files", "<img src='x'>"])
    assert.equal(M.trashCount(bad), -1)
  const pal = { accent: "#2266ff", background: "#ffffff" }
  assert.notEqual(M.trashArt(true, pal), M.trashArt(false, pal))
  for (const full of [true, false]) {
    assert.match(M.trashArt(full, pal), /#2266ff/)
    assert.match(M.trashArt(full, pal), /#ffffff/)
  }
})

test("omarchyDockMode restores a saved mode and refuses anything else", () => {
  assert.equal(M.omarchyDockMode(false, "always"), "off")
  assert.equal(M.omarchyDockMode(true, "always"), "always")
  assert.equal(M.omarchyDockMode(true, ""), "first-app")
  assert.equal(M.omarchyDockMode(true, "off; rm -rf ~"), "first-app")
})

test("files and folders are drawn as Files draws them, in the theme's colours", () => {
  assert.equal(M.fileKind({ dir: false, ext: "mkv" }), "video")
  assert.equal(M.fileKind({ dir: false, ext: "xyz" }), "file")
  assert.equal(M.kindColorName("archive"), "yellow")
  const colors = M.parseThemeColors('# c\nred = "#d12625"\nyellow = "#f1cb29"\nbad = "red"\n')
  assert.deepEqual(colors, { red: "#d12625", yellow: "#f1cb29" })
  const pal = { background: "#000", lighter: "#111", dark: "#222", foreground: "#fff", muted: "#888", accent: "#f00", colors, radius: 0, font: "monospace" }
  assert.match(M.kindArt("file", "<&>", "x.<&>", pal), /&lt;&amp;&gt;/)
  assert.doesNotThrow(() => encodeURIComponent(M.kindArt("file", "abc🌙", "x.abc🌙", pal)))
  const zip = M.kindArt("archive", "zip", "a.zip", pal)
  assert.match(zip, /^<svg [^>]*viewBox="0 0 128 92"[^>]*>.*<\/svg>$/)
  assert.ok(zip.includes(">ZIP</text>") && zip.includes('fill="#f1cb29"'))
  assert.ok(M.kindArt("file", "", "x", pal).includes('fill="#888"'))
  assert.equal(M.placeGlyph("folder-download"), "downloads")
  assert.equal(M.placeGlyph("folder"), "")
  assert.ok(M.folderArt("downloads", pal).includes("<g "))
  assert.ok(!M.folderArt("", pal).includes("<g "))
  const device = M.deviceArt(M.osGlyph("macos"), { accent: "#d4a", background: "#111", radius: 6, glyphFont: "Nerd" })
  assert.match(device, /fill="#d4a"/)
  assert.match(device, /font-family="Nerd"[^>]*fill="#111">󰀵<\/text>/)
  assert.match(M.driveArt({ accent: "#d4a", background: "#111", radius: 6 }), /fill="#d4a"/)
  assert.match(M.agentSpinnerSvg("#4bb249"), /^<svg [^>]*viewBox="0 0 24 24"[^>]*><path [^>]*stroke="#4bb249"[^>]*\/><\/svg>$/)
})

test("an app unpinned while it runs stays in its workspace, unpinned", () => {
  const pins = M.placePin({ shelf: ["zen"], "2": ["mail"] }, "zen", "")
  const s2 = M.buildSections(M.placePin(pins, "mail", ""), [win("zen", 2), win("mail", 2)], 2, 0)
  assert.deepEqual(s2[0].items.map(i => [i.key, i.pinned]), [["zen", false], ["mail", false]])
})

test("icon alignment accounts for transparent padding, shape and faint shadows", () => {
  function fit(width, height, alpha) {
    const data = new Uint8Array(width * height * 4)
    for (let y = 0; y < height; y++)
      for (let x = 0; x < width; x++) data[(y * width + x) * 4 + 3] = alpha(x, y)
    return M.iconOptics(data, width, height)
  }
  const square = fit(40, 40, () => 255)
  const padded = fit(40, 40, (x, y) => x >= 2 && x < 30 && y >= 9 && y < 37 ? 255 : 24)
  const circle = fit(40, 40, (x, y) => Math.hypot(x - 19.5, y - 19.5) <= 20 ? 255 : 0)
  const wide = fit(40, 24, () => 255)
  assert.ok(Math.abs(square.scale * 40 - padded.scale * 28) < 0.001)
  assert.ok(Math.abs(padded.dx * 40 - 4 * padded.scale) < 0.001)
  assert.ok(Math.abs(padded.dy * 40 + 3 * padded.scale) < 0.001)
  assert.ok(square.scale < circle.scale && circle.scale < wide.scale)
  // Leaves the margin DockWindow.iconOffset counts on.
  assert.equal(wide.scale, 0.9)
  assert.ok(Math.abs(square.scale - 0.84) < 0.001)
  assert.equal(wide.dx, 0)
  assert.equal(wide.dy, 0)
  assert.equal(fit(40, 40, () => 0), null)
  assert.equal(fit(40, 40, (x, y) => x === y && y === 20 ? 255 : 0).scale, 1.3)
})

test("an app's icon is looked for under the names icon sets give it", () => {
  assert.deepEqual(M.iconNames("/x/T3.png", "com.t3tools.T3Code"), ["/x/T3.png", "com.t3tools.T3Code", "t3code", "com.t3tools.t3code"])
  assert.deepEqual(M.iconNames("", "unlost"), ["unlost"])
  assert.deepEqual(M.iconNames("Spotify", "Spotify"), ["Spotify", "spotify"])
})

test("readable keeps a colour that reads and nudges one that does not", () => {
  const rgb = hex => ({ r: parseInt(hex.slice(1, 3), 16) / 255, g: parseInt(hex.slice(3, 5), 16) / 255, b: parseInt(hex.slice(5, 7), 16) / 255 })
  const white = { r: 1, g: 1, b: 1 }, black = { r: 0, g: 0, b: 0 }
  assert.equal(Math.round(M.contrast(white, black)), 21)
  // Already readable: unchanged.
  const beige = rgb("#d3ccb9"), keycap = rgb("#312b20")
  assert.deepEqual(M.readable(beige, keycap, 4.5), beige)
  // A yellow accent on a pale ground goes darker, just enough.
  const yellow = rgb("#f1cb29"), pale = rgb("#f0ead6")
  const dark = M.readable(yellow, pale, 3)
  assert.ok(M.contrast(dark, pale) >= 3 && M.contrast(dark, pale) < 3.1)
  assert.ok(dark.r < yellow.r && dark.r > dark.b, "keeps its hue")
  // On a dark ground the same nudge goes lighter.
  const grey = rgb("#444444")
  assert.ok(M.readable(grey, keycap, 4.5).r > grey.r)
  // A see-through fill shows what is under it.
  assert.deepEqual(M.over({ r: 1, g: 0, b: 0, a: 0.25 }, black), { r: 0.25, g: 0, b: 0 })
  assert.deepEqual(M.over({ r: 1, g: 0, b: 0 }, black), { r: 1, g: 0, b: 0 })
})

test("dockBorder adapts its tone to light, dark, opaque and bare docks", () => {
  const warmWall = M.parseCss("#f7dec0"), darkWall = M.parseCss("#11111b")
  const cream = { ...M.parseCss("#fffaf0"), a: 0.36 }
  const warmBorder = M.dockBorder(cream, warmWall)
  const warmSeen = M.over(warmBorder, warmWall)
  const warmSurface = M.over(cream, warmWall)
  assert.ok(warmSeen.r > warmSeen.b, "keeps the warm cream hue instead of turning grey")
  assert.ok(M.contrast(warmSeen, warmSurface) >= 1.35 && M.contrast(warmSeen, warmSurface) < 1.7)
  assert.ok(M.contrast(warmSeen, warmWall) >= 1.25)
  assert.ok(warmBorder.a > cream.a && warmBorder.a < 0.65)

  // An opaque dock gets an opaque border so the desktop never bleeds through.
  const opaqueWarm = M.dockBorder({ ...M.parseCss("#fffaf0"), a: 1 }, warmWall)
  assert.equal(opaqueWarm.a, 1)
  assert.ok(M.contrast(opaqueWarm, warmWall) >= 1.25)

  // Dark and black docks lift toward white so the border stays visible.
  const darkFill = { ...M.parseCss("#1e1e2e"), a: 0.45 }
  const darkBorder = M.dockBorder(darkFill, darkWall)
  const darkSeen = M.over(darkBorder, darkWall)
  const darkSurface = M.over(darkFill, darkWall)
  assert.ok(darkSeen.r > darkSurface.r && darkSeen.b > darkSeen.r)
  assert.ok(M.contrast(darkSeen, darkSurface) >= 1.4 && M.contrast(darkSeen, darkWall) >= 1.25)

  const blackOpaque = M.dockBorder({ r: 0, g: 0, b: 0, a: 1 }, darkWall)
  assert.equal(blackOpaque.a, 1)
  assert.ok(blackOpaque.r > 0.12 && blackOpaque.r < 0.3)

  // A bare dock frames directly against the wallpaper.
  const bareLight = M.dockBorder({ r: 0, g: 0, b: 0, a: 0 }, warmWall)
  assert.ok(bareLight.a > 0.1 && bareLight.a < 0.4)
  assert.ok(M.contrast(M.over(bareLight, warmWall), warmWall) >= 1.5)

  // Section dividers share the same tonal hue as the border at a gentler contrast.
  const warmDiv = M.dockDivider(warmSurface)
  const warmDivSeen = M.over(warmDiv, warmSurface)
  assert.ok(warmDivSeen.r > warmDivSeen.b)
  assert.ok(M.contrast(warmDivSeen, warmSurface) >= 1.25 && M.contrast(warmDivSeen, warmSurface) < 1.4)
  const darkDiv = M.dockDivider(darkSurface)
  const darkDivSeen = M.over(darkDiv, darkSurface)
  assert.ok(darkDivSeen.r > darkSurface.r)
  assert.ok(M.contrast(darkDivSeen, darkSurface) >= 1.32 && M.contrast(darkDivSeen, darkSurface) < 1.5)
})

test("workspacePill stands off any wallpaper and keeps a fill that already does", () => {
  const seen = (fill, wall) => M.contrast(M.over(M.workspacePill(fill, wall), wall), wall)
  const cream = { ...M.parseCss("#f6e8db"), a: 0.54 }, ink = { ...M.parseCss("#1a1b26"), a: 0.54 }
  for (const wall of ["#fde5c0", "#ffffff", "#808080", "#16161e", "#000000"].map(M.parseCss)) {
    for (const fill of [cream, ink]) {
      assert.ok(seen(fill, wall) >= 1.249, `${seen(fill, wall)}`)
      assert.equal(M.workspacePill(fill, wall).a, 0.54)
    }
  }
  const dark = M.parseCss("#16161e")
  const kept = M.workspacePill(cream, dark)
  assert.deepEqual([kept.r, kept.g, kept.b], [cream.r, cream.g, cream.b])
})

test("hairline snaps 1 px dividers to identical device-pixel widths at fractional scales", () => {
  for (const scale of [1, 1.25, 1.5, 1.75, 2, 2.5]) {
    const expectedPhys = Math.max(1, Math.round(scale))
    for (let x = 100; x < 112; x++) {
      const h = M.hairline(x, scale)
      const physStart = (x + h.offset) * scale
      const physWidth = h.width * scale
      assert.ok(Math.abs(physStart - Math.round(physStart)) < 1e-6, `start ${physStart} at x=${x} s=${scale}`)
      assert.ok(Math.abs(physWidth - expectedPhys) < 1e-6, `width ${physWidth} at x=${x} s=${scale}`)
    }
  }
})

test("fitPalette lifts the paper off its surface and the colours off the paper", () => {
  const surface = M.parseCss("#312b20")
  const pal = { background: "#312b20", lighter: "#494335", dark: "#251d0e", accent: "rgb(73,67,53)", muted: "#948d73",
    colors: { yellow: "#f1cb29", blue: "#3a3a4a" }, radius: 4 }
  const out = M.fitPalette(pal, surface)
  const paper = M.parseCss(out.lighter)
  // Within what rounding to 8-bit channels takes off.
  const near = (c, bg, ratio) => M.contrast(M.parseCss(c), bg) > ratio - 0.05 && M.contrast(M.parseCss(c), bg) < ratio + 0.05
  assert.ok(near(out.lighter, surface, 2))
  assert.ok(near(out.dark, surface, 2))
  assert.ok(near(out.accent, paper, 3))
  assert.ok(near(out.colors.blue, paper, 3))
  assert.equal(out.colors.yellow, "#f1cb29", "a colour that reads is left alone")
  assert.equal(out.background, pal.background)
  assert.equal(pal.lighter, "#494335", "the palette given is not touched")
})

test("fitSolidPalette keeps solid dock icons and their glyphs legible on any backdrop", () => {
  // Medium-warm backdrop where fitPalette would push lighter bright and accent dark-on-dark.
  const backdrop = M.parseCss("#8f5d32")
  const pal = { background: "#2c2525", lighter: "#494335", accent: "#f38d70", radius: 0 }
  const out = M.fitSolidPalette(pal, backdrop)
  const fill = M.parseCss(out.accent)
  const glyph = M.parseCss(out.background)
  assert.ok(M.contrast(fill, backdrop) >= 2.95)
  assert.ok(M.contrast(glyph, fill) >= 2.95)
  // On a pale backdrop, the solid fill darkens and the glyph lifts so it never blends in.
  const pale = M.parseCss("#f4f4f4")
  const onPale = M.fitSolidPalette({ background: "#111111", accent: "#d0d0d0", radius: 0 }, pale)
  assert.ok(M.contrast(M.parseCss(onPale.accent), pale) >= 2.95)
  assert.ok(M.contrast(M.parseCss(onPale.background), M.parseCss(onPale.accent)) >= 2.95)
})

test("folder and Trash faces share Omarchy's icon roles across wallpapers", () => {
  const base = { background: "#312b20", foreground: "#d3ccb9", dark: "#251d0e", muted: "#948d73", accent: "rgb(241,203,41)" }
  const roles = { icon_main: "#f1cb29", icon_main_end: "#f5db69", icon_contrast: "#1c170f",
    icon_paper: "#ffffff", icon_mark: "#009eda", icon_shadow: "#1c170f" }
  for (const wallpaper of ["#1c170f", "#f1cb29", "#eee1ce"]) {
    const surface = M.parseCss(wallpaper)
    const p = M.dockIconPalette(base, roles, surface)
    assert.equal(p.accent, roles.icon_main)
    assert.equal(p.end, roles.icon_main_end)
    assert.ok(M.contrast(M.parseCss(p.accent), M.parseCss(p.background)) > 4.5)
    if (wallpaper === "#f1cb29") assert.ok(M.contrast(M.parseCss(p.edge), surface) >= 2.95)
    for (const art of [M.folderArt("downloads", p, true), M.trashArt(true, p)]) {
      for (const value of [p.paper, p.accent, p.end, p.background]) assert.ok(art.includes(value))
      assert.doesNotMatch(art, /undefined/)
    }
    assert.equal(M.dockIconPalette(base, {}, surface).accent, "#f1cb29")
    const custom = M.dockIconPalette(base, { ...roles, icon_main:"#232342" }, surface)
    assert.equal(custom.accent, "#232342")
    assert.ok(M.contrast(M.parseCss(custom.accent), M.parseCss(custom.background)) >= 4.45)
  }
})

test("dockIconPalette derives a warm, legible trash badge palette on light and dark themes", () => {
  const light = M.dockIconPalette(
    { background: "#fffaf0", foreground: "#142c41", dark: "#f6efdf", muted: "#4f6175", accent: "#9b3200" },
    { icon_main: "#9b3200", icon_contrast: "#142c41", icon_paper: "#fffaf0", icon_shadow: "#a7aba8" },
    M.parseCss("#f5dec0")
  )
  // Light-theme badge stays warm (tinted from theme background, not from the
  // cool cutout contrast ink) and keeps WCAG AA text contrast.
  const lightFill = M.parseCss(light.badgeFill)
  assert.ok(lightFill.r > lightFill.b)
  assert.notEqual(light.badgeFill, light.background)
  assert.ok(M.contrast(M.parseCss(light.badgeText), lightFill) >= 4.45)
  assert.notEqual(light.badgeBorder, light.badgeFill)

  const dark = M.dockIconPalette(
    { background: "#091a2b", foreground: "#dae5e7", dark: "#061321", muted: "#7698ae", accent: "#ffb471" },
    { icon_main: "#ffb471", icon_contrast: "#040d19", icon_paper: "#fff3dc", icon_shadow: "#040d19" },
    M.parseCss("#162d47")
  )
  assert.ok(M.contrast(M.parseCss(dark.badgeText), M.parseCss(dark.badgeFill)) >= 4.45)

  // Low-contrast accent still gets nudged to 4.5:1 on the tinted pill.
  const latte = M.dockIconPalette(
    { background: "#eff1f5", foreground: "#4c4f69", dark: "#e3e4e8", muted: "#acb0be", accent: "#1e66f5" },
    {},
    M.parseCss("#dce0ea")
  )
  assert.ok(M.contrast(M.parseCss(latte.badgeText), M.parseCss(latte.badgeFill)) >= 4.45)
})

test("svgBadge keeps extension text readable even on a darkened badge", () => {
  const pal = { background: "#1a1a1a", lighter: "#eeeeee", dark: "#222222", foreground: "#111111",
    muted: "#444444", accent: "#333333", colors: { red: "#3a1010" }, radius: 0, font: "monospace" }
  const svg = M.kindArt("pdf", "pdf", "a.pdf", pal)
  const match = svg.match(/<text[^>]*fill="(#[0-9a-f]{6})">PDF<\/text>/)
  assert.ok(match)
  assert.ok(M.contrast(M.parseCss(match[1]), M.parseCss("#3a1010")) >= 4.4)
})

test("parseTailnet keeps online machines by name, and who takes Taildrop", () => {
  const peer = (HostName, extra = {}) => ({ HostName, DNSName: HostName.toLowerCase().replace(/ /g, "-") + ".tail.ts.net.",
    OS: "linux", Online: true, TaildropTarget: 1, TailscaleIPs: ["100.1.2.3", "fd7a:115c:a1e0::1"], ...extra })
  const status = {
    BackendState: "Running",
    Self: { UserID: 7, CapMap: { "https://tailscale.com/cap/file-sharing": null } },
    Peer: {
      a: peer("WM-DATA"),
      b: peer("Mac Studio", { OS: "macOS" }),
      c: peer("old", { Online: false }),
      d: peer("se-got", { DNSName: "se-got.mullvad.ts.net." }),
      e: peer("shared", { TaildropTarget: 5 }),
      f: peer("localhost", { DNSName: "phone.tail.ts.net.", TaildropTarget: 0, UserID: 7 })
    }
  }
  for (const Peer of [{ bad: peer("bad", { TailscaleIPs: {} }) },
    { bad: peer("x".repeat(256)) }, Object.fromEntries(Array.from({ length: 513 }, (_, i) => [i, peer("a")]))]) {
    assert.deepEqual(M.parseTailnet(JSON.stringify({ ...status, Peer })).devices, [])
  }
  const t = M.parseTailnet(JSON.stringify(status))
  assert.equal(t.fileSharing, true)
  assert.deepEqual(t.devices.map(d => [d.name, d.canSend]), [["Mac Studio", true], ["phone", true], ["shared", false], ["WM-DATA", true]])
  assert.deepEqual(t.devices[0], { id: "b", name: "Mac Studio", dns: "mac-studio.tail.ts.net", ipv4: "100.1.2.3",
    ipv6: "fd7a:115c:a1e0::1", os: "macos", canSend: true })
  // Taildrop off for the tailnet: nothing takes files.
  delete status.Self.CapMap
  assert.ok(M.parseTailnet(JSON.stringify(status)).devices.every(d => !d.canSend))
  assert.deepEqual(M.parseTailnet(JSON.stringify({ ...status, BackendState: "Stopped" })).devices, [])
  assert.deepEqual(M.parseTailnet("not json").devices, [])
})

test("parseDrives lists the mounted filesystems of hot-plugged disks", () => {
  const raw = JSON.stringify({ blockdevices: [
    { path: "/dev/sda", pkname: null, type: "disk", label: null, mountpoint: null, hotplug: true, "disk-seq": 71 },
    { path: "/dev/sda1", pkname: "/dev/sda", type: "part", label: "A&Ł all", mountId: "123", mountpoint: "/run/media/u/A&Ł all", hotplug: true },
    { path: "/dev/sda2", pkname: "/dev/sda", type: "part", label: null, mountpoint: null, hotplug: true },
    { path: "/dev/sdb", pkname: null, type: "disk", label: null, mountpoint: null, hotplug: true },
    { path: "/dev/sdb1", pkname: "/dev/sdb", type: "part", label: null, mountpoint: null, hotplug: true },
    // An unlocked LUKS stick: the cleartext device is not marked hot-plugged.
    { path: "/dev/mapper/luks-1", pkname: "/dev/sdb1", type: "crypt", label: null, mountpoint: "/run/media/u/secret", hotplug: false },
    { path: "/dev/zram0", pkname: null, type: "disk", label: "zram0", mountpoint: "[SWAP]", hotplug: false },
    { path: "/dev/nvme0n1p1", pkname: "/dev/nvme0n1", type: "part", label: null, mountpoint: "/boot", hotplug: false },
    { path: "/dev/nvme0n1", pkname: null, type: "disk", label: null, mountpoint: null, hotplug: false }
  ] })
  assert.deepEqual(M.parseDrives(raw), [
    { dev: "/dev/sda1", disk: "/dev/sda", sequence: "71", mountId: "123", path: "/run/media/u/A&Ł all", name: "AŁ all" },
    { dev: "/dev/mapper/luks-1", disk: "/dev/sdb", sequence: "", mountId: "", path: "/run/media/u/secret", name: "secret" }
  ])
  assert.deepEqual(M.parseDrives('{"blockdevices":[]}'), [])
  for (const failed of ["", "{}", '{"blockdevices":', '{"blockdevices":null}'])
    assert.equal(M.parseDrives(failed), null)
})

test("drive labels and fallback names are bounded and safe for display", () => {
  const path = "/run/media/u/<fallback>&\u202edoc"
  const drive = label => M.parseDrives(JSON.stringify({ blockdevices: [
    { type: "disk", path: "/dev/sdx", hotplug: true, mountpoint: path, label }
  ] }))[0]
  assert.equal(drive("<img src='x'>\u2066\u202e &\n \t Łódź\u0000").name, "img src='x' Łódź")
  assert.equal(drive("\u0000<> &").name, "fallbackdoc")
  assert.equal(drive("a".repeat(63) + "📂").name, "a".repeat(63))
  assert.equal(drive("b".repeat(100)).name.length, 64)
  assert.equal(drive("").path, path)
  assert.deepEqual(M.parseDrives(JSON.stringify({ blockdevices: [
    { type: "part", path: "/dev/sdx1", pkname: "/dev/sdx", hotplug: true, mountpoint: path }
  ] })), [])
})

test("itemsAgentState and itemsUrgent scan items without intermediate arrays", () => {
  const items = [
    { key: "a", windows: [{ address: "0x1" }, { address: "0x2" }] },
    { key: "b", windows: [] },
    { key: "c", windows: [{ address: "0x3" }] }
  ]
  const info = { "0x1": { state: "done" }, "0x3": { state: "working" } }
  assert.equal(M.itemsAgentState(items, info), "working")
  assert.equal(M.itemsAgentState(items, { "0x1": { state: "waiting" }, "0x3": { state: "working" } }), "waiting")
  assert.equal(M.itemsAgentState([], info), "")
  assert.equal(M.itemsUrgent(items, { "0x2": true }), true)
  assert.equal(M.itemsUrgent(items, { "0x9": true }), false)
  assert.equal(M.itemsUrgent([], { "0x2": true }), false)
})

test("dragging a workspace inserts it and carries all pins, including hidden ones", () => {
  const pins = { shelf: ["files"], 1: ["web"], 3: ["mail"], 4: ["music", "uninstalled"], 5: ["notes"] }
  const ids = [1, 2, 3, 4, 5]
  const path = M.workspacePath(ids, 3, 0)
  assert.deepEqual(path, [4, 3, 2, 1])
  const after = M.rotateSlots(pins, path)
  assert.deepEqual(after, { shelf: ["files"], 1: ["music", "uninstalled"], 2: ["web"], 4: ["mail"], 5: ["notes"] })
  assert.deepEqual(M.rotateSlots(after, M.workspacePath(ids, 0, 3)), pins)
  assert.deepEqual(ids, [1, 2, 3, 4, 5])
  assert.deepEqual(M.rotateSlots({ 1: ["a"], 2: ["hidden"], 7: ["b"] }, M.workspacePath([1, 4, 7], 0, 2)),
    { 2: ["hidden"], 4: ["b"], 7: ["a"] })
})

test("workspace drops stay on numbered slots of the same monitor", () => {
  for (const ids of [[10, 11], [1, 1], [1, -1], [2, 1], [1, "2;"], [99, 100]])
    assert.deepEqual(M.workspacePath(ids, 0, 1), [])
  assert.deepEqual(M.workspacePath([1, 2], 1, 1), [])
  assert.deepEqual(M.workspacePath([1, 2], 1, -1), [])
  assert.deepEqual(M.workspacePath([1, 10, 11, 20], 2, 3), [11, 20])
})

test("insertion follows the handle across narrow and wide neighbours in either direction", () => {
  const gap = dx => M.workspaceGap([96, 26, 160, 46, 26], 4, 2, dx)
  assert.equal(gap(-14).to, 2)
  assert.deepEqual(gap(-16), { to: 1, offset: -30 })
  assert.deepEqual(gap(-81), { to: 0, offset: -130 })
  assert.deepEqual(gap(24), { to: 2, offset: 0 })
  assert.deepEqual(gap(26), { to: 3, offset: 50 })
  assert.deepEqual(gap(1000), { to: 4, offset: 80 })
})

test("desktop ids are data even when they match JavaScript property names", () => {
  const keys = ["constructor", "toString", "__proto__"]
  const pins = M.normalizeConfig({ pins: { shelf: keys } }).pins
  const windows = keys.map(k => win(k, 1))
  assert.deepEqual(M.shelfItems(pins, windows).map(item => item.windows[0].key), keys)
  assert.deepEqual(M.buildSections(pins, windows, 1)[0].items.map(item => item.key), keys)
})

test("pinnedCount counts pinned items without altering order or throwing on empty input", () => {
  assert.equal(M.pinnedCount(null), 0)
  assert.equal(M.pinnedCount([]), 0)
  assert.equal(M.pinnedCount([{ pinned: true }, { pinned: false }, { pinned: true }]), 2)
})

test("borders cover whole device pixels at every scale", () => {
  for (const scale of [1, 1.25, 1.333, 1.5, 1.6, 2, 3]) {
    const device = M.stroke(1, scale) * scale
    assert.ok(device >= 1 && Math.abs(device - Math.round(device)) < 1e-9, scale)
  }
  assert.equal(M.stroke(1, 1.25), 0.8)
  assert.equal(M.stroke(0, 1.25), 0)
  assert.equal(M.stroke(2, undefined), 2)
})

test("SVG labels escape font families and fall back cleanly", () => {
  const pal = { background: "#000", foreground: "#fff", lighter: "#222", dark: "#111", muted: "#888", accent: "#0af", colors: {}, radius: 4, font: 'JetBrains "Mono" & <NF>' }
  const badge = M.kindArt("text", "md", "", pal)
  assert.match(badge, /font-family="JetBrains &quot;Mono&quot; &amp; &lt;NF&gt;"/)
  const device = M.deviceArt("󰌽", { ...pal, glyphFont: 'Font"A' })
  assert.match(device, /font-family="Font&quot;A"/)
})

test("isSettingsWindow matches only Spacedock's own Quickshell settings window", () => {
  assert.equal(M.isSettingsWindow({ toplevel: { appId: "org.quickshell", title: "Spacedock settings" } }, "Spacedock settings"), true)
  assert.equal(M.isSettingsWindow({ toplevel: { appId: "org.quickshell", title: "Omarchy shell – dev gallery" } }, "Spacedock settings"), false)
  assert.equal(M.isSettingsWindow({ toplevel: { appId: "foot", title: "Spacedock settings" } }, "Spacedock settings"), false)
  assert.equal(M.isSettingsWindow({ toplevel: { appId: "org.quickshell", title: "Spacedock settings" } }, ""), false)
  assert.equal(M.isSettingsWindow(null, "Spacedock settings"), false)
})

test("settingsWindowRule builds a safe floating Hyprland rule for any translated title", () => {
  const en = M.settingsWindowRule("Spacedock settings")
  assert.match(en, /class = "\^org\\\\\.quickshell\$"/)
  assert.match(en, /title = "\^Spacedock settings\$"/)
  assert.match(en, /float = true, center = true/)
  const pt = M.settingsWindowRule("Configurações do Spacedock")
  assert.match(pt, /title = "\^Configurações do Spacedock\$"/)
  const tricky = M.settingsWindowRule('Spacedock (v1.0) "test" \\ [a]')
  assert.match(tricky, /title = "\^Spacedock \\\\\(v1\\\\\.0\\\\\) \\"test\\" \\\\\\\\ \\\\\[a\\\\\]\$"/)
  assert.equal(M.settingsWindowRule(""), "")
  assert.equal(M.settingsWindowRule("line1\nline2"), "")
})
