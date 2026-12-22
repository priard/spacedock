import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"

const source = name => readFileSync(new URL("../" + name, import.meta.url), "utf8")
const model = { exports: {} }
new Function("module", source("Model.js").replace(".pragma library", ""))(model)
const M = model.exports

const display = name => ({ name, width: 1920, height: 1080, lastIpcObject: { solitaryBlockedBy: [], dpmsStatus: true } })

test("a capture needs the same live monitor and screen throughout the preview", () => {
  const dock = display("DP-1"), target = display("DP-2")
  const monitors = [dock, target]
  const screens = [display("DP-1"), display("DP-2")]
  const allowed = () => monitors.every(m => M.outputAwake(m, screens, monitors))
  assert.ok(allowed())
  for (const m of monitors) {
    for (const report of [null, {}, { dpmsStatus: null }, { dpmsStatus: false }, { dpmsStatus: 1 },
      { dpmsStatus: "true" }, { disabled: true, solitaryBlockedBy: [], dpmsStatus: true }]) {
      m.lastIpcObject = report
      assert.equal(allowed(), false)
      assert.ok(M.outputPresent(m, screens, monitors), "the popup can still show icons")
    }
    m.lastIpcObject = { solitaryBlockedBy: [], dpmsStatus: true }
    assert.ok(allowed())
    assert.equal(M.outputAwake(m, screens, [display(m.name)]), false)
    assert.equal(M.outputAwake(m, screens.filter(s => s.name !== m.name), monitors), false)
  }
  assert.equal(M.outputAwake(null, screens, monitors), false)
  for (const bad of [display("FALLBACK"), display(""), { ...target, width: 0 }]) {
    assert.equal(M.outputAwake(bad, [bad], [bad]), false)
  }
})

test("unknown lock status blocks capture without reporting a locked session", () => {
  const m = display("DP-1")
  for (const reasons of [undefined, null, "LOCK", "", {}, { length: 0 }, ["WORKSPACE"], [123]]) {
    m.lastIpcObject.solitaryBlockedBy = reasons
    assert.equal(M.monitorLocked(m), false)
    assert.equal(M.outputAwake(m, [m], [m]), false)
  }
  m.lastIpcObject.solitaryBlockedBy = ["WINDOWED", "LOCK"]
  assert.equal(M.monitorLocked(m), true)
  assert.equal(M.outputAwake(m, [m], [m]), false)
})

test("the preview reply must explicitly confirm both current outputs together", () => {
  const dock = { name: "DP-1", id: 0 }, target = { name: "DP-2", id: 3 }
  const a = { ...dock, solitaryBlockedBy: [], dpmsStatus: true }, b = { ...target, solitaryBlockedBy: [], dpmsStatus: true }
  const check = rows => M.previewOutputsAwake(JSON.stringify(rows), dock, target)
  assert.ok(check([b, a]))
  assert.ok(M.previewOutputsAwake(JSON.stringify([a]), dock, dock))
  for (const rows of [null, {}, [], [a], [b], [a, b, b], [a, target], [dock, b],
    [a, { ...b, id: 4 }], [{ ...a, name: "DP-3" }, b], [{ ...a, disabled: true }, b]]) {
    assert.equal(check(rows), false)
  }
  for (const dpmsStatus of [null, false, 1, "true"]) {
    assert.equal(check([a, { ...b, dpmsStatus }]), false)
    assert.equal(check([{ ...a, dpmsStatus }, b]), false)
  }
  for (const reasons of [undefined, null, "LOCK", "", {}, { length: 0 }, ["LOCK"], ["WORKSPACE"], [123]]) {
    assert.equal(check([a, { ...b, solitaryBlockedBy: reasons }]), false)
    assert.equal(check([a, b, { name: "extra", id: 8, solitaryBlockedBy: reasons }]), false)
  }
  assert.equal(M.previewOutputsAwake("[", dock, target), false)
})

test("only the monitor showing the scratchpad hides its dock", () => {
  const a = display("DP-1"), b = display("DP-2")
  for (const name of ["special:scratchpad", "scratchpad"]) {
    a.lastIpcObject.specialWorkspace = { name }
    assert.deepEqual([a, b].map(M.scratchpadOpen), [true, false])
  }
  for (const name of ["", "special:console", "special:scratchpad2", undefined, 1]) {
    a.lastIpcObject.specialWorkspace = { name }
    assert.equal(M.scratchpadOpen(a), false)
  }
  assert.equal(M.scratchpadOpen(null), false)
})

test("the workspace and each captured frame keep their aspect ratio under either constraint", () => {
  assert.deepEqual(M.fitSize(5120, 1440, 320, 200), { width: 320, height: 90 })
  assert.deepEqual(M.fitSize(900, 1600, 320, 160), { width: 90, height: 160 })
  assert.deepEqual(M.fitSize(800, 800, 106, 52), { width: 52, height: 52 })
  assert.deepEqual(M.fitSize(0, 0, 106, 52), { width: 0, height: 0 })
  assert.deepEqual(M.previewLayout([], { width: 0, height: 0 }, 100, 100), [])
})

test("only four recent visible tiles stream, without dropping or reordering the others", () => {
  const monitor = display("DP-1")
  const windows = Array.from({ length: 10 }, (_, i) => ({
    address: "w" + i, monitor, toplevel: {}, at: [100 * i, 0], size: [100, 500], focusHistory: 9 - i
  }))
  const area = { x: 0, y: 0, width: 900, height: 500 }
  const layout = M.previewLayout(windows, area, 450, 250, 3)
  const original = structuredClone(layout)
  const byAddress = Object.fromEntries(windows.map(w => [w.address, w]))
  const live = () => Object.keys(M.previewCaptures(layout, byAddress, monitor, 450, 250))
  // w9 is entirely outside the viewport.
  assert.deepEqual(live(), ["w8", "w7", "w6", "w5"])
  byAddress.w8.monitor = display("DP-2")
  byAddress.w7.toplevel = null
  assert.deepEqual(live(), ["w6", "w5", "w4", "w3"])
  assert.deepEqual(M.previewCaptures(layout, byAddress, null, 450, 250), {})
  assert.equal(layout.length, windows.length)
  assert.deepEqual(layout, original)
})

test("unknown history stays behind every known window even beyond the first hundred", () => {
  const monitor = display("DP-1")
  const windows = [-1, 96, 97, 98, 105, undefined, null].map((focusHistory, i) => ({
    address: "w" + i, monitor, toplevel: {}, at: [0, 0], size: [400, 300], focusHistory
  }))
  const layout = M.previewLayout(windows, { x: 0, y: 0, width: 400, height: 300 }, 200, 150)
  const byAddress = Object.fromEntries(windows.map(w => [w.address, w]))
  for (const i of [0, 5, 6]) assert.ok(layout[i].z < layout[4].z)
  assert.deepEqual(Object.keys(M.previewCaptures(layout, byAddress, monitor, 200, 150)), ["w1", "w2", "w3", "w4"])
})

const empty = { requests: {}, urgent: {}, nextAt: 0 }
const a = { address: "0xa" }, b = { address: "0xb" }

test("focus and close cancel urgency during the 150 ms grace period, even before the model updates", () => {
  const pending = M.updateAttention(empty, [a], 0, "urgent", " 0xA ")
  assert.equal(pending.nextAt, 150)
  assert.deepEqual(M.updateAttention(pending, [a], 149).urgent, {})
  for (const event of ["activewindowv2", "closewindow"]) {
    const cleared = M.updateAttention(pending, [a], 149, event, "a")
    assert.deepEqual(M.updateAttention(cleared, [a], 150), empty)
  }
  for (const windows of [[], [{ ...a, focused: true }]]) {
    assert.deepEqual(M.updateAttention(pending, windows, 150), empty)
  }
  assert.deepEqual(M.updateAttention(empty, [{ ...a, focused: true }], 0, "urgent", "a"), empty)
  assert.deepEqual(M.updateAttention(empty, [a], 0, "urgent", "???"), empty)
})

test("urgency survives a switch to an empty workspace until Wayland clears the old focus", () => {
  const lagging = [{ ...a, focused: true }]
  const switched = M.updateAttention(empty, lagging, 0, "activewindowv2", "")
  const pending = M.updateAttention(switched, lagging, 1, "urgent", "a")
  assert.equal(pending.nextAt, 151)
  const settled = M.updateAttention(pending, [a], 3)
  assert.equal(settled.focus, undefined)
  assert.deepEqual(M.updateAttention(settled, [a], 151).urgent, { "0xa": "pulse" })
  assert.deepEqual(M.updateAttention(pending, lagging, 151).requests, {})
  assert.deepEqual(M.updateAttention(pending, lagging, 2, "activewindowv2", "a"), empty)
  for (const invalid of ["0x", "oops", undefined]) {
    assert.equal(M.updateAttention(empty, lagging, 0, "activewindowv2", invalid), empty)
  }
})

test("a raw focus switch protects urgency while Wayland still marks the old window active", () => {
  const lagging = [{ ...a, focused: true }, b]
  const settled = [a, { ...b, focused: true }]
  const switched = M.updateAttention(empty, lagging, 0, "activewindowv2", "0xB")
  const pending = M.updateAttention(switched, lagging, 10, "urgent", "a")
  assert.equal(pending.nextAt, 160)
  const early = M.updateAttention(pending, lagging, 75)
  assert.equal(early.nextAt, 160)
  assert.deepEqual(early.urgent, {})
  const caughtUp = M.updateAttention(early, settled, 100)
  assert.equal(caughtUp.focus, undefined)
  assert.deepEqual(M.updateAttention(caughtUp, settled, 160).urgent, { "0xa": "pulse" })
  assert.deepEqual(M.updateAttention(early, lagging, 160).requests, {})
  for (const event of ["activewindowv2", "closewindow"]) {
    const cleared = M.updateAttention(early, lagging, 90, event, "a")
    assert.deepEqual(M.updateAttention(cleared, settled, 160), empty)
  }
  // An old focus event must not mask a later Wayland-first focus change.
  const aligned = M.updateAttention(switched, settled, 50)
  assert.deepEqual(M.updateAttention(aligned, lagging, 90, "urgent", "a"), empty)
})

test("urgency can precede a mapped window, but never outlives a close or a missing client", () => {
  const pending = M.updateAttention(empty, [], 0, "urgent", "b")
  assert.equal(pending.nextAt, 150)
  const mapped = M.updateAttention(pending, [b], 50)
  assert.deepEqual(mapped.urgent, {})
  assert.equal(M.updateAttention(mapped, [b], 150).urgent[b.address], "pulse")
  assert.deepEqual(M.updateAttention(pending, [], 150), empty)
  for (const event of ["closewindow", "activewindowv2"]) {
    const cleared = M.updateAttention(pending, [], 100, event, "b")
    assert.deepEqual(M.updateAttention(cleared, [b], 150), empty)
  }
})

test("each window pulses for four cycles then stays marked until seen or gone", () => {
  const windows = [a, b]
  let state = M.updateAttention(empty, windows, 0, "urgent", "a")
  state = M.updateAttention(state, windows, 100, "urgent", "b")
  assert.equal(state.nextAt, 150)
  state = M.updateAttention(state, windows, 150)
  assert.deepEqual(state.urgent, { "0xa": "pulse" })
  assert.equal(state.nextAt, 250)
  state = M.updateAttention(state, windows, 250)
  assert.equal(state.nextAt, 4950)
  state = M.updateAttention(state, windows, 4500, "urgent", "a")
  state = M.updateAttention(state, windows, 4950)
  assert.deepEqual(state.urgent, { "0xa": "steady", "0xb": "pulse" })
  assert.equal(M.windowUrgency(windows, state.urgent), "pulse")
  state = M.updateAttention(state, windows, 5050)
  assert.equal(state.nextAt, 0)
  assert.equal(M.windowUrgency(windows, state.urgent), "steady")
  assert.equal(M.itemsUrgent([{ windows }], state.urgent), true)
  assert.deepEqual(M.updateAttention(state, [{ ...a, focused: true }], 5100), empty)
})

test("the window chooser is local in a section and labels every workspace on the shelf", () => {
  const windows = Array.from({ length: 50 }, (_, i) => ({
    key: "editor", ws: i === 0 ? 1 : 2, focused: i === 1,
    toplevel: { title: i ? "File " + i : " <i>Draft</i>\n1 " }
  }))
  const pins = { shelf: ["editor"] }
  const sections = M.buildSections(pins, windows, 2, 0)
  const shelf = M.shelfItems(pins, windows, 2)[0]
  // One window shows its title too: two sections can each hold one.
  assert.deepEqual(M.windowChoices(sections[0].items[0].windows, 1).map(r => [r.title, r.ws]), [["<i>Draft</i> 1", 0]])
  assert.deepEqual(M.windowChoices([], -1), [])
  const local = M.windowChoices(sections[1].items[0].windows, 2)
  assert.equal(local.length, 49)
  assert.ok(local.every(r => !r.ws))
  assert.equal(local[0].focused, true)
  assert.equal(local.at(-1).toplevel, windows.at(-1).toplevel)
  const all = M.windowChoices(shelf.windows, -1)
  assert.deepEqual(all.map(r => r.ws), windows.map(w => w.ws))
  assert.equal(all[0].title, "<i>Draft</i> 1")
  const longTitle = "x".repeat(200)
  const bounded = M.windowChoices([
    { key: "editor", ws: 1, focused: true, toplevel: { title: longTitle } },
    { key: "editor", ws: 1, focused: false, toplevel: { title: "Short" } }
  ], 1)
  assert.equal(bounded[0].title.length, 128)
  assert.ok(bounded[0].title.endsWith("…"))
  assert.match(source("ContextMenu.qml"), /id: rowLabel[^{}]*textFormat: Text\.PlainText/)
})

test("menuSectionChecks reserves a gutter only for sections with checkmarks or active badges", () => {
  assert.deepEqual(M.menuSectionChecks([
    { header: "Windows" }, { text: "A", checked: true }, { text: "B", checked: false },
    { header: "" },
    { text: "Pin" }, { text: "Close" }
  ]), [true, true, true, false, false, false])
  assert.deepEqual(M.menuSectionChecks([
    { header: "Threads" }, { text: "Active", state: "working" }, { text: "Quiet", state: "" },
    { header: "" },
    { text: "Close" }
  ]), [true, true, true, false, false])
  assert.deepEqual(M.menuSectionChecks([
    { header: "Threads" }, { text: "Quiet A", state: "" }, { text: "Quiet B", state: "" },
    { header: "" },
    { text: "Close" }
  ]), [false, false, false, false, false])
  assert.deepEqual(M.menuSectionChecks([
    { header: "Threads" },
    { text: "Spacedock", toggle: true, groupId: "p1", state: "working" },
    { text: "Active", parentGroup: "p1", state: "working" },
    { text: "Quiet sibling", parentGroup: "p1", state: "" },
    { text: "Loose", state: "" },
    { text: "Light", toggle: true, groupId: "p2", state: "" },
    { text: "Light A", parentGroup: "p2", state: "" },
    { text: "Light B", parentGroup: "p2", state: "" },
    { header: "" },
    { text: "Close" }
  ]), [false, false, true, true, false, false, false, false, false, false])
})

test("spacedock apps toggles the grid directly for every button mode", () => {
  const ipc = source("Spacedock.qml").match(/target: "spacedock"[\s\S]*?function apps\(\): void \{([^{}]*)\}/)
  assert.ok(ipc)
  const apps = new Function("root", "appGrid", ipc[1])
  for (const menuButton of ["grid", "menu", "hidden"]) {
    let calls = 0
    apps({ config: { menuButton } }, { toggle() { calls++ } })
    assert.equal(calls, 1)
  }
})

test("first launch requires explicit consent from a readable profile to hide the dock", () => {
  assert.equal(M.hideDockOnSetup("missing", {}), false)
  assert.equal(M.hideDockOnSetup("missing", { onboardingHideDock: true }), false)
  assert.equal(M.hideDockOnSetup("existing", {}), false)
  assert.equal(M.hideDockOnSetup("existing", { onboardingHideDock: "true" }), false)
  assert.equal(M.hideDockOnSetup("existing", { onboardingHideDock: true }), true)
  assert.equal(M.hideDockOnSetup("existing", { onboardingHideDock: true, onboardingSeen: true }), false)
  assert.equal(M.hideDockOnSetup("existing", { onboardingHideDock: true, onboardingAutoHid: true }), false)
  assert.equal(M.hideDockOnSetup("", { onboardingHideDock: true }), false)
})

test("minimized helpers parse Omarchy origin tags, sanitize tooltips, bound cards and verify handles", () => {
  assert.equal(M.isMinimizedWorkspace("special:minimized"), true)
  assert.equal(M.isMinimizedWorkspace("special:scratchpad"), false)
  assert.equal(M.isMinimizedWorkspace("1"), false)
  assert.equal(M.minimizedOrigin(["other", "omarchy-minimized-from-4"]), 4)
  assert.equal(M.minimizedOrigin(["omarchy-minimized-from-12*"]), 12)
  assert.equal(M.minimizedOrigin(["omarchy-minimized-from-0", "omarchy-minimized-from-99999999999"]), 0)
  assert.equal(M.minimizedOrigin(null), 0)
  assert.deepEqual(M.minimizedOriginTags(["other", "omarchy-minimized-from-2", "omarchy-minimized-from-2", "omarchy-minimized-from-3*", "omarchy-minimized-from-5"]),
    ["omarchy-minimized-from-2", "omarchy-minimized-from-5"])

  assert.equal(M.minimizedTooltip("Zen", "Release notes"), "Zen — Release notes")
  assert.equal(M.minimizedTooltip("Foot", "foot"), "Foot")
  assert.equal(M.minimizedTooltip("", "<b>Untrusted</b>\u202e\nTitle"), "<b>Untrusted</b> Title")
  assert.ok(M.minimizedTooltip("A".repeat(80), "B".repeat(200)).length <= 48 + 3 + 96)

  assert.deepEqual(M.minimizedCardSize(24), { width: 24, height: 15 })
  assert.deepEqual(M.minimizedCardSize(36), { width: 36, height: 23 })
  assert.deepEqual(M.minimizedCardSize(64), { width: 64, height: 40 })

  const handle = { title: "A" }
  const live = { address: "0x1", toplevel: handle }
  assert.equal(M.liveMinimized({ address: "0x1", toplevel: handle }, [live]), live)
  assert.equal(M.liveMinimized({ address: "0x1", toplevel: { title: "A" } }, [live]), null)

  // Minimized windows stay process boundaries without being scanned as active agent terminals.
  const normal = { key: "foot", ws: 1, address: "0x1", pid: 100 }
  const hidden = { key: "foot", ws: 0, minimized: true, address: "0x2", pid: 200 }
  const owners = M.agentOwners([normal, hidden])
  assert.equal(owners[100], normal)
  assert.equal(owners[200], null)

  // Omarchy built-in plugin and visibility state combinations (3-way choice).
  // `omarchy plugin list --json` always reports `active: false` for service
  // plugins like `omarchy.dock`, so runtime load status comes from IPC probe.
  assert.equal(M.parsePluginEnabled('[{"id":"omarchy.dock","enabled":false,"active":false}]', "omarchy.dock"), false)
  assert.equal(M.parsePluginEnabled('[{"id":"omarchy.dock","enabled":true,"active":false}]', "omarchy.dock"), true)
  assert.equal(M.parsePluginEnabled("invalid", "omarchy.dock"), null)
  assert.equal(M.parsePluginEnabled("", "omarchy.dock"), null)
  assert.deepEqual(M.omarchyDockState(true, "first-app", true),
    { known: true, active: true, minimizeReady: false, choice: "on", needsRestart: false, needsVisibility: false })
  assert.deepEqual(M.omarchyDockState(true, "always", null),
    { known: true, active: false, minimizeReady: false, choice: "on", needsRestart: false, needsVisibility: false })
  assert.deepEqual(M.omarchyDockState(true, "off", true),
    { known: true, active: false, minimizeReady: false, choice: "off", needsRestart: false, needsVisibility: false })
  assert.deepEqual(M.omarchyDockState(false, "first-app", false),
    { known: true, active: false, minimizeReady: true, choice: "minimize", needsRestart: false, needsVisibility: false })
  assert.deepEqual(M.omarchyDockState(false, "off", false),
    { known: true, active: false, minimizeReady: false, choice: "minimize", needsRestart: false, needsVisibility: true })
  assert.deepEqual(M.omarchyDockState(true, "always", false),
    { known: true, active: false, minimizeReady: false, choice: "on", needsRestart: true, needsVisibility: false })
  assert.deepEqual(M.omarchyDockState(null, "always", false),
    { known: true, active: false, minimizeReady: false, choice: "on", needsRestart: false, needsVisibility: false })
  assert.deepEqual(M.omarchyDockState(null, "", null),
    { known: false, active: false, minimizeReady: false, choice: "", needsRestart: false, needsVisibility: false })

  // Minimize-only clears the background so `dock-glassy.lua` never overwrites custom Hyprland
  // blur, saves restore preferences in `prePatch` before running CLI steps,
  // and clears saved background in `postPatch` only after commands succeed.
  assert.equal(M.omarchyDockBackgroundRestore("auto"), "auto")
  assert.equal(M.omarchyDockBackgroundRestore("glassy"), "glassy")
  assert.equal(M.omarchyDockBackgroundRestore("none"), "")
  assert.equal(M.omarchyDockBackgroundRestore("bogus"), "")

  assert.deepEqual(M.omarchyDockPlan("minimize", {
    visibility: "off", background: "auto", pluginEnabled: true, savedMode: "always", savedBg: ""
  }), {
    steps: [
      ["omarchy", "plugin", "disable", "omarchy.dock"],
      ["omarchy", "dock", "background", "none"],
      ["omarchy", "dock", "visibility", "always"]
    ],
    prePatch: { omarchyDockBackgroundRestore: "auto" },
    postPatch: {},
    ensureActive: false
  })
  assert.deepEqual(M.omarchyDockPlan("minimize", {
    visibility: "always", background: "auto", pluginEnabled: true, savedMode: "", savedBg: ""
  }), {
    steps: [
      ["omarchy", "plugin", "disable", "omarchy.dock"],
      ["omarchy", "dock", "background", "none"]
    ],
    prePatch: { omarchyDockRestore: "always", omarchyDockBackgroundRestore: "auto" },
    postPatch: {},
    ensureActive: false
  })
  assert.deepEqual(M.omarchyDockPlan("off", {
    visibility: "always", background: "none", pluginEnabled: false, savedMode: "always", savedBg: "auto"
  }), {
    steps: [
      ["omarchy", "dock", "visibility", "off"],
      ["omarchy", "dock", "background", "auto"],
      ["omarchy", "plugin", "enable", "omarchy.dock"]
    ],
    prePatch: { omarchyDockRestore: "always" },
    postPatch: { omarchyDockBackgroundRestore: "" },
    ensureActive: false
  })
  assert.deepEqual(M.omarchyDockPlan("on", {
    visibility: "always", background: "none", pluginEnabled: false, savedMode: "always", savedBg: "auto"
  }), {
    steps: [["omarchy", "dock", "background", "auto"], ["omarchy", "plugin", "enable", "omarchy.dock"]],
    prePatch: {},
    postPatch: { omarchyDockBackgroundRestore: "" },
    ensureActive: true
  })
  assert.deepEqual(M.omarchyDockPlan("on", {
    visibility: "off", background: "glassy", pluginEnabled: true, savedMode: "always", savedBg: ""
  }), {
    steps: [["omarchy", "dock", "visibility", "always"]],
    prePatch: {},
    postPatch: {},
    ensureActive: true
  })
  assert.deepEqual(M.omarchyDockPlan("off", {
    visibility: "always", background: "none", pluginEnabled: true, savedMode: "", savedBg: "glassy"
  }), {
    steps: [
      ["omarchy", "dock", "visibility", "off"],
      ["omarchy", "dock", "background", "glassy"]
    ],
    prePatch: { omarchyDockRestore: "always" },
    postPatch: { omarchyDockBackgroundRestore: "" },
    ensureActive: false
  })
  assert.equal(M.normalizeConfig({}).onboardingSeen, false)
  assert.equal(M.normalizeConfig({ onboardingSeen: true }).onboardingSeen, true)
  assert.equal(M.normalizeConfig({}).onboardingAutoHid, false)
  assert.equal(M.normalizeConfig({ onboardingAutoHid: true }).onboardingAutoHid, true)

  // IPC exposes spacedock minimize without touching the reserved omarchy.* target.
  assert.match(source("Spacedock.qml"), /target: "spacedock"[\s\S]*?function minimize\(\): void \{ root\.minimizeActiveWindow\(\) \}/)
  assert.doesNotMatch(source("Spacedock.qml"), /target:\s*"omarchy\./)

  // Pinned-app click matching prefers the same workspace in a section and active workspace on the shelf.
  const mList = [
    { key: "mail", originWs: 3, address: "0x1", toplevel: {} },
    { key: "mail", originWs: 5, address: "0x2", toplevel: {} },
    { key: "browser", originWs: 2, address: "0x3", toplevel: {} }
  ]
  assert.equal(M.minimizedMatch(mList, "mail", 3, 1), mList[0])
  assert.equal(M.minimizedMatch(mList, "mail", 2, 1), null)
  assert.equal(M.minimizedMatch(mList, "mail", -1, 5), mList[1])
  assert.equal(M.minimizedMatch(mList, "mail", -1, 1), mList[0])
  assert.equal(M.minimizedMatch(mList, "missing", -1, 1), null)
})

test("a pin without its own window leads to the app elsewhere before a parked window", () => {
  const pin = { key: "mail", pinned: true, windows: [] }
  const away = { key: "mail", ws: 3 }, other = { key: "web", ws: 3 }
  const here = { key: "mail", originWs: 5 }, parked = { key: "mail", originWs: 3 }
  const none = { minimized: null, away: [] }
  assert.deepEqual(M.pinReach(pin, 5, [away, other], [parked, here], 1), { minimized: here, away: [] })
  assert.deepEqual(M.pinReach(pin, 5, [away, other], [parked], 1), { minimized: null, away: [away] })
  assert.deepEqual(M.pinReach(pin, 5, [other], [parked], 1), { minimized: parked, away: [] })
  assert.deepEqual(M.pinReach(pin, 5, [other], [], 1), none)
  assert.deepEqual(M.pinReach({ ...pin, windows: [{ key: "mail", ws: 5 }] }, 5, [away], [parked], 1), none)
  // The shelf opens apps where the user is, and an unpinned icon has windows.
  assert.deepEqual(M.pinReach(pin, -1, [away], [], 1), none)
  assert.deepEqual(M.pinReach({ ...pin, pinned: false }, 5, [away], [parked], 1), none)
  assert.deepEqual(M.pinReach(null, 5, [away], [parked], 1), none)
})


test("title churn never schedules a global window refresh for the minimized tray", () => {
  const src = source("Spacedock.qml")
  const i = src.indexOf("    function onRawEvent(event)")
  const handler = src.slice(i, src.indexOf("\n    }", i) + 6)
  let calls = 0
  const root = { config: { autohide: "smart" }, minimizedWindows: [{}], placeEvents: ["movewindowv2"] }
  const receive = new Function("root", "placeRefresh", "Model", "return " + handler)(root, { restart() { calls++ } }, M)
  for (let i = 0; i < 10; i++) receive({ name: "windowtitlev2", data: "abcd,title" + i })
  assert.equal(calls, 0)
  receive({ name: "movewindowv2", data: "abcd,-1,special:minimized" })
  assert.equal(calls, 1)
})
