import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// Entry point: the dock's state and what its clicks and drags do. The dock
// is split into the workspaces: each section holds the apps pinned to that
// workspace and those running there. The shelf holds apps that open on
// whatever workspace is in front.
Item {
  id: root

  property var shell: null
  property string omarchyPath: ""
  property var manifest: null

  // The shell's app library when it hands one over, else Omarchy's own
  // loaded by the grid host.
  readonly property var appLibrary: appGrid.library
  readonly property string version: manifest && manifest.version ? manifest.version : ""

  readonly property var config: Model.normalizeConfig(settings.value)
  readonly property var bar: shell && shell.bar ? shell.bar : null
  readonly property string barEdge: bar && !bar.barHidden ? String(bar.position || "top") : ""
  readonly property var positions: Model.availablePositions(barEdge)
  readonly property string position: Model.dockPosition(config.position, barEdge)
  onPositionChanged: if (settings.loaded) backdropRead.restart()
  readonly property real radius: Model.dockRadius(config, Style.cornerRadius)
  // Every dock animation runs for duration(ms), as the shell's run for
  // Style.duration(ms), but by the dock's own Animations setting.
  function duration(ms) { return Model.motionDuration(root.config.motion, ms, Style.reduceMotion) }
  // An external overlay may receive no lock updates through the shell API.
  // Cached lock indications can veto a capture, never authorize one.
  readonly property bool sessionLocked: !!(shell && shell.sessionLocked) || Hyprland.monitors.values.some(Model.monitorLocked)
  // True while at least one real (non-FALLBACK) display is awake.
  readonly property bool displayAwake: {
    var screens = Quickshell.screens
    var monitors = Hyprland.monitors.values
    for (var i = 0; i < screens.length; i++) {
      if (!screens[i] || screens[i].name === "FALLBACK") continue
      const m = monitors.find(function(m) { return m && m.name === screens[i].name })
      const report = m && m.lastIpcObject
      if (!monitors.length || (report && !report.disabled && report.dpmsStatus !== false)) return true
    }
    return false
  }
  onDisplayAwakeChanged: if (displayAwake) {
    backdropRead.restart()
  }
  // Looping cues (bounce, pulse, spinners) keep their tempo and only stop.
  readonly property bool animates: displayAwake && duration(100) > 0
  // A drag shows its result at once; the file catches up.
  readonly property var pins: config.pins

  readonly property int activeWs: {
    var m = Hyprland.focusedMonitor
    return m && m.activeWorkspace ? m.activeWorkspace.id : -1
  }
  onActiveWsChanged: if (root.agentService) root.agentService.pendingAgentAction = null

  AppCatalog {
    id: appCatalog
    onWatchInvalidated: fsWatch.restart()
    onEntriesUpdated: if (root.appLibrary && typeof root.appLibrary.refreshIcons === "function")
      root.appLibrary.refreshIcons()
  }
  readonly property var windowKey: appCatalog.windowKey
  readonly property var singleWindowApps: appCatalog.singleWindow

  // Keep hidden windows as process boundaries even on a scratchpad.
  // Windows on Omarchy's special:minimized workspace stay available so the
  // dock can show and restore them (including minimized dialogs).
  readonly property var mappedWindows: {
    var out = []
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) {
      var t = list[i]
      var w = t.wayland
      var minimized = !!t.workspace && t.workspace.name === "special:minimized"
      if (w && w.parent && !minimized) continue
      var ipc = t.lastIpcObject || {}
      var address = String(t.address || "").toLowerCase()
      if (address && address.indexOf("0x") !== 0) address = "0x" + address
      if (minimized && w) {
        var tags = Model.ipcList(ipc.tags)
        out.push({
          key: w.appId ? root.windowKey(w.appId) : "",
          ws: 0,
          minimized: true,
          originWs: Model.minimizedOrigin(tags),
          tags: tags,
          monitor: t.monitor,
          output: t.monitor ? t.monitor.name : "",
          address: address,
          focused: false,
          pid: ipc.pid || 0,
          at: ipc.at || null,
          size: Model.ipcList(ipc.size),
          focusHistory: typeof ipc.focusHistoryID === "number" ? ipc.focusHistoryID : -1,
          title: Model.clip(w.title || ipc.title || "", 128),
          toplevel: w
        })
        continue
      }
      if (!w || !w.appId || !t.workspace || t.workspace.id < 1) {
        if (ipc.pid > 1) out.push({ pid: ipc.pid })
        continue
      }
      out.push({
        key: root.windowKey(w.appId),
        ws: t.workspace.id,
        tags: Model.ipcList(ipc.tags),
        monitor: t.monitor,
        output: t.monitor ? t.monitor.name : "",
        address: address,
        focused: !!w.activated,
        pid: ipc.pid || 0,
        at: ipc.at || null,
        size: ipc.size || null,
        focusHistory: typeof ipc.focusHistoryID === "number" ? ipc.focusHistoryID : -1,
        toplevel: w
      })
    }
    return out
  }
  // Only normal workspaces contribute windows and window actions.
  readonly property var windows: root.mappedWindows.filter(function(w) { return w.ws >= 1 })
  // Hide Spacedock's own settings window from dock sections so it never
  // appears as a pinnable org.quickshell app while staying focusable and minimizable.
  readonly property var appWindows: root.windows.filter(function(w) {
    return !Model.isSettingsWindow(w, root.t("menu.settings"))
  })
  // Windows minimized to special:minimized, shown in the dock's minimized tray.
  readonly property var minimizedWindows: root.mappedWindows.filter(function(w) { return w.minimized === true })

  // A pinned app that is not installed has nothing to launch: it is left out
  // until it is, and stays in the file.
  readonly property var shownPins: {
    var out = {}
    for (var t in root.pins) {
      var list = root.pins[t].filter(function(k) { return !!root.entry(k) })
      if (list.length) out[t] = list
    }
    return out
  }

  // Each monitor's dock shows its own block of Omarchy's workspaces,
  // numbered 1-10 as the bar and Super + number count them.
  property var monitorBlocks: ({})
  BoundedFile {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitors/workspaces"
    onSnapshot: function(contents) { root.monitorBlocks = Model.parseMonitorBlocks(contents) }
  }
  function sectionsFor(block, monitorName, monitorWs) {
    return Model.buildSections(root.shownPins, root.appWindows, monitorWs, root.config.defaultSpaces ? 5 : 0,
      { block: block, monitor: monitorName })
  }
  readonly property var shelf: root.config.shelf ? Model.shelfItems(root.shownPins, root.appWindows) : []

  // ---- whole workspaces --------------------------------------------------

  property var reorderPath: []
  readonly property bool reordering: reorderPath.length > 0
  signal reorderStarted()
  signal reorderFinished(var path)

  function reorderWorkspaces(path) {
    // Let pending application moves finish against the original workspace ids.
    if (root.reordering || path.length < 2 || root.pinRoutes.size || Object.keys(root.pendingMoves).length) return false
    var pins = path.some(function(id) { return root.pins[id] }) ? Model.rotateSlots(root.pins, path) : null
    if (!settings.move(path, pins)) { settings.failed(); return false }
    root.reorderPath = path
    root.reorderStarted()
    return true
  }

  ConfigStore {
    id: settings
    onLoadedChanged: if (loaded) {
      blurDebounce.restart()
      // Only a preconfigured opt-in can delay the dock for setup.
      root.dockSetupPending = Model.hideDockOnSetup(settings.revision, settings.saved)
      if (!root.config.onboardingSeen) {
        if (!root.dockSetupPending || !root.sessionLocked) root.refreshOmarchyDock()
        onboardingDelay.restart()
      }
    }
    onFailed: {
      root.rejectPinMoves()
      Quickshell.execDetached(["omarchy-notification-send", root.t("settings.saveFailed")])
    }
    onMoveFinished: function(ok) {
      if (ok) {
        root.layouts = Model.rotateSlots(root.layouts, root.reorderPath)
        Quickshell.execDetached(["omarchy-shell", "-q", "omarchy.workspaces", "refresh"])
      } else {
        Quickshell.execDetached(["omarchy-notification-send", root.t("workspace.moveFailed")])
      }
      layoutRead.restart()
      Hyprland.refreshMonitors()
      Hyprland.refreshWorkspaces()
      Hyprland.refreshToplevels()
      reorderSettle.success = ok
      reorderSettle.restart()
    }
  }

  // Let the landing slide finish and the three IPC replies catch up before
  // releasing the held sections. No delegate ever displays the spare id.
  Timer {
    id: reorderSettle
    property bool success: false
    interval: Math.max(50, root.duration(180))
    onTriggered: {
      var path = root.reorderPath
      root.reorderPath = []
      root.reorderFinished(success ? path : [])
    }
  }

  // ---- workspace layouts --------------------------------------------------

  // { id: "dwindle" | "scrolling" | "floating" } for the sections, read as
  // Omarchy's bar reads them. Super + L rewrites a file in layoutDir, which
  // the unified filesystem watcher sees.
  property var layouts: ({})
  readonly property string layoutDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/workspace-layouts"
  readonly property string layoutIds: {
    if (!root.config.layoutIcons) return ""
    var ids = {}
    for (const win of root.dockWindows)
      if (win) win.sections.forEach(function(s) { ids[s.id] = true })
    return Object.keys(ids).join(" ")
  }
  onLayoutIdsChanged: layoutRead.restart()

  Timer {
    id: layoutRead
    interval: 150
    onTriggered: {
      if (!root.layoutIds) return
      if (layoutProc.running) { restart(); return }
      layoutProc.command = Model.boundedCommand(["sh", "-c", "for id; do echo \"$id $(omarchy-hyprland-workspace-layout-current \"$id\")\"; done", "sh"]
        .concat(root.layoutIds.split(" ")), 65536, 5)
      layoutProc.running = true
    }
  }
  Process {
    id: layoutProc
    stdout: StdioCollector { onStreamFinished: root.layouts = Model.parseLayouts(this.text) }
  }

  // Bind pins, icons and labels to the current entry even when the key stays put.
  function entry(key) {
    return appCatalog.entry(key)
  }

  IconSet {
    id: iconSet
    appLibrary: root.appLibrary
    iconSet: root.config.iconSet
    enabled: settings.loaded
    watchRevisionFile: fsWatch.fallback || (fsWatch.ready && !root.fsWatchOk)
  }
  readonly property var iconSets: iconSet.sets
  function glyphSource(name) { return iconSet.glyphSource(name) }

  function iconFor(key) {
    var e = root.entry(key)
    var src = iconSet.appIconSource(Model.iconNames(e && e.icon ? e.icon : "", key))
    return e && e.revision && src.startsWith("file://")
      ? src + (src.includes("?") ? "&" : "?") + "entry=" + e.revision : src
  }

  // ---- attention ----------------------------------------------------------

  // One timer for the next settled request or pulse expiry across all docks.
  property var attentionState: ({ requests: {}, urgent: {}, nextAt: 0 })
  readonly property var urgent: attentionState.urgent

  function refreshAttention(event, data) {
    var now = Date.now()
    var next = Model.updateAttention(root.attentionState, root.windows, now, event, data)
    if (next === root.attentionState) return
    var reschedule = next.nextAt !== root.attentionState.nextAt || !attentionTimer.running
    root.attentionState = next
    if (!next.nextAt) attentionTimer.stop()
    else if (reschedule) {
      attentionTimer.interval = Math.max(1, next.nextAt - now)
      attentionTimer.restart()
    }
  }

  Timer { id: attentionTimer; onTriggered: root.refreshAttention() }

  function itemsUrgent(items) {
    return Model.itemsUrgent(items, root.urgent)
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "urgent" || event.name === "activewindowv2" || event.name === "closewindow") {
        root.refreshAttention(event.name, event.data)
      } else if (event.name === "activespecial" || event.name === "activespecialv2" || event.name === "dpms") {
        Hyprland.refreshMonitors()
      } else if (event.name === "configreloaded") {
        root._lastBlurSig = ""
        root.applyBlur()
        root._lastSettingsRule = ""
        root.applySettingsRule()
        // Workspaces with no layout of their own follow Hyprland's.
        if (root.config.layoutIcons) layoutRead.restart()
      }
      // Only smart auto-hide needs fresh window places. Minimized windows also
      // need fresh tags on moves. Wayland already publishes titles.
      if (root.config.autohide === "smart" && root.placeEvents.indexOf(event.name) >= 0) {
        placeRefresh.restart()
      } else if (event.name === "movewindowv2" || event.name === "closewindow") {
        var data = String(event.data || "")
        if (root.minimizedWindows.length > 0 || data.indexOf(Model.MINIMIZED_WORKSPACE) >= 0)
          placeRefresh.restart()
      }
      // Resume the short polling interval without spawning a scanner on every focus change.
      if (root.agentService && root.agentService._procIdleStep && root.activityEvents.indexOf(event.name) >= 0)
        root.agentService._procIdleStep = 0
    }
  }

  readonly property var placeEvents: ["openwindow", "closewindow", "movewindowv2", "changefloatingmode",
    "fullscreen", "workspacev2", "activewindowv2", "moveworkspacev2"]
  readonly property var activityEvents: ["openwindow", "closewindow", "activewindowv2", "workspacev2"]
  Timer { id: placeRefresh; interval: 120; onTriggered: Hyprland.refreshToplevels() }

  // ---- blur ---------------------------------------------------------------

  // The card and overlay share the alpha cutoff. A dock with reserved space
  // sits over the wallpaper, but a wide blur can still pick up a nearby
  // window and leave a contrasting rim at the rounded corners. Use Hyprland's
  // background blur for that card alone. Menus and auto-hidden docks can
  // cover windows and should continue to blur what's underneath.
  //
  // Omarchy 4.6 turns Hyprland's blur off and back on only through its
  // glassy toggles, so with its own dock off and a clear bar nothing blurs.
  // Load that glass only when Hyprland's blur is currently off, after every
  // config reload too, so custom user or theme blur settings stay intact.
  // It leaves blur off where the session renders on the CPU.
  readonly property bool blurWanted: config.blur && Model.hasBackground(config)
  readonly property real blurAlpha: Model.blurIgnoreAlpha(root.fill.a)
  readonly property bool blurWallpaper: blurWanted && config.autohide === "off"
  readonly property string blurSignature: blurWanted + ":" + blurAlpha + ":" + blurWallpaper
  onBlurSignatureChanged: blurDebounce.restart()
  property string _lastBlurSig: ""
  function applyBlur() {
    if (!settings.loaded) return
    var sig = root.blurSignature
    if (sig === root._lastBlurSig) return
    root._lastBlurSig = sig
    Quickshell.execDetached(["hyprctl", "eval",
      (root.blurWanted
        ? "pcall(function() if not (hl.get_config and hl.get_config(\"decoration.blur.enabled\")) then require(\"default.hypr.glass\")() end end) "
        : "")
      + "if _G.spacedock_blur_sig ~= \"" + sig + "\" then "
      + "if _G.spacedock_blur_rule then _G.spacedock_blur_rule:set_enabled(false) end "
      + "_G.spacedock_blur_rule = hl.layer_rule({ match = { namespace = \"^spacedock(-overlay)?$\" }, blur = " + root.blurWanted
      + ", blur_popups = " + root.blurWanted + ", ignore_alpha = " + root.blurAlpha + " }) "
      + "local xray = " + root.blurWallpaper + " "
      + "if _G.spacedock_xray_rule then _G.spacedock_xray_rule:set_enabled(xray) "
      + "elseif xray then _G.spacedock_xray_rule = hl.layer_rule({ match = { namespace = \"^spacedock$\" }, xray = true }) end "
      + "_G.spacedock_blur_sig = \"" + sig + "\" end"])
  }
  Timer { id: blurDebounce; interval: 120; onTriggered: root.applyBlur() }
  readonly property string settingsTitle: root.t("menu.settings")
  property string _lastSettingsRule: ""
  onSettingsTitleChanged: applySettingsRule()
  function applySettingsRule() {
    var lua = Model.settingsWindowRule(root.settingsTitle)
    if (!lua || lua === root._lastSettingsRule) return
    root._lastSettingsRule = lua
    Quickshell.execDetached(["hyprctl", "eval", lua])
  }
  Component.onCompleted: {
    if (settings.loaded) blurDebounce.restart()
    applySettingsRule()
    backdropRead.restart()
  }

  // ---- contrast -----------------------------------------------------------

  // The dock is see-through, so its text and accents are read against its
  // fill laid over the wallpaper's tone under it, and nudged lighter or
  // darker where a theme's own colour would not read there.
  readonly property color fill: {
    var c = root.config
    var base = c.background === "bar" ? Commons.Color.bar.background
      : c.background === "black" ? Qt.rgba(0, 0, 0, 1)
      : c.background === "accent" ? Qt.tint(Commons.Color.popups.background, Util.alpha(Commons.Color.accent, 0.22))
      : c.background === "none" ? Qt.rgba(0, 0, 0, 0)
      : Commons.Color.popups.background
    return Qt.rgba(base.r, base.g, base.b, base.a * c.opacity / 100)
  }
  // The theme's background until the wallpaper is sampled, and for a video.
  property color wallpaperTone: Commons.Color.background
  readonly property var backdrop: Model.over(root.fill, root.wallpaperTone)
  readonly property color borderColor: {
    var b = Model.dockBorder(root.fill, root.wallpaperTone)
    return Qt.rgba(b.r, b.g, b.b, b.a)
  }
  readonly property color dividerColor: {
    var d = Model.dockDivider(root.backdrop)
    return Qt.rgba(d.r, d.g, d.b, d.a)
  }
  readonly property color activeDividerColor: {
    var d = Model.dockDivider(Model.over(Style.selectedAccentFill, root.backdrop))
    return Qt.rgba(d.r, d.g, d.b, d.a)
  }
  readonly property color standaloneDividerColor: {
    if (Model.hasBackground(root.config)) return root.dividerColor
    var d = Model.dockDivider(root.workspaceInk.surface)
    return Qt.rgba(d.r, d.g, d.b, d.a)
  }
  // Without a dock card, give just the current workspace a tinted surface.
  // Its label and running marks sit on that surface, not on the wallpaper.
  readonly property color workspaceFill: {
    var c = Model.workspacePill(Util.alpha(Qt.tint(Commons.Color.popups.background,
      Util.alpha(Commons.Color.accent, 0.09)), 0.54), root.backdrop)
    return Qt.rgba(c.r, c.g, c.b, c.a)
  }
  readonly property QtObject workspaceInk: QtObject {
    readonly property var surface: Model.over(root.workspaceFill, root.backdrop)
    readonly property color text: root.readable(Commons.Color.foreground, surface, 4.5)
    readonly property color accent: root.readable(Commons.Color.accent, surface, 4.5)
    readonly property color warning: root.readable(Commons.Color.warning, surface, 4.5)
  }
  function readable(c, bg, ratio) {
    var r = Model.readable(c, bg, ratio)
    return Qt.rgba(r.r, r.g, r.b, c.a)
  }
  readonly property QtObject ink: QtObject {
    // Text 4.5:1 and marks 3:1, as WCAG asks; the accent also sits on the
    // active workspace's accent-tinted highlight, so it is read against that.
    readonly property color text: root.readable(Commons.Color.bar.text, root.backdrop, 4.5)
    readonly property color accent: root.readable(Commons.Color.accent, Model.over(Style.selectedAccentFill, root.backdrop), 3)
    readonly property color warning: root.readable(Commons.Color.warning, root.backdrop, 3)
  }

  // Unified filesystem watcher: watches Omarchy's state dir, workspace layouts
  // (when enabled), XDG applications, stacks and the visible level of
  // each folder popup in one inotifywait process.
  signal folderDirty(string dir)
  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/omarchy/current"
  property bool backdropAgain: false
  readonly property bool fsWatchOk: fsWatch.ready && !fsWatch.missing.includes(stateDir)
  readonly property var unwatchedDirs: fsWatch.missing
  function watchRestoredFolder(dir) {
    if (fsWatch.ready && fsWatch.missing.includes(dir)) fsWatch.restart(dir)
  }
  readonly property var openFolderDirs: {
    var dirs = null
    for (const win of root.dockWindows) {
      var icon = win && win.openFolderItem
      if (!icon) continue
      if (!dirs) dirs = Object.create(null)
      dirs[(icon.nestedPath || icon.path).replace(/\/+$/, "") || "/"] = true
    }
    return dirs ? Object.keys(dirs) : []
  }
  readonly property var watchedDirs: {
    var seen = Object.create(null)
    var out = []
    function add(path) {
      if (!path) return
      var p = path.replace(/\/+$/, "") || "/"
      if (!seen[p]) { seen[p] = true; out.push(p) }
    }
    add(root.stateDir)
    if (root.config.layoutIcons) add(root.layoutDir)
    var list = (root.config.folders || []).concat(root.driveFolders || [])
    for (let i = 0; i < list.length; i++) {
      if (list[i].display === "stack") add(root.expandPath(list[i].path))
    }
    root.openFolderDirs.forEach(add)
    appCatalog.watchDirectories.forEach(add)
    return out
  }

  function sampleBackdrop() {
    if (backdropProc.running) { root.backdropAgain = true; return }
    backdropProc.running = true
  }
  Timer {
    id: backdropRead
    interval: 25
    onTriggered: root.sampleBackdrop()
  }
  Process {
    id: backdropProc
    command: ["/usr/bin/timeout", "-k", "1", "6", "bash", decodeURIComponent(Qt.resolvedUrl("scripts/backdrop.sh").toString().replace(/^file:\/\//, "")),
      String(Quickshell.screens.length ? Quickshell.screens[0].width : 1920),
      String(Quickshell.screens.length ? Quickshell.screens[0].height : 1080), root.position]
    stdout: StdioCollector {
      id: backdropOut
      onStreamFinished: {
        var m = String(backdropOut.text || "").match(/^(\d+) (\d+) (\d+)/)
        root.wallpaperTone = m ? Qt.rgba(m[1] / 255, m[2] / 255, m[3] / 255, 1) : Commons.Color.background
      }
    }
    onExited: if (root.backdropAgain) { root.backdropAgain = false; root.sampleBackdrop() }
  }
  FolderWatch {
    id: fsWatch
    active: settings.loaded
    directories: root.watchedDirs
    // Let onInstalled collect all directories from this watch first.
    onReadyChanged: if (ready) Qt.callLater(appCatalog.watchReady)
    stateDir: root.stateDir
    layoutDir: root.config.layoutIcons ? root.layoutDir : ""
    onInstalled: function(dir, replaced) {
      root.folderDirty(dir)
      if (!replaced) return
      if (dir === root.stateDir) {
        themeColorsFile.reload()
        backdropRead.restart()
        iconSet.notifyRevision()
      }
      if (dir === root.layoutDir && root.config.layoutIcons) layoutRead.restart()
      // MOVE_SELF can arrive even without an event from the XDG parent.
      // Reconcile those apps once, without restarting the new watch.
      if (appCatalog.directories.includes(dir)) appCatalog.replaced[dir] = true
    }
    onChanged: function(full) {
      appCatalog.changed(full)
      if (full.indexOf(root.stateDir + "/") === 0) {
        const name = full.slice(root.stateDir.length + 1)
        if (name === "background") backdropRead.restart()
        else if (name === "theme" || name === "theme.generation") { themeColorsFile.reload(); backdropRead.restart() }
        else if (name === "icons.revision") iconSet.notifyRevision()
      } else if (root.config.layoutIcons && full.indexOf(root.layoutDir + "/") === 0) {
        layoutRead.restart()
      }
      var slash = full.lastIndexOf("/")
      if (slash >= 0) root.folderDirty(full.slice(0, slash) || "/")
    }
  }
  Connections {
    target: Commons.Color
    function onBackgroundChanged() {
      // Drop the previous theme's wallpaper tone right away so light-to-dark
      // switches never leave dark text on a dark dock while magick runs.
      root.wallpaperTone = Commons.Color.background
      themeColorsFile.reload()
      backdropRead.restart()
    }
  }
  // Fall back to polling until inotifywait confirms the state watch.
  Timer {
    interval: 60000
    running: !root.fsWatchOk && root.displayAwake
    repeat: true
    onTriggered: root.sampleBackdrop()
  }

  function nameFor(key) {
    var e = root.entry(key)
    return e && e.name ? e.name : key
  }

  onWindowsChanged: {
    if (root.pinRoutes && root.pinRoutes.size) root.syncPinMoves()
    // Also catch focus or closure when the Wayland model updates first.
    if (root.attentionState.focus || Object.keys(root.attentionState.requests).length) root.refreshAttention()
  }

  Loader {
    id: agentLoader
    readonly property bool wanted: settings.loaded && (root.config.agentStatus || root.config.agentIcons)
    function load() { setSource(Qt.resolvedUrl("AgentService.qml"), { dock: root }) }
    onWantedChanged: if (wanted) load(); else setSource("")
    Component.onCompleted: if (wanted && !source.toString()) load()
  }
  readonly property var agentService: agentLoader.item
  function agentSummary(windows) {
    return root.agentService ? root.agentService.agentSummary(windows) : Model.EMPTY_AGENT
  }
  function agentState(windows) { return root.agentService ? root.agentService.agentState(windows) : "" }
  function itemsAgentState(items) { return root.agentService ? root.agentService.itemsAgentState(items) : "" }
  function openAgentRow(row, owner, ws) {
    if (root.agentService) root.agentService.openAgentRow(row, owner, ws)
  }
  function reportAgent(session, state, pids) {
    if (root.agentService) root.agentService.reportAgent(session, state, pids)
  }
  // The agent's launcher icon, drawn by the icon set in use.
  function agentLogo(agent) {
    return agent ? iconSet.appIconSource(["omarchy-agent-" + agent]) : ""
  }

  // ---- actions ------------------------------------------------------------

  function goTo(ws) {
    if (!Model.canVisit(ws)) return false
    if (root.agentService) root.agentService.pendingAgentAction = null
    if (Number(ws) !== root.activeWs) Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + Number(ws) + "\" })")
    return true
  }

  function launch(key) {
    var e = root.entry(key)
    if (!e) return
    if (root.agentService) root.agentService.pendingAgentAction = null
    // Both sources supply the no-file argv. Pass it straight to the TUI
    // launcher, even when AppLibrary still has the old command.
    if (e.runInTerminal && e.command.length) {
      Util.execArgv(["omarchy-launch-tui"].concat(Array.from(e.command)))
      return
    }
    var original = DesktopEntries.byId(key)
    if (e.revision && (!original || original.runInTerminal || !root.appLibrary))
      Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", e.id + ".desktop"])
    else if (root.appLibrary) root.appLibrary.launch(e.id, e.name)
    else e.execute()
  }

  function focusWindow(w) {
    if (!w) return
    if (root.agentService) root.agentService.pendingAgentAction = null
    if (!/^0x[0-9a-f]+$/i.test(w.address)) { w.toplevel.activate(); return }
    Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + w.address + "\" })")
    Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", window = \"address:" + w.address + "\" })")
  }

  // ---- minimize / restore -------------------------------------------------

  property var pendingNoAnimUnsets: []

  function scheduleNoAnimUnset(address) {
    if (pendingNoAnimUnsets.indexOf(address) < 0)
      pendingNoAnimUnsets = pendingNoAnimUnsets.concat([address])
    noAnimUnsetTimer.restart()
  }

  function flushNoAnimUnsets() {
    noAnimUnsetTimer.stop()
    var addresses = pendingNoAnimUnsets
    pendingNoAnimUnsets = []
    for (var i = 0; i < addresses.length; i++)
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"unset\", window = \"address:" + addresses[i] + "\" })")
  }

  // Flush pending no_anim resets on reload or unload so no window is ever
  // left with animations stuck off.
  Component.onDestruction: flushNoAnimUnsets()

  Timer {
    id: noAnimUnsetTimer
    interval: 400
    repeat: false
    onTriggered: root.flushNoAnimUnsets()
  }

  function minimizeWindow(w) {
    if (!w || !/^0x[0-9a-f]+$/i.test(w.address) || !Model.canVisit(w.ws)) return
    if (root.agentService) root.agentService.pendingAgentAction = null
    var target = "window = \"address:" + w.address + "\""
    var originTag = "omarchy-minimized-from-" + Number(w.ws)
    var oldTags = Model.minimizedOriginTags(w.tags)
    for (var i = 0; i < oldTags.length; i++) {
      if (oldTags[i] !== originTag)
        Hyprland.dispatch("hl.dsp.window.tag({ tag = \"-" + oldTags[i] + "\", " + target + " })")
    }
    Hyprland.dispatch("hl.dsp.window.tag({ tag = \"+" + originTag + "\", " + target + " })")
    Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + Model.MINIMIZED_WORKSPACE + "\", follow = false, " + target + " })")
    // Focus would otherwise follow the minimized window onto special:minimized.
    if (Number(w.ws) === root.activeWs)
      Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + Number(w.ws) + "\" })")
    placeRefresh.restart()
  }

  function minimizeActiveWindow() {
    var focused = root.windows.find(function(w) { return w.focused })
    if (focused) root.minimizeWindow(focused)
  }

  function restoreMinimized(w, targetWs) {
    var live = Model.liveMinimized(w, root.minimizedWindows)
    if (!live) return
    var ws = Model.canVisit(targetWs) ? Number(targetWs) : root.activeWs
    if (!Model.canVisit(ws)) return
    if (root.agentService) root.agentService.pendingAgentAction = null
    // Activating a window while it is still on special:minimized would
    // expose the whole workspace. Only move a verified, addressable window.
    if (!/^0x[0-9a-f]+$/i.test(live.address)) return
    var target = "window = \"address:" + live.address + "\""
    Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"1\", " + target + " })")
    Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + ws + "\", follow = false, " + target + " })")
    scheduleNoAnimUnset(live.address)
    var oldTags = Model.minimizedOriginTags(live.tags)
    for (var i = 0; i < oldTags.length; i++)
      Hyprland.dispatch("hl.dsp.window.tag({ tag = \"-" + oldTags[i] + "\", " + target + " })")
    Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
    Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })")
    placeRefresh.restart()
  }

  function closeMinimized(w) {
    var live = Model.liveMinimized(w, root.minimizedWindows)
    if (live && live.toplevel) live.toplevel.close()
  }

  // An app in a section: its window there, else a window minimized from that
  // workspace, else its window on another one, else any minimized window of
  // it, else it starts there.
  // shortcut: the app opens on whichever workspace is in front when its window maps; launch through an exec rule if slow starters land elsewhere.
  function activateInSection(item, ws) {
    if (item.windows.length) { root.focusWindow(Model.nextWindow(item.windows)); return }
    var reach = Model.pinReach(item, ws, root.windows, root.minimizedWindows, root.activeWs)
    if (reach.minimized) { root.restoreMinimized(reach.minimized, ws); return }
    if (reach.away.length) { root.focusWindow(Model.nextWindow(reach.away)); return }
    if (root.goTo(ws)) root.launch(item.key)
  }

  // An app on the shelf starts here, even with a window open: the sections
  // lead to those. A minimized one comes back first, since a single-window
  // app raising it itself would expose the whole minimized workspace.
  function activateOnShelf(item) {
    var minimized = Model.minimizedMatch(root.minimizedWindows, item.key, -1, root.activeWs)
    if (minimized) { root.restoreMinimized(minimized, root.activeWs); return }
    root.launch(item.key)
  }

  // A workspace's pins with no window anywhere. An app open elsewhere stays
  // there: starting a single-window one would pull the user after it.
  function missingPins(section) {
    var open = root.windows.concat(root.minimizedWindows)
    return section.items.filter(function(item) {
      return item.pinned && !open.some(function(w) { return w.key === item.key })
    })
  }

  function startPins(section) {
    if (root.goTo(section.id)) root.missingPins(section).forEach(function(item) { root.launch(item.key) })
  }

  // Go to a workspace; an empty one also starts its pins if set to.
  function activateSpace(section) {
    if (root.config.workspaceLaunch === "single" && !section.running) root.startPins(section)
    else root.goTo(section.id)
  }

  // Bring a window from another workspace to this one, and focus it.
  function bringWindow(w, ws) {
    root.moveWindows([w], ws)
    root.focusWindow(w)
  }

  // A drop may follow its windows: the focused one, else the last to move.
  function moveWindows(list, ws, dropped) {
    if (!Model.isSpaceId(ws)) return
    var lead = dropped ? list.find(function(w) { return w.focused }) || list[list.length - 1] : null
    list.forEach(function(w) {
      var follow = w === lead ? "(spacedock_ctrl or false) ~= " + root.config.dragFollow : "false"
      if (/^0x[0-9a-f]+$/i.test(w.address))
        Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + ws + "\", follow = " + follow + ", window = \"address:" + w.address + "\" })")
    })
  }

  // The dock never has keyboard focus, so Qt cannot see Ctrl. Hyprland notes
  // it at release, as the windows only move once the pin is saved.
  function readCtrl() {
    Hyprland.dispatch("function() spacedock_ctrl = hl.is_key_down and (hl.is_key_down(\"Control_L\") or hl.is_key_down(\"Control_R\")) end")
  }

  // Keep uncommitted drops separate from dispatched moves still waiting
  // for the window model. Neither may race a whole-workspace rotation.
  property var pendingMoves: Object.create(null)
  property var pinRoutes: new Map()
  Timer { id: pinTimeout; onTriggered: root.syncPinMoves() }

  function syncPinMoves(move) {
    if (!move && !root.pinRoutes.size) return
    var now = Date.now()
    var next = Model.trackPinMoves(root.windows, root.pinRoutes, now, move)
    root.pinRoutes = next.routes
    if (next.nextAt) {
      pinTimeout.interval = Math.max(1, next.nextAt - now)
      pinTimeout.restart()
    } else pinTimeout.stop()
    if (next.send.length) root.moveWindows(next.send, move.target, true)
  }

  function rejectPinMoves() {
    var pending = root.pendingMoves
    root.pendingMoves = Object.create(null)
    for (const key in pending) {
      const move = pending[key].confirmed
      if (move && root.pinnedAt(key) === move.target) root.syncPinMoves(move)
    }
  }

  function savePin(key, pins, fromWs, target) {
    var state = root.pendingMoves[key] || { latest: null, confirmed: null }
    root.syncPinMoves()
    var move = Model.pinMove(key, fromWs, String(target), root.windows, state.latest, root.pinRoutes)
    if (!state.latest && !move.sources.size) return root.setPins(pins)
    if (!root.setPins(pins, function(saved) {
      if (root.pendingMoves[key] !== state) return
      // A newer drag can be queued in a separate save. Retain the last
      // committed action until that save succeeds or rolls back.
      if (Model.pinTarget(saved.pins, key) === move.target) state.confirmed = move
      if (state.latest !== move) return
      delete root.pendingMoves[key]
      if (state.confirmed === move && root.pinnedAt(key) === move.target) root.syncPinMoves(move)
    })) return false
    state.latest = move
    root.pendingMoves[key] = state
    return true
  }

  function drop(key, fromWs, target) {
    var current = Model.pinTarget(root.pins, key)
    if (target && target !== Model.SHELF && !Model.isSpaceId(target)) return
    if (target === "" && !current) return
    if (target === String(fromWs) && current === target) return
    return root.savePin(key, Model.placePin(root.pins, key, target), fromWs, target)
  }

  function pinnedAt(key) {
    return Model.pinTarget(root.pins, key)
  }

  // index counts the pins shown in target (uninstalled ones are hidden); -1
  // or missing puts the app at the end.
  function pin(key, target, index) {
    if (target && target !== Model.SHELF && !Model.isSpaceId(target)) return
    var shown = root.shownPins[target] || []
    var at = index >= 0 && index < shown.length ? (root.pins[target] || []).indexOf(shown[index]) : -1
    root.savePin(key, Model.placePin(root.pins, key, target, at), -1, target)
  }

  function quit(item, ws) {
    Model.liveWindows(item.windows, root.windows, item.key, ws).forEach(function(w) {
      if (w.toplevel) w.toplevel.close()
    })
  }

  function openMenu() {
    Quickshell.execDetached(["omarchy-menu", "toggle", "root"])
  }

  // The apps button: the menu or Omarchy's app launcher, as set.
  function openApps() {
    if (root.config.menuButton === "grid") appGrid.toggle()
    else root.openMenu()
  }

  // Hyprland dispatches this directly, even with omarchy.dock disabled.
  // Users choose the keys in their own bindings.lua.
  GlobalShortcut {
    appid: "spacedock"
    name: "apps"
    description: root.t("settings.option.grid")
    onPressed: appGrid.toggle()
  }

  AppGridHost {
    id: appGrid
    dock: root
    catalog: appCatalog
    omarchyPath: root.omarchyPath
  }

  // A removed output can lose its name before the window is destroyed.
  // Use the live delegates for both screen routing and popup state.
  readonly property alias dockWindows: docks.instances

  // DPMS changes need not produce a socket event. A sleeping display must
  // still be able to wake after its preview (and preview timer) closed.
  Timer {
    id: monitorRefresh
    interval: 1000
    repeat: true
    running: root.sessionLocked || root.dockWindows.some(w => w && (w.outputOff || w.menuOpen || w.folderOpen))
    onTriggered: Hyprland.refreshMonitors()
  }

  // An app dragged out of the grid (screen-local point): the dock on that
  // screen opens room for it where it would land, the others let go.
  function gridDragMove(screen, x, y) {
    for (const w of root.dockWindows) {
      if (screen && w.modelData === screen) w.gridMove(w.fromScreen(x, y))
      else w.gridEnd()
    }
  }
  function gridDragEnd() {
    for (const w of root.dockWindows) w.gridEnd()
  }
  // Dropped, it is pinned where its room opened: a section, the shelf, else
  // not at all.
  function dropFromGrid(screen, x, y, key) {
    if (!screen || !key) return
    const w = root.dockWindows.find(w => w.modelData === screen)
    if (w) w.gridDrop(w.fromScreen(x, y), key)
  }

  function expandPath(path) {
    return String(path).replace(/^~(?=\/|$)/, Quickshell.env("HOME"))
  }

  function openFolder(folder) {
    Quickshell.execDetached(["xdg-open", root.expandPath(folder.path)])
  }

  readonly property string cacheDir: {
    var path = Quickshell.env("XDG_CACHE_HOME") || ""
    return path[0] === "/" ? path : Quickshell.env("HOME") + "/.cache"
  }
  readonly property string thumbDir: cacheDir + "/spacedock/thumbs/"
  readonly property string previewScript: decodeURIComponent(Qt.resolvedUrl("scripts/previews.py").toString().replace(/^file:\/\//, ""))

  // Pass the directory once. Even a deep path and 120 long names fit in argv.
  function thumbCommand(folder, entries) {
    var args = []
    for (var i = 0; i < entries.length; i++) {
      var e = entries[i]
      var kind = Model.thumbKind(e)
      if (kind && e.key && !root.thumbs[e.key]) args.push(e.name, e.key, kind)
    }
    return Model.previewCommand(root.previewScript, folder, args, false)
  }

  // Files with no thumbnail and folders are drawn as Omarchy's Files draws
  // them, in the theme's colors.toml. Built as SVG data URLs so drags and
  // Quick Look can take them like any picture.
  readonly property string themeDir: root.stateDir + "/theme"
  property var themeColors: ({})
  BoundedFile {
    id: themeColorsFile
    path: root.themeDir + "/colors.toml"
    onSnapshot: function(contents) { root.themeColors = Model.parseThemeColors(contents) }
  }
  function css(c) {
    return "rgb(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ")"
  }
  // Square on Omarchy's default, softly rounded on themes that round windows.
  readonly property real artRadius: Math.min(10, Style.cornerRadius)
  // Fitted to the folder popups' card (Model.fitPalette), so folders and
  // file cards stand off it on any theme.
  readonly property var artPalette: Model.fitPalette(root.basePalette, Commons.Color.popups.background)
  readonly property var basePalette: {
    var c = root.themeColors
    var fg = Commons.Color.foreground, bg = Commons.Color.background
    return {
      background: root.css(bg),
      foreground: root.css(fg),
      lighter: c.lighter_background || root.css(Qt.tint(bg, Qt.rgba(fg.r, fg.g, fg.b, 0.12))),
      dark: c.dark_background || root.css(Qt.darker(bg, 1.3)),
      muted: c.muted || root.css(Commons.Color.muted),
      accent: root.css(Commons.Color.accent),
      colors: c,
      radius: root.artRadius,
      font: Style.font.family
    }
  }
  function svgSource(svg) {
    return "data:image/svg+xml;utf8," + encodeURIComponent(svg)
  }
  // On the dock (`raised`) the paper is lighter, or it sinks into the dock.
  // Fitted to what shows through the dock.
  readonly property var raisedPalette: {
    var fg = Commons.Color.foreground
    return Model.fitPalette(Object.assign({}, root.basePalette, { lighter: root.css(Qt.tint(Commons.Color.background, Qt.rgba(fg.r, fg.g, fg.b, 0.3))) }), root.backdrop)
  }
  // Flat dock icons (drives and tailnet machines) fill in the accent
  // right on the dock, so their accent and cut-out glyph fit the dock backdrop.
  readonly property var solidPalette: Model.fitSolidPalette(root.basePalette, root.backdrop)
  readonly property var iconPalette: Model.dockIconPalette(root.basePalette, iconSet.roles, root.backdrop)

  // Memoize generated SVG data URLs per palette revision so large folders and
  // repeated icon evaluations avoid regenerating SVGs and running WCAG searches.
  property int _artGen: 0
  readonly property var _svgStore: ({ map: {}, count: 0, gen: 0 })
  onArtPaletteChanged: _artGen++
  onRaisedPaletteChanged: _artGen++
  onSolidPaletteChanged: _artGen++
  onIconPaletteChanged: _artGen++
  onThemeColorsChanged: _artGen++
  onBackdropChanged: _artGen++
  function _cachedSvg(cacheKey, build) {
    var gen = root._artGen
    var store = root._svgStore
    if (store.gen !== gen || store.count >= 256) {
      store.map = {}
      store.count = 0
      store.gen = gen
    }
    var hit = store.map[cacheKey]
    if (hit !== undefined) return hit
    var val = root.svgSource(build())
    store.map[cacheKey] = val
    store.count++
    return val
  }

  function kindIconSource(entry, raised) {
    if (raised && entry.dir) return root.folderIconSource("folder")
    var kind = Model.fileKind(entry)
    var ext = entry.dir ? "" : entry.ext
    var pal = raised ? root.raisedPalette : root.artPalette
    if (kind === "audio") return root.svgSource(Model.kindArt(kind, ext, String(entry.name || ""), pal))
    var ck = "k|" + (raised ? "1" : "0") + "|" + kind + "|" + ext
    return root._cachedSvg(ck, function() { return Model.kindArt(kind, ext, "", pal) })
  }
  // A folder's own icon on the dock, from its freedesktop name.
  function folderIconSource(icon) {
    var key = String(icon || "folder")
    var pal = key === Model.DRIVE_ICON ? root.solidPalette : root.iconPalette
    return root._cachedSvg("f|" + key, function() {
      if (key === Model.DRIVE_ICON) return Model.driveArt(pal)
      return Model.folderArt(Model.placeGlyph(key), pal, true)
    })
  }

  // A tailnet machine on the dock, in the same paper as a folder there.
  function deviceIconSource(os) {
    var pal = root.solidPalette
    var key = String(os || "")
    var font = Style.font.family
    return root._cachedSvg("d|" + key + "|" + font, function() {
      return Model.deviceArt(Model.osGlyph(key), Object.assign({ glyphFont: font }, pal))
    })
  }

  function layoutMarkSource(mode, fallbackColor, standalone) {
    var m = String(mode || "")
    var surface = standalone ? root.workspaceInk.surface : root.backdrop
    var color = Model.layoutColor(m, root.themeColors, surface) || root.css(fallbackColor)
    return root._cachedSvg("l|" + m + "|" + color, function() { return Model.layoutMark(m, color) })
  }

  // { key: true } of the thumbnails that are ready, gathered in batches so
  // a folder full of cached ones updates the views once.
  property var thumbs: ({})
  property var thumbsPending: []
  function thumbReady(key) {
    root.thumbsPending.push(key)
    if (!thumbsFlush.running) thumbsFlush.start()
  }
  Timer {
    id: thumbsFlush
    interval: 80
    onTriggered: {
      var next = Object.assign({}, root.thumbs)
      root.thumbsPending.forEach(function(k) { next[k] = true })
      root.thumbsPending = []
      // Persistent hits come from the next scan. Bound the in-session index.
      var keys = Object.keys(next)
      for (var i = 0; i < keys.length - 2048; ++i) delete next[keys[i]]
      root.thumbs = next
    }
  }

  // The scanner only supplies a desktop thumbnail after checking its metadata.
  function thumbSource(entry) {
    // A verified desktop hit supersedes an in-session local hit that may have been evicted.
    if (entry.thumb && entry.thumb !== "local") return Model.fileUrl(root.cacheDir + "/thumbnails/" + entry.thumb) + "?v=" + entry.key
    if (entry.key && (entry.thumb === "local" || root.thumbs[entry.key])) return Model.fileUrl(root.thumbDir + entry.key + ".png")
    return ""
  }

  // For a drag's picture.
  function fileIconSource(entry) {
    return root.thumbSource(entry) || root.kindIconSource(entry)
  }

  // ---- dropping files ----------------------------------------------------

  property var _dropComp: null
  function probeDrop(key, paths, ws) {
    var entry = root.entry(key)
    if (!entry || !paths.length) return null
    if (!root._dropComp) root._dropComp = Qt.createComponent(Qt.resolvedUrl("AppDrop.qml"))
    if (root._dropComp.status !== Component.Ready) return null
    var id = entry.id
    var probe = root._dropComp.createObject(root, {
      appId: id, paths: paths, workspace: ws,
      appRevision: Qt.binding(function() { return appCatalog.entryRevision(id) }),
      activeWs: Qt.binding(function() { return root.activeWs }),
      goTo: function(target) { return root.goTo(target) }
    })
    if (probe) probe.finished.connect(function(ok) {
      if (!ok) Quickshell.execDetached(["omarchy-notification-send", root.t("drop.openFailed")])
    })
    return probe
  }

  function copyInto(folder, paths) {
    var script = decodeURIComponent(Qt.resolvedUrl("scripts/copy-into.sh").toString().replace(/^file:\/\//, ""))
    var dest = root.expandPath(folder.path)
    var args = ["bash", script, dest]
    if (folder.dev)
      args.push("--drive", folder.dev, folder.disk, folder.sequence || "", folder.mountId || "")
    copyProcess.createObject(root, { destination: dest }).submit(args.concat(paths))
  }
  Component {
    id: copyProcess
    LatestProcess {
      id: copy
      required property string destination
      stdout: StdioCollector { id: copyResult; waitForEnd: true }
      onDone: function(ok) {
        if (!ok) {
          const leftover = String(copyResult.text || "").trim()
          const partial = /^\.spacedock-[a-zA-Z0-9]{8}$/.test(leftover)
          const message = root.t(partial ? "drop.cleanupFailed" : "drop.copyFailed", partial ? leftover : undefined)
          Quickshell.execDetached(["omarchy-notification-send", message])
        }
        // The icon may already be gone. Notify only surviving subscribers.
        root.folderDirty(copy.destination.replace(/\/+$/, "") || "/")
        copy.destroy()
      }
    }
  }

  function openPath(path) {
    Quickshell.execDetached(["xdg-open", path])
  }

  QtObject {
    id: emptyTrash
    readonly property int count: -1
    readonly property int revision: 0
    readonly property bool current: false
    readonly property var ticket: null
    readonly property bool busy: false
    readonly property bool recoveryIncomplete: false
    readonly property string icon: ""
    function open() {}
    function prepare() {}
    function move() { return false }
    function empty() {}
  }
  Loader {
    id: trashLoader
    readonly property bool wanted: root.config.trash
    function load() { setSource(Qt.resolvedUrl("Trash.qml"), { dock: root }) }
    onWantedChanged: if (wanted) load(); else setSource("")
    Component.onCompleted: if (wanted && !source.toString()) load()
  }
  readonly property var trash: trashLoader.item || emptyTrash

  // ---- drives --------------------------------------------------------------

  // Mounted filesystems of plugged-in disks (Model.parseDrives), as folders
  // with the shared options. Omarchy mounts them; the mount table changing
  // reads the disks again.
  property var drives: []
  property string _lastDriveJson: ""
  readonly property var driveFolders: root.config.drives ? root.drives.map(function(d) {
    return Object.assign({ icon: Model.DRIVE_ICON }, root.config.driveFolder, d)
  }) : []
  LatestProcess {
    id: driveProc
    stdout: StdioCollector { id: driveOut }
    onDone: function(ok) {
      if (!root.config.drives) return
      var txt = driveOut.text
      if (ok && txt && txt === root._lastDriveJson) return
      var next = ok ? Model.parseDrives(txt) : null
      if (next === null) {
        // Keep open popups on a failed read. A mount change may be the
        // last event, so give the system one more chance to settle.
        if (!driveRead.retrying && !driveRead.running) {
          driveRead.retrying = true
          driveRead.restart()
        }
        return
      }
      root._lastDriveJson = txt
      if (JSON.stringify(next) !== JSON.stringify(root.drives)) root.drives = next
    }
  }
  Process {
    running: root.config.drives
    command: ["findmnt", "--poll", "-n", "-o", "ACTION"]
    onRunningChanged: if (running) driveRead.schedule()
    stdout: SplitParser { onRead: driveRead.schedule() }
  }
  Timer {
    id: driveRead
    property bool retrying: false
    function schedule() { retrying = false; restart() }
    interval: retrying ? 1000 : 300
    onTriggered: if (root.config.drives)
      driveProc.submit(["/usr/bin/python3", "-BIS", decodeURIComponent(Qt.resolvedUrl("scripts/drives.py").toString().replace(/^file:\/\//, ""))])
  }

  // Unmounts the drive's disk, locks it if encrypted, powers it off; a
  // notification says whether it can be pulled out.
  function eject(drive) {
    Quickshell.execDetached(["/usr/bin/python3", "-BIS", decodeURIComponent(Qt.resolvedUrl("scripts/eject.py").toString().replace(/^file:\/\//, "")),
      drive.disk, drive.dev, drive.path, drive.sequence, root.t("drive.ejected", drive.name), root.t("drive.ejectFailed", drive.name)])
  }

  // name: "sort", "view" or "display", for every drive.
  function setDriveOption(name, value) {
    root.writeConfig(function(raw) {
      var source = settings.value.driveFolder
      raw.driveFolder = Object.assign(Object.create(null),
        source && typeof source === "object" && !Array.isArray(source) ? source : {})
      raw.driveFolder[name] = value
    })
  }

  // ---- tailnet -------------------------------------------------------------

  // The tailnet's online machines while Tailscale runs (Model.parseTailnet).
  // Queries tailscaled's local Unix socket directly when available (fast, no
  // Go CLI startup) and falls back to `tailscale status --json`.
  property var tailnet: ({ devices: [], fileSharing: false })
  readonly property bool tailnetEnabled: root.config.tailnet
  onTailnetEnabledChanged: if (!tailnetEnabled) {
    tailnetRead.active = false
    root.tailnet = Model.parseTailnet("")
  }
  // Release the collector and its raw response after every query, including
  // a cancellation. Only the displayed device list lives between reads.
  Loader {
    id: tailnetRead
    objectName: "tailnetRead"
    active: false
    sourceComponent: LatestProcess {
      id: request
      stdout: StdioCollector { id: tailnetOut; waitForEnd: true }
      onDone: function(ok) {
        if (root.tailnetEnabled && tailnetRead.item === request) {
          var next = Model.parseTailnet(ok ? tailnetOut.text : "")
          if (JSON.stringify(next) !== JSON.stringify(root.tailnet)) root.tailnet = next
          tailnetRead.active = false
        }
      }
    }
    onLoaded: item.submit(Model.boundedCommand(["sh", "-c",
      "if [ -S /run/tailscale/tailscaled.sock ] && command -v curl >/dev/null 2>&1; then "
      + "exec curl -q -fsS --noproxy '*' --max-time 2 --max-filesize 8388608 "
      + "--unix-socket /run/tailscale/tailscaled.sock http://local-tailscaled.sock/localapi/v0/status; "
      + "else exec tailscale status --json; fi"], 8388608, 4))
  }
  Timer {
    interval: 60000
    repeat: true
    running: root.tailnetEnabled && root.displayAwake
    triggeredOnStart: true
    onTriggered: tailnetRead.active = true
  }

  // Omarchy's Files opens a machine over sftp; without it a click copies.
  property bool hasFiles: false
  Process {
    running: root.config.trash || root.config.tailnet
    command: ["bash", "-c", "command -v folio"]
    onExited: function(code) { root.hasFiles = code === 0 }
  }

  function openDevice(device) {
    var peer = Model.currentPeer(root.tailnet.devices, device)
    if (peer) Quickshell.execDetached(["folio", "sftp://" + peer.dns + "/"])
  }

  // With no paths the helper opens Omarchy's picker before rechecking the peer.
  function sendTo(device, paths) {
    var peer = Model.currentPeer(root.tailnet.devices, device)
    if (!root.config.tailnet || !peer || !peer.canSend) {
      Quickshell.execDetached(["omarchy-notification-send", root.t("tailnet.unavailable")])
      return
    }
    if (paths && !paths.length) return
    var script = decodeURIComponent(Qt.resolvedUrl("scripts/tailnet-send.sh").toString().replace(/^file:\/\//, ""))
    Quickshell.execDetached(["bash", script, peer.id, peer.dns,
      root.t("tailnet.prepareFailed"), root.t("tailnet.unavailable")].concat(paths || []))
  }

  function copyText(text) {
    if (text) Quickshell.execDetached(["wl-copy", "--", text])
  }

  // name: "sort", "view" or "display".
  function setFolderOption(index, name, value) {
    var patch = {}
    patch[name] = value
    var folders = Model.editFolder(settings.value, index, patch)
    if (folders) settings.change({ folders: folders })
  }

  // ---- config -------------------------------------------------------------

  // Only changed keys go back to disk, preserving fields from other versions.
  function writeConfig(change) {
    var patch = {}
    change(patch)
    return settings.change(patch)
  }

  function setPins(pins, callback) {
    return settings.change({ pins: pins }, callback)
  }

  function setOption(name, value) {
    // The bar may have moved since a menu was opened.
    if (name === "position" && !root.positions.includes(value)) return false
    return root.writeConfig(function(raw) {
      raw[name] = value
      // Older configs may still have a border saved while the background is off.
      if (name === "background" && (value === "none" || root.config.background === "none"))
        raw.border = false
    })
  }

  // ---- Omarchy's own dock ---------------------------------------------------
  // First launch may hide a running dock once with explicit consent.
  // Enabling or disabling the plugin always requires a user action.
  property string omarchyDockVisibility: ""
  property string omarchyDockBackground: ""
  property var omarchyDockPluginEnabled: null
  property var omarchyDockPluginLoaded: null
  property bool omarchyDockReady: false
  readonly property var omarchyDockInfo: Model.omarchyDockState(omarchyDockPluginEnabled, omarchyDockVisibility, omarchyDockPluginLoaded)
  readonly property bool omarchyDockActive: omarchyDockReady && omarchyDockInfo.active
  readonly property string omarchyDockChoice: omarchyDockInfo.choice
  property var dockChange: null
  // Hold back our surfaces while the initial visibility change is in
  // progress so the two docks do not flash on screen together.
  property bool dockSetupPending: true
  onDockChangeChanged: if (!dockChange) dockSetupPending = false
  onSessionLockedChanged: if (!sessionLocked && settings.loaded && dockSetupPending && !omarchyDockBusy)
    refreshOmarchyDock()
  property bool readingDock: false
  readonly property bool omarchyDockBusy: readingDock || !!dockChange

  function refreshOmarchyDock() {
    if (root.readingDock || (root.dockChange && !root.dockChange.verifying && !root.dockChange.checking)) return
    root.readingDock = true
    var script = decodeURIComponent(Qt.resolvedUrl("scripts/dock-state.sh").toString().replace(/^file:\/\//, ""))
    dockRead.submit(["/usr/bin/timeout", "-k", "1", "6", "bash", script])
  }

  LatestProcess {
    id: dockRead
    stdout: StdioCollector { id: dockReply; waitForEnd: true }
    onDone: function(ok) {
      var rows = ok ? dockReply.text.split("\n") : []
      root.omarchyDockVisibility = rows.shift() || ""
      root.omarchyDockBackground = rows.shift() || ""
      root.omarchyDockPluginLoaded = ok ? rows.shift() === "true" : null
      root.omarchyDockPluginEnabled = Model.parsePluginEnabled(rows.join("\n"), "omarchy.dock")
      root.omarchyDockReady = true
      root.readingDock = false
      var change = root.dockChange
      if (!change) {
        if (!root.dockSetupPending || root.sessionLocked) return
        if (!root.onboardingDismissed && root.omarchyDockActive
            && Model.hideDockOnSetup(settings.revision, settings.value))
          root.setOmarchyDockMode("off", true)
        else root.dockSetupPending = false
        return
      }
      if (change.checking) {
        change.checking = false
        if (root.dockSetupPending && (root.sessionLocked || root.onboardingDismissed
            || !Model.hideDockOnSetup(settings.revision, settings.value))) {
          root.dockChange = null
          return
        }
        if (!ok || change.beforeVisibility !== root.omarchyDockVisibility
            || change.beforeBackground !== root.omarchyDockBackground
            || change.beforeEnabled !== root.omarchyDockPluginEnabled
            || (change.beforeEnabled === false && root.omarchyDockPluginLoaded)
            || (change.welcome && !root.omarchyDockPluginLoaded)) {
          root.dockChange = null
          Quickshell.execDetached(["omarchy-notification-send", root.t("settings.dockFailed")])
          return
        }
        root.saveDockPatch(change.prePatch, root.nextDockStep)
        return
      }
      // Restoring visibility while the old service still runs would put
      // both docks back on screen. Check the service and its saved state.
      if (change.confirmDisable && !change.failed) {
        if (ok && root.omarchyDockPluginEnabled === false && !root.omarchyDockPluginLoaded
            && change.beforeVisibility === root.omarchyDockVisibility
            && change.beforeBackground === root.omarchyDockBackground) {
          change.confirmDisable = false
          change.verifying = false
          root.nextDockStep()
          return
        }
        change.failed = true
      }
      if (change.ensureActive && root.omarchyDockInfo.needsRestart && !change.retried) {
        change.retried = true
        dockRetry.restart()
        return
      }
      if (!ok || change.failed || root.omarchyDockChoice !== change.target
          || root.omarchyDockPluginEnabled !== (change.target !== "minimize")
          || root.omarchyDockVisibility !== change.visibility || root.omarchyDockBackground !== change.background
          || root.omarchyDockPluginLoaded !== root.omarchyDockPluginEnabled) {
        root.dockChange = null
        Quickshell.execDetached(["omarchy-notification-send",
          root.t(root.omarchyDockInfo.needsRestart ? "settings.dockUnavailable" : "settings.dockFailed")])
        return
      }
      if (change.welcome && !root.onboardingDismissed) {
        change.postPatch.onboardingAutoHid = change.target === "off"
        if (change.target !== "off") change.postPatch.onboardingSeen = true
      }
      root.saveDockPatch(change.postPatch, function() { root.dockChange = null })
    }
  }

  function saveDockPatch(patch, done) {
    if (!Object.keys(patch).length) { done(); return }
    // A queued save can fail later (for example after an external edit).
    var cancel = function() {
      root.dockChange = null
      root.refreshOmarchyDock()
    }
    if (!settings.change(patch, done, cancel)) cancel()
  }

  function setOmarchyDockMode(target, welcome) {
    if (root.omarchyDockBusy || !root.omarchyDockReady || Model.OMARCHY_DOCK_CHOICES.indexOf(target) < 0) return
    var info = root.omarchyDockInfo
    if (!info.known || root.omarchyDockPluginEnabled === null) return
    if (target === info.choice && !info.needsRestart && !info.needsVisibility
        && !(target === "minimize" && root.omarchyDockBackground !== "none")) return
    var plan = Model.omarchyDockPlan(target, {
      visibility: root.omarchyDockVisibility,
      background: root.omarchyDockBackground,
      pluginEnabled: root.omarchyDockPluginEnabled,
      savedMode: settings.value.omarchyDockRestore,
      savedBg: settings.value.omarchyDockBackgroundRestore
    })
    if (welcome && settings.value.onboardingHideDock === true) plan.prePatch.onboardingHideDock = false
    plan.target = target
    plan.welcome = !!welcome
    plan.visibility = root.omarchyDockVisibility
    plan.background = root.omarchyDockBackground
    for (var step of plan.steps) {
      if (step[1] === "dock") plan[step[2]] = step[3]
    }
    // A settings page or a welcome card can stay open across an external
    // change. Recheck before saving a restore point or issuing any writes.
    plan.checking = true
    plan.beforeVisibility = root.omarchyDockVisibility
    plan.beforeBackground = root.omarchyDockBackground
    plan.beforeEnabled = root.omarchyDockPluginEnabled
    root.dockChange = plan
    root.refreshOmarchyDock()
  }

  function nextDockStep() {
    var change = root.dockChange
    if (!change) return
    if (change.failed || !change.steps.length || change.confirmDisable) {
      change.verifying = true
      root.refreshOmarchyDock()
      return
    }
    var command = change.steps.shift()
    change.confirmDisable = command[1] === "plugin" && command[2] === "disable" && change.steps.length > 0
    dockWrite.submit(["/usr/bin/timeout", "-k", "1", "8"].concat(command))
  }

  // Omarchy's plugin and dock commands use different writers for shell.json.
  // Allow the host's async write to settle before the next change or read.
  Timer { id: dockStep; interval: 200; onTriggered: root.nextDockStep() }
  Timer { id: dockRetry; interval: 350; onTriggered: root.refreshOmarchyDock() }
  LatestProcess {
    id: dockWrite
    onDone: function(ok) {
      if (!ok) root.dockChange.failed = true
      dockStep.restart()
    }
  }

  // ---- one-time onboarding popover ----------------------------------------

  property bool onboardingDismissed: false
  property bool onboardingReady: false
  readonly property bool onboardingHidden: omarchyDockPluginEnabled === true
    && omarchyDockPluginLoaded === true && omarchyDockVisibility === "off"
  // Latch the monitor where onboarding first appears so focus shifts across
  // displays never teleport the popover; only re-pick if that display leaves.
  property string onboardingScreen: ""
  function _pickOnboardingScreen() {
    var screens = Quickshell.screens
    if (root.onboardingScreen) {
      for (var s = 0; s < screens.length; s++) {
        if (screens[s] && screens[s].name === root.onboardingScreen) return
      }
    }
    var m = Hyprland.focusedMonitor
    if (m && m.name && m.name !== "FALLBACK") {
      root.onboardingScreen = m.name
      return
    }
    for (var i = 0; i < screens.length; i++) {
      if (screens[i] && screens[i].name && screens[i].name !== "FALLBACK") {
        root.onboardingScreen = screens[i].name
        return
      }
    }
    root.onboardingScreen = ""
  }
  readonly property bool onboardingVisible: settings.loaded
    && !dockSetupPending
    && onboardingReady
    && !root.config.onboardingSeen
    && !onboardingDismissed
    && root.omarchyDockReady
    && !root.omarchyDockBusy
    && root.omarchyDockInfo.known
  onOnboardingVisibleChanged: if (onboardingVisible) root._pickOnboardingScreen()
  Connections {
    target: Quickshell
    ignoreUnknownSignals: true
    function onScreensChanged() { if (root.onboardingVisible) root._pickOnboardingScreen() }
  }

  Timer {
    id: onboardingDelay
    interval: 600
    repeat: false
    onTriggered: root.onboardingReady = true
  }

  function dismissOnboarding() {
    if (root.onboardingDismissed && root.config.onboardingSeen && !root.config.onboardingAutoHid) return
    root.onboardingDismissed = true
    var patch = {}
    if (!root.config.onboardingSeen) patch.onboardingSeen = true
    if (settings.value.onboardingHideDock === true) patch.onboardingHideDock = false
    if (root.config.onboardingAutoHid) patch.onboardingAutoHid = false
    if (Object.keys(patch).length) settings.change(patch)
  }

  // The first time the plugin runs, before any settings file exists, the
  // shelf starts with the apps pinned to Omarchy's dock, in its order.
  // Latch the import across early saves (such as dismissing onboarding) so
  // pins are still imported unless the user already edited pins.
  readonly property bool firstRun: settings.loaded && settings.revision === "missing"
  property bool _firstRunImport: false
  onFirstRunChanged: if (firstRun) {
    root._firstRunImport = true
    if (!shelfImport.running) shelfImport.running = true
  }
  Process {
    id: shelfImport
    command: Model.boundedCommand(["omarchy", "dock", "pinned"], 65536, 4)
    stdout: StdioCollector {
      onStreamFinished: {
        var ids = this.text.length < 65537 ? Model.omarchyPins(this.text) : []
        var shouldImport = root._firstRunImport
        root._firstRunImport = false
        // Anything saved meanwhile to pins wins over the import.
        if (ids.length && shouldImport && !settings.value.pins)
          settings.change({ pins: { shelf: ids } })
      }
    }
  }

  function addFolder(path, fromDrop) {
    if (!fromDrop) path = String(path || "").trim()
    if (!path) return false
    if (!Model.validFolderPath(path)) {
      Quickshell.execDetached(["omarchy-notification-send", root.t("settings.invalidFolder")])
      return false
    }
    return settings.change({ folders: Model.folderList(settings.value).concat([{ path: path }]) })
  }

  function removeFolder(index) {
    var folders = Model.editFolder(settings.value, index, null)
    if (folders) settings.change({ folders: folders })
  }

  // ---- strings and settings -----------------------------------------------

  Strings { id: strings }
  function t(key, a1, a2) { return strings.t(key, a1, a2) }

  property bool settingsOpen: false
  property string settingsPage: "appearance"
  onSettingsOpenChanged: if (settingsOpen) {
    iconSet.refreshSets()
    if (settings.loaded && !root.config.onboardingSeen) root.dismissOnboarding()
  }

  // The settings are a window, so they may already be open elsewhere.
  function settingsWindow() {
    var title = root.t("menu.settings")
    return root.windows.concat(root.minimizedWindows).find(function(w) {
      return Model.isSettingsWindow(w, title)
    }) || null
  }
  function focusSettings() {
    var w = root.settingsWindow()
    if (!w) return
    if (w.minimized) root.restoreMinimized(w)
    else root.focusWindow(w)
  }

  IpcHandler {
    target: "spacedock"
    function apps(): void { appGrid.toggle() }
    function minimize(): void { root.minimizeActiveWindow() }
    function settings(): void {
      var w = root.settingsOpen ? root.settingsWindow() : null
      if (w && !w.focused) root.focusSettings()
      else root.settingsOpen = !root.settingsOpen
    }
    function settingsPage(page: string): void {
      if (page === "tailnet") page = "extras"
      root.settingsPage = page
      if (settingsLoader.item) settingsLoader.item.page = page
      if (root.settingsOpen) root.focusSettings()
      else root.settingsOpen = true
    }
    // hooks/agent-hook: agent <session> <working|waiting|done|end> <pid,pid,...>
    function agent(session: string, state: string, pids: string): void { root.reportAgent(session, state, pids) }
  }

  // Loaded on demand so the settings UI holds zero RAM while closed.
  Loader {
    id: settingsLoader
    readonly property bool wanted: root.settingsOpen
    function load() {
      setSource(Qt.resolvedUrl("SettingsPanel.qml"), {
        dock: root,
        page: root.settingsPage
      })
    }
    onWantedChanged: {
      if (wanted) load()
      else { setSource(""); Qt.callLater(gc) }
    }
    Component.onCompleted: if (wanted && !source.toString()) load()
    Connections {
      target: settingsLoader.item
      function onPageChanged() { root.settingsPage = settingsLoader.item.page }
    }
  }

  Variants {
    id: docks
    model: settings.loaded && !root.dockSetupPending ? Quickshell.screens : []
    delegate: Component {
      DockWindow {
        required property var modelData
        screen: modelData
        dock: root
      }
    }
  }
}
