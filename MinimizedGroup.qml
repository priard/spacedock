import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model
import "DockFit.js" as Fit

// Windows minimized to Omarchy's special:minimized workspace, shown as
// static miniature window cards at the dock's end (beside Trash). Reserve
// the leading divider's space here so it opens and closes with the cards.
// Keeps small static frames while Hyprland confirms the relevant displays
// are awake, with immediate teardown on sleep or lock.
Item {
  id: group

  required property var dockWindow
  // Owned by DockWindow when loaded in the dock so leaving tiles stay in the
  // layout until their exit animation finishes; falls back to a local model
  // when instantiated standalone in tests.
  property var tileModel: null
  property bool animateInitial: false
  property bool built: false

  readonly property var dock: dockWindow.dock
  readonly property bool vertical: !!dockWindow.vertical
  readonly property int inwardX: dockWindow.inwardX !== undefined ? dockWindow.inwardX : 0
  readonly property int inwardY: dockWindow.inwardY !== undefined ? dockWindow.inwardY : -1
  readonly property int popOrigin: dockWindow.popOrigin !== undefined ? dockWindow.popOrigin : Item.Bottom
  readonly property int stripGap: dockWindow.fit && dockWindow.fit.gap !== undefined ? dockWindow.fit.gap : 0
  readonly property var windows: (dock && dock.minimizedWindows) || []
  readonly property int slotCount: tileModel ? tileModel.count : localKeys.count
  readonly property var plan: dockWindow.fit.rows.minimized
  readonly property bool collapsed: plan.folded
  property real progress: collapsed ? 0 : 1
  readonly property real unfold: dockWindow.animateFold ? progress : collapsed ? 0 : 1
  Behavior on progress {
    enabled: group.dockWindow.animateFold
    NumberAnimation { duration: group.dock.duration(220); easing.type: Easing.OutCubic }
  }
  readonly property int count: Math.min(plan.count, slotCount)
  readonly property int stacked: Math.min(count, Fit.STACK_MAX)
  readonly property int visibleCount: unfold > 0 ? count : stacked
  readonly property var card: Model.minimizedCardSize(dockWindow.iconSize)
  readonly property int small: Fit.stackSize(dockWindow.iconSize)
  readonly property int step: Fit.stackStep(small)
  readonly property int rise: Math.max(1, Math.round(small * 0.1))
  readonly property int stackWidth: Fit.stackWidth(dockWindow.fit, stacked)
  readonly property real cardScale: unfold + (1 - unfold) * small / dockWindow.iconSize
  readonly property bool displayAwake: dock && dock.displayAwake !== undefined ? dock.displayAwake : true
  readonly property bool sessionLocked: !!(dock && dock.sessionLocked)

  // Open the divider and the two margins with the first card. At zero
  // presence cancel the gap the strip adds before this group.
  readonly property real rowLength: visibleCount > 0
    ? stackWidth * (1 - unfold) + Math.max(0, row.naturalLength) * unfold : 0
  readonly property real presence: visibleCount > 0
    ? Math.min(1, Math.max(0, rowLength / Math.max(1, dockWindow.cellSize))) : 0
  readonly property real margin: dockWindow.fit.cardPad * presence
  readonly property real leadSpace: margin + (tileModel ? (1 + stripGap * 2) * presence - stripGap : 0)
  readonly property real totalLength: visibleCount > 0 ? Math.round(leadSpace + rowLength + margin) : 0

  visible: visibleCount > 0
  implicitWidth: vertical ? dockWindow.slotSize : totalLength
  implicitHeight: vertical ? totalLength : dockWindow.slotSize

  // Standalone fallback model (used when DockWindow does not supply tileModel).
  ListModel { id: localKeys }
  property var localByKey: ({})
  function syncLocal() {
    if (tileModel) return
    var map = Object.assign({}, group.localByKey)
    var keys = new Set()
    for (var i = 0; i < group.windows.length; i++) {
      var k = group.windows[i].address || ("idx-" + i)
      map[k] = group.windows[i]
      keys.add(k)
    }
    group.localByKey = map
    for (var j = 0; j < localKeys.count; j++) {
      var existing = localKeys.get(j).key
      localKeys.setProperty(j, "leaving", !keys.delete(existing))
    }
    keys.forEach(function(k) { localKeys.append({ key: k, leaving: false }) })
  }
  function forgetLocal(key) {
    for (var i = 0; i < localKeys.count; i++) {
      if (localKeys.get(i).key !== key || !localKeys.get(i).leaving) continue
      localKeys.remove(i)
      var map = Object.assign({}, group.localByKey)
      delete map[key]
      group.localByKey = map
      return
    }
  }
  function winFor(key) {
    return tileModel ? (dockWindow.minimizedByKey[key] || null) : (group.localByKey[key] || null)
  }
  function forgetTile(key) {
    if (tileModel) dockWindow.forgetMinimized(key)
    else forgetLocal(key)
  }

  onWindowsChanged: syncLocal()
  Component.onCompleted: {
    syncLocal()
    // On shell startup the bar and dock still have to reserve their edges.
    // Hyprland also resizes parked windows, invalidating in-flight buffers.
    if (tileModel && !dockWindow.ready) initialLayout.start()
    Qt.callLater(function() { if (group) group.built = true })
  }

  // Keep the first few windows eligible across folds. Only visible cards
  // start a capture, but folding a card away need not discard its snapshot.
  readonly property var candidates: {
    var out = {}
    if (dock.config.minimizedPreviews === false) return out
    var limit = Math.min(group.slotCount, Model.MINIMIZED_THUMBS)
    // The dock preserves insertion order even when Hyprland reorders its list.
    var slots = tileModel || localKeys
    for (var i = 0; i < limit; i++) {
      var slot = slots.get(i)
      var w = slot && !slot.leaving ? winFor(slot.key) : null
      if (!w || !w.address || !w.toplevel) continue
      if (!Model.outputAwake(w.monitor, Quickshell.screens, Hyprland.monitors.values)) continue
      out[w.address] = { toplevel: w.toplevel, monitor: w.monitor }
    }
    return out
  }
  property var sources: ({})
  onCandidatesChanged: {
    // Each entry is also its approval token. A new neighbour keeps the
    // existing tokens, while a reused address or reconnected output cannot.
    const keys = Object.keys(candidates)
    const next = {}
    let changed = keys.length !== Object.keys(sources).length
    for (const k of keys) {
      const a = candidates[k], b = sources[k]
      if (b && a.toplevel === b.toplevel && a.monitor === b.monitor) next[k] = b
      else { next[k] = a; changed = true }
    }
    if (changed) sources = next
  }

  readonly property bool readyToCheck: visible && dockWindow.shown && !dockWindow.obscured
    && displayAwake && !sessionLocked && Object.keys(sources).length > 0
    && Model.outputAwake(dockWindow.monitor, Quickshell.screens, Hyprland.monitors.values)

  // A new object invalidates any earlier approval, including after monitor
  // replug under the same connector name and id.
  readonly property var request: readyToCheck ? {
    screens: Quickshell.screens,
    dockMonitor: dockWindow.monitor,
    dock: { name: dockWindow.monitor.name, id: dockWindow.monitor.id }
  } : null

  property var confirmed: null

  function revoke() {
    expiry.stop()
    confirmed = null
  }

  function checkOutputs(renew) {
    if (!renew) revoke()
    probe.sentAt = Date.now()
    probe.submit(request ? Model.boundedCommand(["hyprctl", "-j", "monitors"], 1048576, 2) : null)
  }
  onRequestChanged: checkOutputs(false)
  // Ask for fresh approval for additions without revoking surviving entries.
  onSourcesChanged: if (request) checkOutputs(true)

  // A static frame must expire even if no DPMS event arrives. Renew only
  // while a tray needs a frame, without recreating successful captures.
  Timer { id: expiry; onTriggered: group.confirmed = null }
  Timer {
    running: group.visible && group.dockWindow.shown && !group.dockWindow.obscured
      && group.displayAwake && !group.sessionLocked && group.dock.config.minimizedPreviews !== false
    interval: 1000
    repeat: true
    onTriggered: {
      if (!group.request) Hyprland.refreshMonitors()
      else if (!probe.running && !probe.queued) group.checkOutputs(true)
    }
  }

  LatestProcess {
    id: probe
    property double sentAt: 0
    stdout: StdioCollector { id: reply }
    onDone: function(ok) {
      var r = group.request
      var age = Date.now() - sentAt
      if (!ok || !r || age < 0 || age >= 2000) {
        group.revoke()
        return
      }
      var outputs = Model.previewOutputs(reply.text)
      var approved = {}
      var keys = Object.keys(group.sources)
      for (var i = 0; i < keys.length; i++) {
        var addr = keys[i]
        var entry = group.sources[addr]
        if (!entry || !entry.monitor) continue
        if (Model.checkedOutputsAwake(outputs, r.dock, { name: entry.monitor.name, id: entry.monitor.id }))
          approved[addr] = entry
      }
      expiry.interval = 2000 - age
      expiry.restart()
      group.confirmed = Object.keys(approved).length ? { request: r, approved: approved } : null
    }
  }

  Connections {
    target: Hyprland
    ignoreUnknownSignals: true
    function onRawEvent(event) {
      if (event && event.name === "dpms") group.checkOutputs(false)
    }
  }

  // Some compositors return full-size buffers even with constraintSize.
  // Borrow one view at a time, keep only a small in-memory grab and release
  // the source before moving on. A stalled window must not block the rest.
  Timer { id: initialLayout; interval: 250; onTriggered: Qt.callLater(group.captureNext) }
  property var captureJob: null
  function captureNext() {
    if (initialLayout.running || group.captureJob || !group.request) return
    const limit = Math.min(group.visibleCount, Model.MINIMIZED_THUMBS)
    let next = null
    for (let i = 0; i < limit; i++) {
      const tile = tileRepeater.itemAt(i)
      if (!tile || !tile.approval || tile.snapshot || tile.attempts >= 2) continue
      // Give each card its first chance before retrying a failed one.
      if (!next || tile.attempts < next.attempts) next = tile
    }
    if (next) {
      next.attempts++
      group.captureJob = { tile: next, source: next.approval }
    }
  }
  function finishCapture(job, result) {
    if (!job || group.captureJob !== job) return
    if (job.tile && job.tile.approval === job.source && result && result.url)
      job.tile.snapshot = result
    group.captureJob = null
    Qt.callLater(group.captureNext)
  }

  Loader {
    id: grabber
    active: !!group.captureJob
    opacity: 0
    sourceComponent: ScreencopyView {
      id: view
      // A non-live view requests its first frame when its buffers are ready.
      live: false
      captureSource: group.captureJob ? group.captureJob.source.toplevel : null
      constraintSize: Qt.size(Model.MINIMIZED_THUMB_SIZE, Model.MINIMIZED_THUMB_SIZE)
      // grabToImage multiplies its logical size by the window's pixel ratio.
      readonly property int side: Math.max(1, Math.floor(Model.MINIMIZED_THUMB_SIZE
        / Math.max(1, group.dockWindow.pixelScale || 1)))
      readonly property var frame: Model.fitSize(sourceSize.width, sourceSize.height, side, side)
      width: Math.max(1, Math.round(frame.width))
      height: Math.max(1, Math.round(frame.height))
      property bool copying: false
      function copy() {
        if (!view || grabber.item !== view || !view.hasContent || view.copying) return
        const job = group.captureJob
        if (!job || !job.tile || job.tile.approval !== job.source) return
        view.copying = true
        if (!view.grabToImage(function(result) {
          if (group) group.finishCapture(job, result)
        }, Qt.size(view.width, view.height))) group.finishCapture(job, null)
      }
      onHasContentChanged: if (hasContent) Qt.callLater(view.copy)
      Component.onCompleted: if (hasContent) Qt.callLater(view.copy)
      Timer {
        interval: 750
        running: true
        onTriggered: if (grabber.item === view) group.finishCapture(group.captureJob, null)
      }
    }
  }

  // All cards share a frame size. Mask the snapshot and fallback together,
  // leaving the app badge outside. Software rendering needs square edges.
  Rectangle {
    id: cardMask
    width: group.card.width
    height: group.card.height
    radius: GraphicsInfo.api === GraphicsInfo.Software ? 0 : Math.min(Style.cornerRadius, 2)
    visible: false
    layer.enabled: radius > 0
  }

  DockRow {
    id: row
    vertical: group.vertical
    x: group.vertical ? 0 : Math.max(0, Math.round(group.leadSpace))
    y: group.vertical ? Math.max(0, Math.round(group.leadSpace)) : 0

    Repeater {
      id: tileRepeater
      model: group.tileModel || localKeys
      delegate: Item {
        id: tile
        required property string key
        required property bool leaving
        required property int index
        readonly property var win: group.winFor(key)
        readonly property bool shown: index < group.visibleCount && !!win
        readonly property int cellWidth: group.dockWindow.cellWidth
        readonly property int cellHeight: group.dockWindow.cellHeight
        visible: shown
        enabled: !leaving && !group.collapsed && group.unfold === 1

        // Fan the same cards as the open row. Extra windows emerge from
        // behind the last card, with no second set of thumbnail captures.
        readonly property int layerIndex: Math.min(index, group.stacked - 1)
        readonly property real stackCentre: group.dockWindow.fit.side
          + group.small / 2 + layerIndex * group.step
        readonly property real shift: (stackCentre - (group.vertical ? y : x) - length / 2) * (1 - group.unfold)
        readonly property real rise: (layerIndex - (group.stacked - 1) / 2) * group.rise * (1 - group.unfold)
        z: group.stacked - index

        // 0 gone, 1 in place. The length, duration and easing match an icon's
        // in Section.qml: a restored window trades one for the other and the
        // dock keeps its size all the way.
        property real grow: 1
        readonly property real length: group.dockWindow.cellSize * grow
        readonly property real drift: (1 - grow) * Math.round(group.dockWindow.iconSize * 0.22)
        width: group.vertical ? cellWidth : length
        height: group.vertical ? length : cellHeight
        opacity: grow * (index < group.stacked ? 1 : group.unfold)
        transform: [
          Scale {
            origin.x: tile.cellWidth / 2
            origin.y: tile.cellHeight / 2
            xScale: (0.78 + 0.22 * tile.grow) * group.cardScale
            yScale: xScale
          },
          Translate {
            // Centred in its opening/closing room while settling gently in from
            // the screen (or lifting back toward the screen when restored).
            readonly property real offset: group.dockWindow.iconOffset + tile.drift + tile.rise
            x: (group.vertical ? 0 : (tile.width - tile.cellWidth) / 2 + tile.shift) + group.inwardX * offset
            y: (group.vertical ? (tile.height - tile.cellHeight) / 2 + tile.shift : 0) + group.inwardY * offset
          }
        ]

        // Removing a ListModel row synchronously inside setProperty can crash
        // Qt while delegates are still being notified; defer to the next turn.
        function forgetLater(k) {
          Qt.callLater(function() { if (group) group.forgetTile(k) })
        }

        NumberAnimation on grow {
          id: growth
          running: false
          duration: group.dock.duration(220)
          easing.type: Easing.OutCubic
          onFinished: if (tile.leaving && tile.grow === 0) tile.forgetLater(tile.key)
        }

        function animateTo(target) {
          var dur = group.dock.duration(220)
          if (dur <= 0 || !tile.shown || group.dockWindow.obscured) {
            growth.stop()
            tile.grow = target
            if (tile.leaving && target === 0) tile.forgetLater(tile.key)
            return
          }
          growth.to = target
          growth.restart()
        }

        onLeavingChanged: {
          if (leaving) {
            if (group.dockWindow.hovered === tile) group.dockWindow.hoverIcon(null, "")
            animateTo(0)
          } else {
            animateTo(1)
          }
        }
        onShownChanged: {
          if (leaving && !shown) forgetLater(key)
          if (shown && approval && !snapshot) Qt.callLater(group.captureNext)
        }
        Component.onCompleted: {
          if (leaving) {
            grow = 0
            forgetLater(key)
          } else if (group.dock.animates && !group.dockWindow.obscured && (group.built || group.animateInitial)) {
            // The plan may not count this card yet, so it is not shown so far.
            grow = 0
            growth.to = 1
            growth.restart()
          }
        }
        Component.onDestruction: {
          if (group && group.captureJob?.tile === tile) group.finishCapture(group.captureJob, null)
          if (group && group.dockWindow && group.dockWindow.hovered === tile) group.dockWindow.hoverIcon(null, "")
        }

        readonly property string appName: win && win.key ? group.dock.nameFor(win.key) : ""
        readonly property string tooltip: win ? Model.minimizedTooltip(appName, win.title) : ""
        readonly property bool hovered: mouse.containsMouse && tile.shown && tile.enabled && !group.dockWindow.dragging
        readonly property string hoverStyle: group.dock.config.hover
        onHoveredChanged: {
          if (hovered) group.dockWindow.hoverIcon(tile, tile.tooltip)
          else if (group.dockWindow.hovered === tile) group.dockWindow.hoverIcon(null, "")
        }

        readonly property var approval: {
          if (leaving || !win || !group.confirmed || group.confirmed.request !== group.request) return null
          const entry = group.confirmed.approved[win.address]
          return entry && entry === group.sources[win.address] && win.toplevel === entry.toplevel
            && win.monitor === entry.monitor ? entry : null
        }
        property var snapshot: null
        property int attempts: 0
        onApprovalChanged: {
          snapshot = null
          attempts = 0
          if (group.captureJob?.tile === tile) group.finishCapture(group.captureJob, null)
          if (approval && shown) Qt.callLater(group.captureNext)
        }
        readonly property bool hasFrame: !!snapshot && thumbnail.status === Image.Ready

        Loader {
          active: tile.hovered && tile.hoverStyle === "glow"
          anchors.centerIn: art
          sourceComponent: Component {
            Rectangle {
              anchors.centerIn: parent
              width: group.dockWindow.iconSize * 1.2
              height: width
              radius: width / 2
              color: group.dock.ink.accent
              opacity: 0.28
            }
          }
        }

        Item {
          id: art
          property real lift: tile.hovered && tile.hoverStyle === "lift" ? Math.round(group.dockWindow.iconSize * 0.18) : 0
          Behavior on lift { NumberAnimation { duration: group.dock.duration(140); easing.type: Easing.OutCubic } }
          x: Math.round((tile.cellWidth - width) / 2) + lift * group.inwardX
          y: Math.round((tile.cellHeight - height) / 2) + lift * group.inwardY
          width: group.dockWindow.iconSize
          height: width
          scale: tile.hovered && tile.hoverStyle === "scale" ? 1.15 : 1
          transformOrigin: group.popOrigin
          Behavior on scale { NumberAnimation { duration: group.dock.duration(120); easing.type: Easing.OutCubic } }

          Rectangle {
            id: cardBox
            anchors.centerIn: parent
            width: cardMask.width
            height: cardMask.height
            color: Commons.Color.background
            clip: true
            layer.enabled: cardMask.layer.enabled && tile.shown
            layer.smooth: true
            layer.effect: MultiEffect {
              maskEnabled: true
              maskSource: cardMask
              maskThresholdMin: 0.5
              maskSpreadAtMin: 1
            }

            // Fallback miniature window chrome while no captured frame is present.
            Item {
              anchors.fill: parent
              visible: !tile.hasFrame || thumbnail.opacity < 1

              Rectangle {
                anchors.fill: parent
                color: Util.alpha(Commons.Color.foreground, 0.08)
              }
              Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Math.max(3, Math.round(parent.height * 0.16))
                color: Util.alpha(Commons.Color.foreground, 0.14)
              }
              SmoothIcon {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: Math.round(parent.height * 0.06)
                readonly property int side: Math.max(10, Math.round(Math.min(parent.width, parent.height) * 0.56))
                width: side
                height: side
                sourceSize: Qt.size(side * 2, side * 2)
                source: tile.win && tile.win.key ? group.dock.iconFor(tile.win.key) : ""
              }
            }

            Image {
              id: thumbnail
              anchors.fill: parent
              source: tile.snapshot ? tile.snapshot.url : ""
              cache: false
              fillMode: Image.PreserveAspectCrop
              smooth: true
              mipmap: true
              opacity: tile.hasFrame ? 1 : 0
              Behavior on opacity { NumberAnimation { duration: group.dock.duration(160) } }
            }

            Rectangle {
              anchors.fill: parent
              radius: cardMask.radius
              color: "transparent"
              border.pixelAligned: false
              border.width: Model.stroke(1, group.dockWindow.pixelScale)
              border.color: Util.alpha(Commons.Color.foreground, 0.25)
            }
          }

          // Small app icon badge in the bottom-right corner of a snapshot.
          Loader {
            active: tile.hasFrame && !!tile.win && !!tile.win.key
            readonly property int badgeSize: Math.max(12, Math.round(group.dockWindow.iconSize * 0.44))
            width: badgeSize
            height: badgeSize
            x: Math.min(art.width - badgeSize, Math.round(cardBox.x + cardBox.width - badgeSize * 0.72))
            y: Math.min(art.height - badgeSize, Math.round(cardBox.y + cardBox.height - badgeSize * 0.72))
            z: 2
            sourceComponent: Component {
              SmoothIcon {
                anchors.fill: parent
                source: tile.win ? group.dock.iconFor(tile.win.key) : ""
                sourceSize: Qt.size(width * 2, height * 2)
              }
            }
          }
        }

        MouseArea {
          id: mouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onClicked: function(event) {
            if (!tile.win || tile.leaving) return
            group.dockWindow.hoverIcon(null, "")
            if (event.button === Qt.RightButton) group.dockWindow.openMinimizedMenu(tile, tile.win)
            else group.dock.restoreMinimized(tile.win, group.dockWindow.monitorWs)
          }
        }
      }
    }
  }
}
