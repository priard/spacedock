import QtQuick
import qs.Commons
import "Model.js" as Model

// A folder on the dock: its icon, or with "stack" its newest files piled up.
// Opening it or changing a watched stack refreshes its contents.
// Left click shows the contents, right click the menu.
// A plugged-in drive is one too, which stays put: it leaves when ejected.
Item {
  id: folderIcon

  required property var dockWindow
  required property var modelData
  required property int index
  readonly property var folder: modelData
  readonly property bool drive: !!folder.disk
  readonly property var dock: dockWindow.dock
  readonly property string path: dock.expandPath(folder.path)

  readonly property alias listing: files.result
  readonly property alias entries: files.entries
  readonly property bool stack: folder.display === "stack" && entries.length > 0

  width: dockWindow.cellWidth
  height: dockWindow.cellHeight

  readonly property bool hovered: mouse.containsMouse && !dockWindow.dragging
  onHoveredChanged: dockWindow.hoverIcon(hovered && dockWindow.openFolderItem !== folderIcon ? this : null, folder.name)

  readonly property bool popupOpen: dockWindow.openFolderItem === folderIcon
  property string nestedPath: ""
  // The Loader can destroy the popup before its Binding gets to reset us.
  onPopupOpenChanged: if (!popupOpen) nestedPath = ""

  FolderListing {
    id: files
    dock: folderIcon.dock
    path: folderIcon.path
    sort: folderIcon.folder.sort
    limit: folderIcon.popupOpen && !folderIcon.nestedPath ? Model.SHOWN_MAX : folderIcon.folder.display === "stack" ? 3 : 0
  }
  function refresh() { files.refresh() }
  function startOpenScan() { if (!nestedPath) files.openNow(); else files.refresh() }

  Item {
    id: art
    anchors.centerIn: parent
    width: folderIcon.dockWindow.iconSize
    height: width
    opacity: !folderIcon.drive && folderIcon.dockWindow.dragging && folderIcon.dockWindow.dragFolder === folderIcon.index ? 0.25 : 1
    scale: folderIcon.dropOver ? 1.15 : folderIcon.hovered && folderIcon.dock.config.hover === "scale" ? 1.15 : 1
    transformOrigin: folderIcon.dockWindow.popOrigin
    property real lift: folderIcon.hovered && folderIcon.dock.config.hover === "lift" ? Math.round(width * 0.18) : 0
    anchors.horizontalCenterOffset: (folderIcon.dockWindow.iconOffset + lift) * folderIcon.dockWindow.inwardX
    anchors.verticalCenterOffset: (folderIcon.dockWindow.iconOffset + lift) * folderIcon.dockWindow.inwardY
    Behavior on lift { NumberAnimation { duration: folderIcon.dock.duration(140); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: folderIcon.dock.duration(120); easing.type: Easing.OutCubic } }

    SmoothIcon {
      metrics: folderIcon.dockWindow.iconMetrics
      anchors.fill: parent
      visible: !folderIcon.stack
      sourceSize: Qt.size(width * 2, height * 2)
      fillMode: Image.PreserveAspectFit
      source: !folderIcon.stack ? folderIcon.dock.folderIconSource(folderIcon.folder.icon) : ""
    }

    // The newest three, the first on top, each turned a little.
    Repeater {
      model: folderIcon.stack ? Math.min(3, folderIcon.entries.length) : 0
      delegate: FileThumb {
        required property int index
        entry: folderIcon.entries[index]
        dock: folderIcon.dock
        raised: true
        anchors.centerIn: parent
        // Fit the whole fan at its largest tilt (8 degrees). Equal sizes
        // keep the back corners visible behind a square front thumbnail.
        width: parent.width * (folderIcon.entries.length > 1 ? 0.88 : 1)
        height: width
        anchors.alignWhenCentered: false
        sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
        z: 3 - index
        rotation: [0, -8, 7][index]
      }
    }
  }

  // Files dropped on the folder are copied into it.
  readonly property bool dropOver: dockWindow.dropOwner === drop
  readonly property alias fileDrop: drop
  Item {
    id: drop
    anchors.fill: parent
    function key() { return "folder:" + folderIcon.dockWindow.folderKey(folderIcon.folder) }
    function submit(paths) {
      var w = folderIcon.dockWindow
      var selected = w.folderKey(folderIcon.folder)
      var folders = folderIcon.drive ? folderIcon.dock.driveFolders : folderIcon.dock.config.folders
      if (!folders.some(d => w.folderKey(d) === selected)) return false
      folderIcon.dock.copyInto(folderIcon.folder, paths)
      return true
    }
  }

  Rectangle {
    anchors.fill: parent
    radius: Model.corner(Style.cornerRadius, 8)
    color: Style.hoverFill
    border.pixelAligned: false
    border.width: Model.stroke(1, folderIcon.dockWindow.pixelScale)
    border.color: folderIcon.dock.ink.accent
    visible: folderIcon.dropOver
  }

  // A press that moves becomes a drag: let go off the dock, the folder leaves it.
  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    property point pressAt
    property bool moved: false
    onPressed: function(event) {
      pressAt = Qt.point(event.x, event.y)
      moved = false
    }
    onPositionChanged: function(event) {
      if (!pressed || !(pressedButtons & Qt.LeftButton) || folderIcon.drive) return
      var p = mapToItem(folderIcon.dockWindow.contentItem, event.x, event.y)
      if (!moved && Math.hypot(event.x - pressAt.x, event.y - pressAt.y) > 6) {
        moved = true
        folderIcon.dockWindow.startDrag("", -1, p, folderIcon.index)
      }
      if (moved) folderIcon.dockWindow.moveDrag(p)
    }
    onReleased: function(event) {
      if (moved) {
        folderIcon.dockWindow.endDrag(mapToItem(folderIcon.dockWindow.contentItem, event.x, event.y))
        moved = false
        return
      }
      if (!containsMouse) return
      if (event.button === Qt.RightButton) folderIcon.dockWindow.openFolderMenu(folderIcon)
      else folderIcon.dockWindow.toggleFolder(folderIcon)
    }
    onCanceled: if (moved) { folderIcon.dockWindow.cancelDrag(); moved = false }
  }
}
