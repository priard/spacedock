import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// Windows minimized to Omarchy's special:minimized workspace, shown as
// static miniature window cards at the dock's end (beside Trash). Draws its
// own leading hairline divider so both the divider and the tile smoothly open
// and close room from zero effective width (no pixel jump on enter or exit).
// Captures at most one static frame per visible tile once Hyprland confirms
// the relevant displays are awake, with immediate teardown on sleep or lock.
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
  readonly property int visibleCount: Math.min(dockWindow.fit.minimized || 0, slotCount)
  readonly property bool displayAwake: dock && dock.displayAwake !== undefined ? dock.displayAwake : true
  readonly property bool sessionLocked: !!(dock && dock.sessionLocked)

  // Smoothly interpolates the leading divider and strip gap from -stripGap
  // (0 effective width inside strip) to 1 + stripGap at full presence,
  // matching DockFit.js (`add(1); add(rowWidth)`) to the exact pixel at rest.
  readonly property real rowLength: visibleCount > 0 ? Math.max(0, row.naturalLength) : 0
  readonly property real presence: visibleCount > 0
    ? Math.min(1, Math.max(0, rowLength / Math.max(1, dockWindow.slotSize))) : 0
  readonly property real leadSpace: tileModel
    ? (1 + stripGap * 2) * presence - stripGap : 0
  readonly property real totalLength: visibleCount > 0 ? Math.round(leadSpace + rowLength) : 0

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
    Qt.callLater(function() { if (group) group.built = true })
  }

  // Eligible visible live tiles for a one-shot static thumbnail capture,
  // capped at Model.MINIMIZED_THUMBS. Only replace `sources` when the actual
  // set of (address, toplevel, monitor) entries changes so title updates never churn.
  readonly property var candidates: {
    var out = {}
    if (dock.config.minimizedPreviews === false) return out
    var limit = Math.min(group.visibleCount, Model.MINIMIZED_THUMBS)
    for (var i = 0; i < limit && i < group.windows.length; i++) {
      var w = group.windows[i]
      if (!w || !w.address || !w.toplevel) continue
      if (!Model.outputAwake(w.monitor, Quickshell.screens, Hyprland.monitors.values)) continue
      out[w.address] = { toplevel: w.toplevel, monitor: w.monitor }
    }
    return out
  }
  property var sources: ({})
  onCandidatesChanged: {
    var keys = Object.keys(candidates)
    var curKeys = Object.keys(sources)
    if (keys.length !== curKeys.length || keys.some(function(k) {
      var a = candidates[k], b = sources[k]
      return !b || a.toplevel !== b.toplevel || a.monitor !== b.monitor
    })) sources = candidates
  }

  readonly property bool readyToCheck: visible && dockWindow.shown && !dockWindow.obscured
    && displayAwake && !sessionLocked && Object.keys(sources).length > 0
    && Model.outputAwake(dockWindow.monitor, Quickshell.screens, Hyprland.monitors.values)

  // A new object invalidates any earlier approval, including after monitor
  // replug under the same connector name and id.
  readonly property var request: readyToCheck ? {
    sources: sources,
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
      var keys = Object.keys(r.sources)
      for (var i = 0; i < keys.length; i++) {
        var addr = keys[i]
        var entry = r.sources[addr]
        if (!entry || !entry.monitor) continue
        if (Model.checkedOutputsAwake(outputs, r.dock, { name: entry.monitor.name, id: entry.monitor.id }))
          approved[addr] = entry.toplevel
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

  // Leading hairline divider, matching DockWindow.Divider's crisp snapped stroke
  // while fading smoothly with group.presence.
  Item {
    id: leadDivider
    visible: !!group.tileModel && group.presence > 0
    opacity: group.presence
    width: group.vertical ? group.dockWindow.slotSize : 1
    height: group.vertical ? 1 : group.dockWindow.slotSize
    Rectangle {
      readonly property real scale: group.dockWindow.pixelScale || 1
      readonly property var line: leadDivider.visible
        ? Model.hairline((group.dockWindow.bodyStart || 0) + (group.parent ? (group.vertical ? group.parent.y : group.parent.x) : 0), scale)
        : ({ offset: 0, width: 1 })
      readonly property int span: Math.round(group.dockWindow.slotSize * 0.6)
      x: group.vertical ? Math.round((parent.width - width) / 2) : line.offset
      y: group.vertical ? line.offset : Math.round((parent.height - height) / 2)
      width: group.vertical ? span : line.width
      height: group.vertical ? line.width : span
      color: {
        if (group.dock && group.dock.dividerColor !== undefined) return group.dock.dividerColor
        var base = group.dock && group.dock.backdrop !== undefined ? group.dock.backdrop : group.dock.fill
        var d = Model.dockDivider(base)
        return Qt.rgba(d.r, d.g, d.b, d.a)
      }
    }
  }

  DockRow {
    id: row
    vertical: group.vertical
    spacing: group.dockWindow.iconGap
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
        readonly property int slot: group.dockWindow.slotSize
        visible: shown
        enabled: !leaving

        // 0 gone, 1 in place. Uses the same spacing-compensated length as
        // Section.qml so adjacent icons and the dock card glide smoothly on
        // every screen edge.
        property real grow: 1
        readonly property real length: grow < 1 ? (slot + row.spacing) * grow - row.spacing : slot
        readonly property real drift: (1 - grow) * Math.round(group.dockWindow.iconSize * 0.22)
        width: group.vertical ? slot : length
        height: group.vertical ? length : slot
        opacity: grow
        transform: [
          Scale {
            origin.x: tile.slot / 2
            origin.y: tile.slot / 2
            xScale: 0.78 + 0.22 * tile.grow
            yScale: xScale
          },
          Translate {
            // Centred in its opening/closing room while settling gently in from
            // the screen (or lifting back toward the screen when restored).
            x: (group.vertical ? 0 : (tile.width - tile.slot) / 2) + group.inwardX * tile.drift
            y: (group.vertical ? (tile.height - tile.slot) / 2 : 0) + group.inwardY * tile.drift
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

        function animateTo(target, ms) {
          var dur = group.dock.duration(ms)
          if (dur <= 0 || !tile.shown || group.dockWindow.obscured) {
            growth.stop()
            tile.grow = target
            if (tile.leaving && target === 0) tile.forgetLater(tile.key)
            return
          }
          growth.duration = dur
          growth.to = target
          growth.restart()
        }

        onLeavingChanged: {
          if (leaving) {
            if (group.dockWindow.hovered === tile) group.dockWindow.hoverIcon(null, "")
            animateTo(0, 190)
          } else {
            animateTo(1, 220)
          }
        }
        onShownChanged: if (leaving && !shown) forgetLater(key)
        Component.onCompleted: {
          if (leaving) {
            grow = 0
            forgetLater(key)
          } else if (group.dock.animates && !group.dockWindow.obscured && (group.built || group.animateInitial)) {
            grow = 0
            animateTo(1, 220)
          }
        }
        Component.onDestruction: if (group && group.dockWindow && group.dockWindow.hovered === tile) group.dockWindow.hoverIcon(null, "")

        readonly property var card: Model.minimizedCardSize(win ? win.size : null, group.dockWindow.iconSize)
        readonly property string appName: win && win.key ? group.dock.nameFor(win.key) : ""
        readonly property string tooltip: win ? Model.minimizedTooltip(appName, win.title) : ""
        readonly property bool hovered: mouse.containsMouse && tile.shown && !tile.leaving && !group.dockWindow.dragging
        readonly property string hoverStyle: group.dock.config.hover
        onHoveredChanged: group.dockWindow.hoverIcon(hovered ? tile : null, hovered ? tile.tooltip : "")

        readonly property var approvedEntry: !tile.leaving && group.confirmed && group.confirmed.request === group.request
          && win && win.address ? group.sources[win.address] : null
        readonly property var captureWindow: approvedEntry && group.confirmed.approved[win.address] === win.toplevel
          && win.monitor === approvedEntry.monitor ? win.toplevel : null
        readonly property bool hasFrame: !!capture.item && capture.item.hasContent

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
          x: Math.round((tile.slot - width) / 2) + lift * group.inwardX
          y: Math.round((tile.slot - height) / 2) + lift * group.inwardY
          width: group.dockWindow.iconSize
          height: width
          scale: tile.hovered && tile.hoverStyle === "scale" ? 1.15 : 1
          transformOrigin: group.popOrigin
          Behavior on scale { NumberAnimation { duration: group.dock.duration(120); easing.type: Easing.OutCubic } }

          Rectangle {
            id: cardBox
            anchors.centerIn: parent
            width: tile.card.width
            height: tile.card.height
            radius: Model.corner(Style.cornerRadius, 3)
            color: Commons.Color.background
            clip: true

            // Fallback miniature window chrome while no captured frame is present.
            Item {
              anchors.fill: parent
              visible: !capture.item || capture.item.opacity < 1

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

            Loader {
              id: capture
              anchors.centerIn: parent
              active: !!tile.captureWindow && tile.shown && !tile.leaving && group.displayAwake && !group.sessionLocked && !group.dockWindow.outputOff
              sourceComponent: ScreencopyView {
                id: view
                captureSource: tile.captureWindow
                live: false
                constraintSize: Qt.size(Math.max(1, Math.round(tile.card.width * 2)), Math.max(1, Math.round(tile.card.height * 2)))
                readonly property var frame: sourceSize.width > 0 && sourceSize.height > 0
                  ? Model.fitSize(sourceSize.width, sourceSize.height, tile.card.width, tile.card.height) : tile.card
                width: frame.width
                height: frame.height
                opacity: hasContent ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: group.dock.duration(160) } }
                Timer {
                  id: captureOnce
                  interval: 0
                  repeat: false
                  onTriggered: if (view.captureSource) view.captureFrame()
                }
                Component.onCompleted: if (captureSource) captureOnce.restart()
                onCaptureSourceChanged: if (captureSource) captureOnce.restart()
              }
            }

            Rectangle {
              anchors.fill: parent
              radius: cardBox.radius
              color: "transparent"
              border.width: 1
              border.color: tile.hovered ? group.dock.ink.accent : Util.alpha(Commons.Color.foreground, 0.25)
            }
          }

          // Small app icon badge in the bottom-right corner once the live
          // miniature frame is shown, matching macOS minimized windows.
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
