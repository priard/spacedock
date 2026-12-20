import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Lazy overlay window above the dock for popups, workspace previews, context
// menus, drag ghosts and poof smoke. Created on demand and destroyed once idle
// so the dock's permanent Wayland surface stays small.
PanelWindow {
  id: overlay

  required property var dockWindow
  readonly property var dock: dockWindow.dock

  screen: dockWindow.screen
  color: "transparent"
  WlrLayershell.namespace: "spacedock"
  WlrLayershell.layer: WlrLayer.Top
  // Keep the grab through » and its context menus. Exclusive ends the grab.
  readonly property bool wantsKeyboard: !dockWindow.obscured && (dockWindow.folderOpen || dockWindow.menuOpen)
  WlrLayershell.keyboardFocus: wantsKeyboard ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
  anchors { bottom: true; left: true; right: true }
  implicitHeight: dockWindow.dockExtent + dockWindow.popupRoom
  exclusionMode: ExclusionMode.Ignore

  readonly property real dockTopY: overlay.height - dockWindow.dockTopFromBottom
  readonly property real dockYOffset: overlay.height - dockWindow.height

  mask: Region {
    item: menuLoader.item && menuLoader.item.visible ? menuLoader.item : null
    Region { item: previewLoader.item && previewLoader.item.visible ? previewLoader.item : null }
    Region { item: folderLoader.item && folderLoader.item.visible ? folderLoader.item : null }
    Region { item: quickLookLoader.item && quickLookLoader.item.visible ? quickLookLoader.item : null }
    Region { item: overflowLoader.item }
  }

  HyprlandFocusGrab {
    active: overlay.wantsKeyboard
    windows: [dockWindow, overlay]
    onCleared: { dockWindow.closeMenu(); if (!dockWindow.draggingOut) dockWindow.closeFolder() }
  }

  // ---- drag ghost ---------------------------------------------------------

  // The dragged app or folder under the pointer. Pulled off the dock, it
  // shrinks and dims: let go now and it is unpinned.
  Image {
    id: dragGhost
    visible: dockWindow.iconDragging
    x: dockWindow.dragAt.x - width / 2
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
      var y = Math.max(overlay.dockYOffset + req.at.y, overlay.dockWindow.iconSize)
      item.play(Qt.point(req.at.x, y), req.source)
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
        section: Qt.binding(function() { return overlay.dockWindow.previewSection })
      })
    }
    onWantedChanged: if (wanted) load(); else setSource("")
    Component.onCompleted: if (wanted && !source.toString()) load()
    onLoaded: {
      // Over its section as it will be once open: the section opens from its
      // left edge, which stays put under the pointer.
      var p = item
      p.x = Qt.binding(function() {
        var sec = p.section
        var atX = sec ? overlay.dockWindow.bodyX + overlay.dockWindow.stripX(sec) + sec.openWidth / 2 : 0
        return Math.max(overlay.dockWindow.gap, Math.min(overlay.width - p.width - overlay.dockWindow.gap, Math.round(atX - p.width / 2)))
      })
      p.y = Qt.binding(function() { return overlay.dockTopY - p.height - overlay.dockWindow.gap })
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
        maxHeight: Qt.binding(function() { return overlay.dockTopY - overlay.dockWindow.gap * 2 })
      })
    }
    onWantedChanged: if (wanted && !source.toString()) load()
    Component.onCompleted: if (wanted && !source.toString()) load()
    onLoaded: {
      var pop = item
      pop.x = Qt.binding(function() {
        var _x = overlay.dockWindow.bodyX
        var anchor = overlay.dockWindow.popupAnchor(pop.folderItem)
        var at = anchor ? anchor.mapToItem(overlay.dockWindow.contentItem, anchor.width / 2, 0) : Qt.point(0, 0)
        return Math.max(overlay.dockWindow.gap, Math.min(overlay.width - pop.width - overlay.dockWindow.gap, Math.round(at.x - pop.anchorX)))
      })
      pop.y = Qt.binding(function() { return overlay.dockTopY - pop.height - overlay.dockWindow.gap })
    }
  }

  // Prefer the top when it fits. In tight spaces compare the available
  // height above the caption with the width beside the folder.
  Loader {
    id: quickLookLoader
    readonly property bool wanted: !!folderLoader.item && folderLoader.item.visible && !!folderLoader.item.lookEntry
    z: 7
    function load() {
      setSource(Qt.resolvedUrl("QuickLook.qml"), {
        dock: overlay.dock,
        entry: Qt.binding(function() {
          var fp = folderLoader.item
          return fp && fp.visible ? fp.lookEntry : null
        })
      })
    }
    onWantedChanged: if (wanted) load(); else setSource("")
    Component.onCompleted: if (wanted && !source.toString()) load()
    onLoaded: {
      var ql = item
      function metrics() {
        var fp = folderLoader.item
        var above = fp ? Math.max(0, fp.roomHeight - fp.height - fp.gap) : 0
        var sideRoom = fp ? Math.max(0, Math.max(fp.x, overlay.width - fp.x - fp.width) - fp.gap * 2) : 0
        var onTop = above >= 260 || above - ql.captionH > sideRoom
        return { fp: fp, above: above, sideRoom: sideRoom, onTop: onTop }
      }
      ql.maxW = Qt.binding(function() {
        var m = metrics()
        return m.onTop ? Math.min(overlay.width * 0.5, 900) : Math.min(m.sideRoom, 900)
      })
      ql.maxH = Qt.binding(function() {
        var m = metrics()
        return m.onTop ? m.above : m.fp ? m.fp.roomHeight : 0
      })
      ql.x = Qt.binding(function() {
        var m = metrics(), fp = m.fp
        if (!fp) return 0
        return m.onTop
          ? Math.max(overlay.dockWindow.gap, Math.min(overlay.width - ql.width - overlay.dockWindow.gap, fp.x + fp.anchorX - ql.width / 2))
          : fp.x >= overlay.width - fp.x - fp.width ? fp.x - ql.width - overlay.dockWindow.gap
          : fp.x + fp.width + overlay.dockWindow.gap
      })
      ql.y = Qt.binding(function() {
        var m = metrics(), fp = m.fp
        return !fp ? 0 : m.onTop ? fp.y - ql.height - overlay.dockWindow.gap : overlay.dockTopY - ql.height - overlay.dockWindow.gap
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
        maxWidth: Qt.binding(function() { return overlay.width - 2 * dockWindow.gap }),
        maxHeight: Qt.binding(function() {
          return Math.min(overlay.dockTopY, dockWindow.screen ? dockWindow.screen.height - dockWindow.dockTopFromBottom : overlay.dockTopY)
            - 2 * dockWindow.gap
        })
      })
    }
    onWantedChanged: if (wanted) load(); else setSource("")
    Component.onCompleted: if (wanted && !source.toString()) load()
    onLoaded: {
      var om = item
      om.x = Qt.binding(function() {
        return Math.max(dockWindow.gap, Math.min(overlay.width - om.width - dockWindow.gap,
          dockWindow.bodyX + dockWindow.stripX(dockWindow.overflowButton) + dockWindow.overflowButton.width - om.width))
      })
      om.y = Qt.binding(function() { return overlay.dockTopY - om.height - dockWindow.gap })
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
}
