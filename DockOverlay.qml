import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons

// Lazy overlay window above the dock for popups, workspace previews, context
// menus, drag ghosts and poof smoke. Created on demand and destroyed once idle
// so the dock's permanent Wayland surface stays small.
PanelWindow {
  id: overlay

  required property var dockWindow
  readonly property var dock: dockWindow.dock

  screen: dockWindow.screen
  color: "transparent"
  // Popups overlap app windows even when the dock reserves its own space.
  WlrLayershell.namespace: "spacedock-overlay"
  WlrLayershell.layer: WlrLayer.Top
  // Keep the grab through » and its context menus. Exclusive ends the grab.
  readonly property bool wantsKeyboard: !dockWindow.obscured && (dockWindow.folderOpen || dockWindow.menuOpen)
  WlrLayershell.keyboardFocus: wantsKeyboard ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
  anchors {
    top: dockWindow.position !== "bottom"
    bottom: dockWindow.position !== "top"
    left: dockWindow.position !== "right"
    right: dockWindow.position !== "left"
  }
  readonly property bool vertical: dockWindow.vertical
  implicitWidth: vertical ? dockWindow.dockExtent + dockWindow.popupRoom : 0
  implicitHeight: vertical ? 0 : dockWindow.dockExtent + dockWindow.popupRoom
  exclusionMode: ExclusionMode.Ignore

  // Unlike the dock, this surface spans the reserved areas. Map panel
  // coordinates into it and keep every popup inside the same free rectangle.
  readonly property int gap: dockWindow.gap
  readonly property int screenX: screen && dockWindow.position === "right" ? screen.width - width : 0
  readonly property int screenY: screen && dockWindow.position === "bottom" ? screen.height - height : 0
  readonly property real dockXOffset: dockWindow.screenX - screenX
  readonly property real dockYOffset: dockWindow.screenY - screenY
  function inset(edge, outside) {
    if (dockWindow.position === edge) return dockWindow.dockExtent
    const bar = dockWindow.barEdge === edge ? dockWindow.barSize : 0
    return Math.max(0, bar - outside)
  }
  readonly property real minX: gap + inset("left", screenX)
  readonly property real minY: gap + inset("top", screenY)
  readonly property real maxX: width - gap - inset("right", screen ? screen.width - width - screenX : 0)
  readonly property real maxY: height - gap - inset("bottom", screen ? screen.height - height - screenY : 0)
  readonly property real roomWidth: Math.max(0, maxX - minX)
  readonly property real roomHeight: Math.max(0, maxY - minY)

  // Centre on the triggering item along the edge, or use a custom
  // attachment point for fans, expanding workspaces and the overflow list.
  function placement(item, anchor, offset, centre) {
    const w = dockWindow
    const at = w.startInset + (centre === undefined ? w.itemCentre(w.popupAnchor(anchor)) : centre)
    const start = Math.round(at - (offset === undefined ? w.lengthOf(item) / 2 : offset))
    return vertical
      ? Qt.point(w.leading ? minX : maxX - item.width, Math.max(minY, Math.min(maxY - item.height, start)))
      : Qt.point(Math.max(minX, Math.min(maxX - item.width, start)), w.leading ? minY : maxY - item.height)
  }
  function place(item, compute) {
    item.x = Qt.binding(function() { return compute().x })
    item.y = Qt.binding(function() { return compute().y })
  }

  mask: Region {
    item: menuLoader.item && menuLoader.item.visible ? menuLoader.item : null
    Region { item: previewLoader.item && previewLoader.item.visible ? previewLoader.item : null }
    Region { item: folderLoader.item && folderLoader.item.visible ? folderLoader.item : null }
    Region { item: quickLookLoader.item && quickLookLoader.item.visible ? quickLookLoader.item : null }
    Region { item: overflowLoader.item }
    Region { item: onboardingLoader.item && onboardingLoader.item.visible ? onboardingLoader.item : null }
  }

  HyprlandFocusGrab {
    active: overlay.wantsKeyboard
    windows: [dockWindow, overlay]
    onCleared: { dockWindow.closeMenu(); if (!dockWindow.draggingOut) dockWindow.closeFolder() }
  }

  // ---- drag ghost ---------------------------------------------------------

  // The dragged app or folder under the pointer. Pulled off the dock, it
  // shrinks and dims: let go now and it is unpinned.
  SmoothIcon {
    id: dragGhost
    metrics: dockWindow.iconMetrics
    visible: dockWindow.iconDragging
    x: overlay.dockXOffset + dockWindow.dragAt.x - width / 2
    y: overlay.dockYOffset + dockWindow.dragAt.y - height / 2
    width: dockWindow.iconSize
    height: dockWindow.iconSize
    sourceSize: Qt.size(width * 2, height * 2)
    fillMode: Image.PreserveAspectFit
    source: !dockWindow.iconDragging ? ""
      : dockWindow.dragFolder >= 0 ? dock.folderIconSource((dock.config.folders[dockWindow.dragFolder] || {}).icon)
      : dock.iconFor(dockWindow.dragKey)
    readonly property bool armed: dockWindow.dropTarget === "" && (dockWindow.dragFolder >= 0 || !!dock.pinnedAt(dockWindow.dragKey))
    opacity: armed ? 0.4 : 0.9
    scale: armed ? 0.82 : 1
    Behavior on scale { NumberAnimation { duration: dock.duration(140); easing.type: Easing.OutCubic } }
    z: 10
  }

  // ---- poof ---------------------------------------------------------------

  Loader {
    id: poofLoader
    readonly property bool wanted: dockWindow.poofRunning
    z: 20
    function playReq() {
      var req = overlay.dockWindow.poofRequest
      if (!item || !req) return
      const r = overlay.dockWindow.iconSize
      const x = Math.max(r, Math.min(overlay.width - r, overlay.dockXOffset + req.at.x))
      const y = Math.max(r, Math.min(overlay.height - r, overlay.dockYOffset + req.at.y))
      item.play(Qt.point(x, y), req.source)
      if (!item.visible) overlay.dockWindow.poofRunning = false
    }
    function load() {
      setSource(Qt.resolvedUrl("Poof.qml"), {
        dock: overlay.dock,
        size: Qt.binding(function() { return overlay.dockWindow.iconSize })
      })
    }
    onWantedChanged: if (wanted) load(); else setSource("")
    Component.onCompleted: if (wanted && !source.toString()) load()
    onLoaded: playReq()
    Connections {
      target: overlay.dockWindow
      function onPoofRequestChanged() { poofLoader.playReq() }
    }
    Connections {
      target: poofLoader.item
      function onVisibleChanged() {
        if (poofLoader.item && !poofLoader.item.visible) overlay.dockWindow.poofRunning = false
      }
    }
  }

  // ---- workspace preview --------------------------------------------------

  Loader {
    id: previewLoader
    readonly property bool wanted: dockWindow.previewOpen
    z: 5
    function load() {
      setSource(Qt.resolvedUrl("Preview.qml"), {
        dockWindow: overlay.dockWindow,
        maxWidth: Qt.binding(function() { return overlay.roomWidth }),
        maxHeight: Qt.binding(function() { return overlay.roomHeight }),
        section: Qt.binding(function() { return overlay.dockWindow.previewSection })
      })
    }
    onWantedChanged: if (wanted) load(); else setSource("")
    Component.onCompleted: if (wanted && !source.toString()) load()
    onLoaded: {
      const p = item
      overlay.place(p, function() {
        const sec = p.section, w = overlay.dockWindow
        const at = sec ? w.bodyStart + w.stripStart(sec) + sec.openLength / 2 : 0
        return overlay.placement(p, sec, undefined, at)
      })
    }
  }

  // ---- folder popup & Quick Look ------------------------------------------

  Loader {
    id: folderLoader
    // Keep the popup warm while DockOverlay stays alive (2 s idle), avoiding
    // repeated teardown/rebuilds when browsing stacks back-to-back.
    readonly property bool wanted: dockWindow.folderOpen
    z: 6
    function load() {
      setSource(Qt.resolvedUrl("FolderPopup.qml"), {
        dockWindow: overlay.dockWindow,
        folderItem: Qt.binding(function() { return overlay.dockWindow.openFolderItem }),
        maxWidth: Qt.binding(function() { return overlay.roomWidth }),
        maxHeight: Qt.binding(function() { return overlay.roomHeight })
      })
    }
    onWantedChanged: if (wanted && !source.toString()) load()
    Component.onCompleted: if (wanted && !source.toString()) load()
    onLoaded: {
      const pop = item
      overlay.place(pop, function() {
        return overlay.placement(pop, pop.folderItem, overlay.vertical ? pop.height / 2 : pop.anchorX)
      })
    }
  }

  // Quick Look uses the largest useful space next to the open folder,
  // favouring the inward direction when it can show a full thumbnail.
  readonly property var lookRoom: {
    const fp = folderLoader.item
    if (!fp || !fp.lookEntry) return null
    const sides = [
      { edge: "left", width: fp.x - gap - minX, height: roomHeight },
      { edge: "right", width: maxX - fp.x - fp.width - gap, height: roomHeight },
      { edge: "top", width: roomWidth, height: fp.y - gap - minY },
      { edge: "bottom", width: roomWidth, height: maxY - fp.y - fp.height - gap }
    ]
    const inward = vertical ? (dockWindow.leading ? "right" : "left") : (dockWindow.leading ? "bottom" : "top")
    function score(side) {
      const size = Math.min(side.width, side.height - 44)
      return side.edge === inward && size >= 216 ? Infinity : size
    }
    return sides.reduce(function(best, side) { return score(side) > score(best) ? side : best })
  }
  Loader {
    id: quickLookLoader
    readonly property bool wanted: !!folderLoader.item && folderLoader.item.visible && !!folderLoader.item.lookEntry
    z: 7
    function load() {
      setSource(Qt.resolvedUrl("QuickLook.qml"), {
        dock: overlay.dock,
        pixelScale: Qt.binding(function() { return overlay.dockWindow.pixelScale || 1 }),
        maxW: Qt.binding(function() { return overlay.lookRoom ? Math.min(900, overlay.lookRoom.width) : 0 }),
        maxH: Qt.binding(function() { return overlay.lookRoom ? overlay.lookRoom.height : 0 }),
        entry: Qt.binding(function() {
          var fp = folderLoader.item
          return fp && fp.visible ? fp.lookEntry : null
        })
      })
    }
    onWantedChanged: if (wanted) load(); else setSource("")
    Component.onCompleted: if (wanted && !source.toString()) load()
    onLoaded: {
      const ql = item
      overlay.place(ql, function() {
        const fp = folderLoader.item, side = overlay.lookRoom
        if (!fp || !side) return Qt.point(0, 0)
        const x = side.edge === "left" ? fp.x - ql.width - overlay.gap
          : side.edge === "right" ? fp.x + fp.width + overlay.gap : fp.x + fp.anchorX - ql.width / 2
        const y = side.edge === "top" ? fp.y - ql.height - overlay.gap
          : side.edge === "bottom" ? fp.y + fp.height + overlay.gap : fp.y + (fp.height - ql.height) / 2
        return Qt.point(Math.max(overlay.minX, Math.min(overlay.maxX - ql.width, Math.round(x))),
          Math.max(overlay.minY, Math.min(overlay.maxY - ql.height, Math.round(y))))
      })
    }
  }

  // ---- overflow and context menu ------------------------------------------

  Loader {
    id: overflowLoader
    readonly property bool wanted: dockWindow.overflowOpen
    focus: true
    z: 8
    function load() {
      setSource(Qt.resolvedUrl("OverflowMenu.qml"), {
        dockWindow: overlay.dockWindow,
        maxWidth: Qt.binding(function() { return overlay.roomWidth }),
        maxHeight: Qt.binding(function() { return overlay.roomHeight })
      })
    }
    onWantedChanged: if (wanted) load(); else setSource("")
    Component.onCompleted: if (wanted && !source.toString()) load()
    onLoaded: {
      const om = item
      overlay.place(om, function() {
        const w = overlay.dockWindow, button = w.overflowButton
        return overlay.placement(om, button, w.lengthOf(om) - w.lengthOf(button) / 2)
      })
    }
  }

  Loader {
    id: menuLoader
    readonly property bool wanted: dockWindow.menuOpen && !dockWindow.overflowOpen
    z: 8
    function load() {
      setSource(Qt.resolvedUrl("ContextMenu.qml"), {
        overlay: overlay,
        dockWindow: overlay.dockWindow
      })
    }
    // A Loader is a focus scope. Its focused child still handles the
    // folder's keys when a temporary context menu gives the scope back.
    onWantedChanged: {
      if (wanted) load()
      else {
        setSource("")
        if (folderLoader.item && folderLoader.item.visible) folderLoader.forceActiveFocus()
      }
    }
    Component.onCompleted: if (wanted && !source.toString()) load()
  }

  // ---- one-time onboarding popover ----------------------------------------

  Loader {
    id: onboardingLoader
    readonly property bool wanted: dockWindow.onboardingOpen
    z: 9
    function load() {
      setSource(Qt.resolvedUrl("OnboardingPopup.qml"), {
        dockWindow: overlay.dockWindow,
        maxWidth: Qt.binding(function() { return overlay.roomWidth }),
        maxHeight: Qt.binding(function() { return overlay.roomHeight })
      })
    }
    onWantedChanged: if (wanted) load(); else setSource("")
    Component.onCompleted: if (wanted && !source.toString()) load()
    onLoaded: {
      const card = item
      overlay.place(card, function() {
        const w = overlay.dockWindow, btn = w.appsAnchor
        if (btn && btn.visible) {
          const offset = Math.max(w.lengthOf(btn) / 2, Math.round(24 * Style.fontScale))
          return overlay.placement(card, btn, offset)
        }
        return overlay.placement(card, w.bodyItem, 0, w.bodyStart)
      })
      card.anchorOffset = Qt.binding(function() {
        const w = overlay.dockWindow, btn = w.appsAnchor
        const target = btn && btn.visible
          ? w.startInset + w.itemCentre(w.popupAnchor(btn))
          : w.startInset + w.bodyStart + w.fit.edge + w.cellSize / 2
        return target - (overlay.vertical ? card.y : card.x)
      })
    }
  }
}
