import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "Model.js" as Model

// Loaded only while badges or agent icons are enabled. Unloading also
// drops process snapshots and stops the SQLite watcher and poll timers.
Item {
  id: root
  required property var dock
  readonly property var config: dock.config
  readonly property bool displayAwake: dock.displayAwake
  readonly property var mappedWindows: dock.mappedWindows
  readonly property var windows: dock.windows
  function focusWindow(w) { dock.focusWindow(w) }
  Component.onCompleted: {
    if (root.wantT3) t3Read.restart()
    if (root.procScanArgs) procScanSoon.restart()
  }

  // ---- agents -------------------------------------------------------------

  // { session: { state, pids } } as reported by hooks/agent-hook.
  readonly property var _emptyObj: ({})
  property var agents: Object.create(null)
  readonly property bool badgesEnabled: root.config.agentStatus
  onBadgesEnabledChanged: if (!badgesEnabled) {
    root.agents = Object.create(null)
    root.t3Scan = null
    root._lastT3Json = ""
  }
  // Build one ownership map per window update for hooks, badges and the scanner.
  readonly property var procOwners: root.displayAwake && (root.config.agentStatus || root.config.agentIcons)
    ? Model.agentOwners(root.mappedWindows) : root._emptyObj
  readonly property var agentByWindow: root.agentStatusActive ? Model.agentWindows(root.agents, root.procOwners) : root._emptyObj
  // Process/herdr scan and T3 Code threads kept separately so T3 Code is
  // purely event-driven on its SQLite WAL and non-T3 process scans back off
  // on idle.
  property var procScan: Model.emptyAgentScan()
  property var t3Scan: null
  property string _lastProcJson: ""
  property string _lastT3Json: ""
  readonly property var agentScan: ({
    procs: root.procScan.procs || {},
    herdr: root.procScan.herdr || {},
    sessions: root.procScan.sessions || {},
    stale: root.procScan.stale,
    t3: root.t3Scan
  })
  readonly property var agentInfo: root.displayAwake && (root.config.agentStatus || root.config.agentIcons)
    ? Model.agentInfo(root.agentScan, root.mappedWindows, root.agentByWindow, root.procOwners) : root._emptyObj

  // { agent, state, count, rows } of an icon's windows, with what the
  // settings turn off left out.
  function agentSummary(windows) {
    if (!windows || !windows.length || (!root.config.agentStatus && !root.config.agentIcons))
      return Model.EMPTY_AGENT
    var a = Model.agentSummary(windows, root.agentInfo)
    if (a === Model.EMPTY_AGENT) return a
    if (!root.config.agentStatus || !root.config.agentIcons) {
      return {
        agent: root.config.agentIcons ? a.agent : "",
        state: root.config.agentStatus ? a.state : "",
        count: root.config.agentStatus ? a.count : 0,
        rows: root.config.agentStatus ? a.rows : []
      }
    }
    return a
  }
  function agentState(windows) {
    return root.config.agentStatus ? root.agentSummary(windows).state : ""
  }
  function itemsAgentState(items) {
    return root.config.agentStatus ? Model.itemsAgentState(items, root.agentInfo) : ""
  }
  // The menu and the periodic scan can both be old. Check the original
  // window now, then confirm the pane or thread with a fresh, scoped read.
  property var pendingAgentAction: null
  function openAgentRow(row, owner, ws) {
    root.pendingAgentAction = null
    if (!root.agentStatusActive || !Model.liveAgentOwner(row, owner, ws, root.mappedWindows)) return
    var t3 = Model.isT3Code(owner.key)
    if (!t3 && root.procScan.herdr[owner.pid] !== row.session) return
    var args = t3 ? ["--t3-only", "--thread=" + JSON.stringify(row.id)]
      : Model.agentScanArgs(root.procOwners, true, false, owner.pid).concat(["--pane=" + row.pane])
    var focused = root.windows.find(function(w) { return w.focused })
    root.pendingAgentAction = { row: row, owner: owner, ws: ws, t3: t3, owners: root.procOwners,
      focus: focused && focused.toplevel }
    agentAction.submit(root.agentCommand.concat(args))
  }
  LatestProcess {
    id: agentAction
    stdout: StdioCollector { id: actionData }
    onDone: function(ok) {
      var r = root.pendingAgentAction
      root.pendingAgentAction = null
      if (!ok || !r || !root.agentStatusActive) return
      var row = r.row
      var scan
      if (r.t3) {
        scan = { t3: Model.parseT3Threads(actionData.text), procs: {}, herdr: {} }
      } else {
        const fresh = Model.parseAgentScan(actionData.text)
        if (!fresh || root.procScan.herdr[r.owner.pid] !== row.session) return
        scan = Model.mergeAgentScan(Model.emptyAgentScan(), fresh, r.owners, root.procOwners)
      }
      // The display limit applies only to menu construction.
      var info = Model.agentInfo(scan, root.mappedWindows, {}, root.procOwners, Infinity)
      var w = Model.liveAgentWindow(row, r.owner, r.ws, root.mappedWindows, info)
      if (!w) return
      root.focusWindow(w)
      if (r.t3) {
        var match = scan.t3 && scan.t3.find(function(t) { return t.id === row.id })
        var url = Model.t3ThreadUrl(match && match.env, row.id)
        if (url) Quickshell.execDetached(["gio", "open", "--", url])
      } else {
        Quickshell.execDetached(["herdr"].concat(row.session === "default" ? [] : ["--session", row.session])
          .concat(["agent", "focus", row.pane]))
      }
    }
  }

  readonly property string agentScript: decodeURIComponent(Qt.resolvedUrl("scripts/agents.py").toString().replace(/^file:\/\//, ""))
  readonly property var agentCommand: ["/usr/bin/timeout", "-k", "1", "5", "/usr/bin/python3", "-BIS", root.agentScript]
  readonly property string t3Dir: (Quickshell.env("T3CODE_HOME") || Quickshell.env("HOME") + "/.t3") + "/userdata"
  readonly property bool hasT3Window: {
    for (var i = 0; i < root.windows.length; i++) if (Model.isT3Code(root.windows[i].key)) return true
    return false
  }
  readonly property string procScanArgs: root.displayAwake
    ? Model.agentScanArgs(root.procOwners, root.config.agentStatus, root.config.agentIcons).join(" ") : ""
  onProcOwnersChanged: {
    var valid = Model.mergeAgentScan(root.procScan, null, null, root.procOwners)
    if (valid === root.procScan) return
    root.procScan = valid
    root._lastProcJson = ""
    if (root.procScanArgs && !procScanSoon.running) procScanSoon.start()
  }
  onProcScanArgsChanged: {
    root._procIdleStep = 0
    if (root.procScanArgs) {
      // Throttle PID churn without postponing a scan already scheduled.
      if (!procScanSoon.running) procScanSoon.start()
    } else {
      procScanSoon.stop()
      procScanProc.submit(null)
      root._procAfter = 0
      root._lastProcJson = ""
      root.procScan = Model.emptyAgentScan()
    }
  }

  // T3 Code: event-driven via inotifywait on statev2.sqlite / -wal; 0% CPU on idle.
  readonly property bool agentStatusActive: root.displayAwake && root.config.agentStatus
  readonly property bool wantT3: root.agentStatusActive && root.hasT3Window
  property bool t3WatchOk: false
  onWantT3Changed: {
    if (wantT3) t3Read.start()
    else {
      t3Read.stop()
      t3Retry.stop()
      t3Retry.interval = 2000
      t3ScanProc.submit(null)
      if (!root.config.agentStatus || !root.hasT3Window) {
        root._lastT3Json = ""
        root.t3Scan = null
      }
    }
  }
  Process {
    id: t3Watch
    running: root.wantT3
    // Even a read-only SQLite connection can emit CLOSE_WRITE on the WAL.
    command: ["sh", "-c", "[ -d \"$1\" ] || exit 1; exec inotifywait -m -q -e modify,create,moved_to --format '%f' \"$1\"", "sh", root.t3Dir]
    onRunningChanged: if (running) t3WatchHealth.restart(); else { t3WatchHealth.stop(); root.t3WatchOk = false }
    onExited: { t3WatchHealth.stop(); root.t3WatchOk = false }
    stdout: SplitParser {
      onRead: function(name) {
        name = String(name || "").trim()
        if (root.wantT3 && (name === "statev2.sqlite" || name === "statev2.sqlite-wal") && !t3Read.running) t3Read.start()
      }
    }
  }
  Timer {
    id: t3WatchHealth
    interval: 800
    onTriggered: if (t3Watch.running) root.t3WatchOk = true
  }
  Timer {
    id: t3Read
    interval: 600
    onTriggered: root.readT3()
  }
  function readT3() {
    if (root.wantT3) t3ScanProc.submit(root.agentCommand.concat(["--t3-only"]), "threads")
  }
  // A locked database or an interrupted query need not generate another
  // filesystem event. Keep the last good rows and retry even with a watcher.
  Timer {
    id: t3Retry
    interval: 2000
    onTriggered: { interval = Math.min(30000, interval * 2); root.readT3() }
  }
  // Fallback poll only if inotifywait is unavailable for T3's userdata dir.
  Timer {
    interval: 10000
    repeat: true
    running: root.wantT3 && !root.t3WatchOk
    onTriggered: if (!t3ScanProc.running && !t3Retry.running) root.readT3()
  }
  LatestProcess {
    id: t3ScanProc
    stdout: StdioCollector { id: t3Data }
    onDone: function(ok) {
      if (!root.wantT3) return
      var txt = ok ? t3Data.text : ""
      var parsed = txt && txt === root._lastT3Json ? root.t3Scan : Model.parseT3Threads(txt)
      if (!parsed) {
        if (!t3Retry.running) t3Retry.start()
        return
      }
      t3Retry.stop()
      t3Retry.interval = 2000
      root._lastT3Json = txt
      root.t3Scan = parsed
    }
  }

  // Scan on changes to window PIDs or settings. Poll for new children in
  // existing terminals, backing off on idle.
  property int _procIdleStep: 0
  property int _procAfter: 0
  readonly property bool hasHerdrWindow: Object.keys(root.procScan.herdr || {}).length > 0
  readonly property bool herdrBusy: {
    var sessions = root.procScan.sessions || {}
    for (const s of Object.keys(sessions)) {
      var list = sessions[s] || []
      for (var i = 0; i < list.length; i++) {
        var st = list[i] && list[i].agent_status
        if (st === "working" || st === "blocked") return true
      }
    }
    return false
  }
  readonly property int procScanInterval: hasHerdrWindow ? (herdrBusy ? 3000 : 6000)
    : _procIdleStep === 0 ? 5000 : _procIdleStep === 1 ? 10000 : _procIdleStep === 2 ? 20000 : 30000

  function runProcScan() {
    if (!root.procScanArgs) return
    if (procScanProc.activeRevision !== -1 || procScanProc.queued) {
      procScanSoon.restart()
      return
    }
    procScanProc.owners = root.procOwners
    procScanProc.statusEnabled = root.config.agentStatus
    procScanProc.iconsEnabled = root.config.agentIcons
    procScanProc.submit(root.agentCommand.concat(["--after=" + root._procAfter], root.procScanArgs.split(" ")))
  }
  Timer {
    id: procScanSoon
    interval: 250
    onTriggered: root.runProcScan()
  }
  Timer {
    id: procScanTimer
    interval: root.procScanInterval
    repeat: true
    running: !!root.procScanArgs
    onTriggered: if (!procScanSoon.running) root.runProcScan()
  }
  LatestProcess {
    id: procScanProc
    property var owners
    property bool statusEnabled
    property bool iconsEnabled
    stdout: StdioCollector { id: procData }
    onDone: function(ok) {
      if (!ok || !root.procScanArgs || statusEnabled !== root.config.agentStatus || iconsEnabled !== root.config.agentIcons) return
      var txt = procData.text
      if (txt && txt === root._lastProcJson) {
        if (!root.hasHerdrWindow && root._procIdleStep < 3) root._procIdleStep++
        return
      }
      var scan = Model.parseAgentScan(txt)
      if (!scan) return
      root._procIdleStep = 0
      root._procAfter = scan.after
      root.procScan = Model.mergeAgentScan(root.procScan, scan, owners, root.procOwners)
      // A repeated failure must still expire the previous snapshot.
      root._lastProcJson = owners === root.procOwners && !Object.keys(root.procScan.stale).length ? txt : ""
    }
  }

  function reportAgent(session, state, pids) {
    if (!root.badgesEnabled) return
    var report = Model.parseAgentReport(session, state, pids)
    if (!report) return
    var next = Object.assign(Object.create(null), root.agents)
    if (report.state === "end") delete next[report.session]
    else {
      if (!(report.session in next) && Object.keys(next).length >= 128) return
      next[report.session] = { state: report.state, pids: report.pids, updated: Date.now() }
    }
    // A terminal whose PID has not arrived can still be the nearest
    // owner. Let the refresh resolve it before acknowledging its parent.
    var focused = report.state === "done" && root.agentStatusActive
      && !root.windows.some(function(w) { return w.pid === 0 })
      && root.windows.find(function(w) { return w.focused })
    root.agents = focused ? Model.acknowledgeAgents(next, root.mappedWindows, focused.address) : next
    // A new terminal's pid shows in Hyprland's data only after a refresh.
    if (root.agentStatusActive) Hyprland.refreshToplevels()
  }

  // "done" has been seen once its window is in focus: the badge goes.
  onWindowsChanged: {
    var focused = root.windows.find(function(w) { return w.focused })
    if (root.pendingAgentAction && root.pendingAgentAction.focus !== (focused && focused.toplevel))
      root.pendingAgentAction = null
    // The old badge map can still reflect a shared or missing PID here.
    if (!focused || !focused.address || !root.agentStatusActive || !Object.keys(root.agents).length) return
    var next = Model.acknowledgeAgents(root.agents, root.mappedWindows, focused.address)
    if (next !== root.agents) root.agents = next
  }

  // An agent that died without reporting "end" (a killed terminal) is
  // dropped: its own process is the first pid it reported.
  onAgentStatusActiveChanged: {
    if (!root.agentStatusActive) {
      aliveProc.submit(null)
      agentAction.submit(null)
      root.pendingAgentAction = null
    } else if (Object.keys(root.agents).length) {
      Hyprland.refreshToplevels()
      root.checkAgents()
    }
  }
  function checkAgents() {
    if (!root.agentStatusActive) return
    var now = Date.now()
    var expired = Object.keys(root.agents).filter(function(k) { return now - root.agents[k].updated > 86400000 })
    if (expired.length) {
      var fresh = Object.assign(Object.create(null), root.agents)
      expired.forEach(function(k) { delete fresh[k] })
      root.agents = fresh
      if (!Object.keys(fresh).length) return
    }
    aliveProc.checked = root.agents
    var pids = Object.keys(root.agents).map(function(s) { return String(root.agents[s].pids[0]) })
    aliveProc.submit(["bash", "-c", 'for p in "$@"; do [ -d "/proc/$p" ] && echo "$p"; done; true', "alive"].concat(pids))
  }
  Timer {
    id: aliveTimer
    interval: 20000
    repeat: true
    running: root.agentStatusActive && Object.keys(root.agents).length > 0
    onTriggered: if (!aliveProc.running) root.checkAgents()
  }

  LatestProcess {
    id: aliveProc
    property var checked
    stdout: StdioCollector { id: aliveData }
    onDone: function(ok) {
      if (ok && root.agentStatusActive) root.agents = Model.pruneAgentReports(root.agents, checked, aliveData.text)
    }
  }
}
