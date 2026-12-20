import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// Context menu for apps, folders, drives, devices, Trash and dock settings.
// Loaded lazily by DockOverlay so opening folders, previews or drags allocates
// no menu, badge or tree QML objects.
Rectangle {
  id: menu
  objectName: "spacedockMenu"

  required property var overlay
  required property var dockWindow
  readonly property var dock: dockWindow.dock

  property int currentIndex: -1
  property var windowGroup: null
  property var collapsedGroups: ({})

  function isCollapsed(map, id) {
    return !!id && Object.prototype.hasOwnProperty.call(map, id) && !!map[id]
  }
  function isHidden(index) {
    var e = dockWindow.menuEntries[index]
    return !!(e && isCollapsed(collapsedGroups, e.parentGroup))
  }
  function toggleGroup(groupId, collapse) {
    var next = Object.assign({}, collapsedGroups)
    var want = collapse === undefined ? !isCollapsed(next, groupId) : !!collapse
    if (want) next[groupId] = true
    else delete next[groupId]
    collapsedGroups = next
    menuColumn.forceLayout()
    Qt.callLater(ensureVisible)
  }
  function resetSelection() {
    const entries = dockWindow.menuEntries
    // checkMenuWindows updates each original row by toplevel. Only
    // a different menu needs a fresh selection and scroll position.
    if (windowGroup && windowGroup === entries[0]) return
    windowGroup = entries[0]?.choices ? entries[0] : null
    collapsedGroups = ({})
    function safe(e) { return e.header === undefined && !e.destructive }
    var index = entries.findIndex(e => safe(e) && e.defaultAction === true)
    if (index < 0) index = entries.findIndex(e => safe(e) && !e.toggle)
    // A submenu starts with Back. Never preselect a destructive action.
    currentIndex = index >= 0 ? index : entries.findIndex(safe)
    menuView.cancelFlick()
    menuView.contentY = 0
    Qt.callLater(ensureVisible)
  }
  function ensureVisible() {
    var row = menuRows.itemAt(currentIndex)
    if (!row) return
    menuColumn.forceLayout()
    var above = menuRows.itemAt(currentIndex - 1)
    const entries = dockWindow.menuEntries
    const top = above && entries[currentIndex - 1]?.header !== undefined
      && row.height + above.height <= menuView.height ? above.y : row.y
    if (top < menuView.contentY) menuView.contentY = top
    else if (row.y + row.height > menuView.contentY + menuView.height)
      menuView.contentY = row.y + row.height - menuView.height
  }
  function moveSelection(step) {
    const entries = dockWindow.menuEntries
    var index = currentIndex < 0 && step < 0 ? entries.length : currentIndex
    for (let n = 0; n < entries.length; n++) {
      index = (index + step + entries.length) % entries.length
      if (entries[index].header === undefined && !isHidden(index)) { currentIndex = index; break }
    }
  }
  function activate(index, clickY) {
    const window = dockWindow
    const entries = window.menuEntries
    var entry = entries[index]
    if (!entry || entry.header !== undefined || isHidden(index)) return
    if (entry.toggle) {
      toggleGroup(entry.groupId)
      currentIndex = index
      return
    }
    if (entry.submenu) window.menuEntries = window.submenuEntries(entries, index)
    else if (entry.back) {
      window.menuEntries = entry.back
      currentIndex = entry.backIndex
    } else {
      menuColumn.forceLayout()
      const row = menuRows.itemAt(index)
      if (!row) return
      const top = row.y - menuView.contentY
      if (top < 0 || top + row.height > menuView.height) {
        // Return may arrive before the selection has scrolled into view.
        // Reveal it first and require another press, as in ».
        if (clickY === undefined && index === currentIndex) {
          menuView.cancelFlick()
          ensureVisible()
          return
        }
        // Only an ordinary pointer action can use a clipped row.
        const hit = clickY >= 0 && clickY < row.height
          && top + clickY >= 0 && top + clickY < menuView.height
        if (entry.destructive || !hit) {
          window.closeMenu()
          return
        }
      }
      const action = entry.run
      window.closeMenu()
      action()
    }
  }
  function back() {
    const first = dockWindow.menuEntries[0]
    if (first && first.back) activate(0)
    else dockWindow.closeMenu()
  }
  Component.onCompleted: { resetSelection(); forceActiveFocus() }
  onCurrentIndexChanged: Qt.callLater(ensureVisible)
  Keys.onUpPressed: moveSelection(-1)
  Keys.onDownPressed: moveSelection(1)
  Keys.onReturnPressed: activate(currentIndex)
  Keys.onEnterPressed: activate(currentIndex)
  Keys.onSpacePressed: activate(currentIndex)
  Keys.onRightPressed: {
    var cur = dockWindow.menuEntries[currentIndex]
    if (cur?.submenu) activate(currentIndex)
    else if (cur?.toggle && isCollapsed(collapsedGroups, cur.groupId)) toggleGroup(cur.groupId, false)
  }
  Keys.onLeftPressed: {
    var cur = dockWindow.menuEntries[currentIndex]
    if (cur?.toggle && !isCollapsed(collapsedGroups, cur.groupId)) toggleGroup(cur.groupId, true)
    else if (cur?.parentGroup) {
      var parent = dockWindow.menuEntries.findIndex(e => e.toggle && e.groupId === cur.parentGroup)
      toggleGroup(cur.parentGroup, true)
      if (parent >= 0) currentIndex = parent
    } else back()
  }
  Keys.onEscapePressed: back()

  component ProjectBadge: Item {
    id: badge
    property var icon: null
    property real size: 16
    property color surface: Commons.Color.menu.background
    readonly property string kind: icon && icon.kind ? icon.kind : ""
    readonly property bool showImage: kind === "file" && !!icon.url && img.status !== Image.Error
    readonly property bool showEmoji: kind === "emoji" && !!icon.emoji
    readonly property bool showMonogram: !showImage && !showEmoji && !!icon && !!icon.text
    readonly property color tone: showMonogram ? Model.t3ProjectColorHex(icon.color, surface) : "transparent"
    width: size
    height: size

    Image {
      id: img
      visible: badge.showImage
      anchors.fill: parent
      source: badge.kind === "file" && badge.icon.url ? badge.icon.url : ""
      sourceSize: Qt.size(Math.round(badge.size * 2), Math.round(badge.size * 2))
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      smooth: true
      mipmap: true
    }
    Text {
      visible: badge.showEmoji
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: badge.showEmoji ? badge.icon.emoji : ""
      font.pixelSize: Math.round(badge.size * 0.84)
    }
    Rectangle {
      visible: badge.showMonogram
      anchors.fill: parent
      radius: Model.corner(Style.cornerRadius, Math.max(2, Math.round(badge.size * 0.25)))
      color: Util.alpha(badge.tone, 0.16)
      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: badge.showMonogram ? badge.icon.text : ""
        color: badge.tone
        font.family: "monospace"
        font.bold: true
        font.pixelSize: Math.max(7, Math.round(badge.size * (text.length === 1 ? 0.62 : 0.48)))
      }
    }
  }

  function cssColor(c) {
    return "rgb(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ")"
  }
  readonly property string chevronNormal: "data:image/svg+xml;utf8," + encodeURIComponent(Model.chevronSvg(cssColor(Commons.Color.menu.text)))
  readonly property string chevronSelected: "data:image/svg+xml;utf8," + encodeURIComponent(Model.chevronSvg(cssColor(Commons.Color.menu.selectedText)))

  // The text should stay legible when the strip needs smaller icons.
  readonly property real unit: Math.max(dockWindow.iconSize, 34 * Style.fontScale)
  readonly property real pixelScale: dockWindow.pixelScale || 1
  readonly property int rowGutter: Math.round(unit * 0.55)
  readonly property int trunkCenter: Style.spacing.rowPaddingX + Math.round(unit * 0.16)
  readonly property var trunkLine: Model.hairline(trunkCenter, pixelScale)
  readonly property real rowRadius: Model.corner(Style.cornerRadius, 4)
  readonly property real groupBadgeSize: Math.round(unit * 0.32)
  readonly property real noteBadgeSize: Math.round(unit * 0.36)
  readonly property point at: {
    var _x = dockWindow.bodyX
    var anchor = dockWindow.popupAnchor(dockWindow.menuAnchor)
    return anchor ? anchor.mapToItem(dockWindow.contentItem, anchor.width / 2, 0) : Qt.point(0, 0)
  }
  readonly property var sectionChecks: Model.menuSectionChecks(dockWindow.menuEntries)
  visible: dockWindow.menuOpen
  x: Math.max(dockWindow.gap, Math.min(overlay.width - width - dockWindow.gap, Math.round(at.x - width / 2)))
  y: overlay.dockTopY - height - dockWindow.gap
  // From the widest text, never from the rows (they take the menu's width).
  readonly property real widest: {
    var w = 0
    for (var i = 0; i < menuColumn.children.length; i++) w = Math.max(w, menuColumn.children[i].textWidth || 0)
    return w
  }
  readonly property real maxWidth: Math.min(Math.max(0, overlay.width - dockWindow.gap * 2),
    Math.max(Math.round(Style.spacing.dropdownWidth * 1.5), Math.round(menu.unit * 9.5)) + Style.spacing.sm * 2)
  readonly property real maxMetaWidth: Math.round(maxWidth * 0.34)
  readonly property real room: Math.min(overlay.height, overlay.screen ? overlay.screen.height : overlay.height)
    - dockWindow.dockTopFromBottom - dockWindow.gap * 2
  width: Math.min(maxWidth,
    Math.max(Style.spacing.dropdownWidth * 0.75, widest + Style.spacing.rowPaddingX * 2) + Style.spacing.sm * 2)
  height: Math.min(Math.max(0, room), menuColumn.implicitHeight + Style.spacing.sm * 2)
  radius: Model.corner(Style.cornerRadius, 8)
  color: Commons.Color.menu.background
  border.width: Style.normalBorderWidth
  border.color: Commons.Color.menu.border

  Flickable {
    id: menuView
    anchors.fill: parent
    anchors.margins: Style.spacing.sm
    contentWidth: width
    contentHeight: menuColumn.implicitHeight
    onHeightChanged: Qt.callLater(menu.ensureVisible)
    onContentHeightChanged: Qt.callLater(menu.ensureVisible)
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    clip: true
    Connections {
      target: menu.dockWindow
      function onMenuEntriesChanged() { menu.resetSelection() }
    }

    Column {
      id: menuColumn
      width: menuView.width
      Repeater {
        id: menuRows
        model: menu.dockWindow.menuEntries
        // A header names the group below it (an empty one draws a
        // hairline divider); a toggle row folds its tree children; a
        // checked entry is the current choice.
        delegate: Rectangle {
          id: row
          required property int index
          required property var modelData
          readonly property bool header: modelData.header !== undefined
          readonly property bool separator: header && !modelData.header
          readonly property bool toggle: !!modelData.toggle
          readonly property bool treeChild: !!modelData.parentGroup
          readonly property bool collapsed: toggle && menu.isCollapsed(menu.collapsedGroups, modelData.groupId)
          readonly property bool hidden: treeChild && menu.isCollapsed(menu.collapsedGroups, modelData.parentGroup)
          readonly property bool selected: menu.activeFocus && index === menu.currentIndex
          readonly property bool checks: !!menu.sectionChecks[index]
          readonly property bool hasProjectBadge: toggle && !!modelData.projectIcon
          readonly property bool hasRowAgent: !header && !toggle && !!modelData.state
          readonly property bool hasGroupBadge: collapsed && !!modelData.state
          readonly property bool hasMeta: !header && !!metaText && !modelData.submenu
          readonly property bool hasNoteBadge: !header && !toggle && !treeChild && !!modelData.projectIcon && hasMeta
          readonly property int contentX: Style.spacing.rowPaddingX + (treeChild || toggle ? menu.rowGutter : 0)
          readonly property string metaText: toggle ? (modelData.count || "") : (modelData.note || "")
          readonly property real metaWidth: metaLabel.visible ? Math.min(metaLabel.implicitWidth, menu.maxMetaWidth) : 0
          readonly property real rightWidth:
            (modelData.submenu ? arrow.implicitWidth + Style.spacing.lg : 0)
            + (metaLabel.visible ? metaWidth + Style.spacing.lg : 0)
            + (hasNoteBadge ? menu.noteBadgeSize + Style.spacing.xs : 0)
            + (hasGroupBadge ? menu.groupBadgeSize + Style.spacing.sm : 0)
          visible: !hidden
          width: menuColumn.width
          height: hidden ? 0
            : header ? (modelData.header ? Math.round(Style.spacing.popupRowHeight * 0.8) : Style.spacing.sm * 2 + 1)
            : Style.spacing.popupRowHeight
          radius: menu.rowRadius
          color: selected ? Commons.Color.menu.selectedBackground : rowMouse.containsMouse ? Style.hoverFill : "transparent"

          Rectangle {
            visible: row.separator
            readonly property var line: visible ? Model.hairline(row.y + Math.floor(row.height / 2), menu.pixelScale) : menu.dockWindow._unitLine
            x: Style.spacing.rowPaddingX
            y: Math.floor(row.height / 2) + line.offset
            width: Math.max(0, row.width - x * 2)
            height: line.width
            color: Util.alpha(Commons.Color.menu.text, 0.16)
          }
          readonly property var treeHLine: row.treeChild && !row.hidden
            ? Model.hairline(Math.floor(row.height / 2), menu.pixelScale) : menu.dockWindow._unitLine
          Rectangle {
            visible: row.treeChild && !row.hidden
            x: menu.trunkCenter + menu.trunkLine.offset
            y: 0
            width: menu.trunkLine.width
            height: row.modelData.tree === "last" ? Math.floor(row.height / 2) + row.treeHLine.offset + row.treeHLine.width : row.height
            color: Util.alpha(Commons.Color.menu.text, row.selected ? 0.3 : 0.2)
          }
          Rectangle {
            visible: row.treeChild && !row.hidden
            x: menu.trunkCenter + menu.trunkLine.offset + menu.trunkLine.width
            y: Math.floor(row.height / 2) + row.treeHLine.offset
            width: Math.max(4, Math.round(menu.unit * 0.24))
            height: row.treeHLine.width
            color: Util.alpha(Commons.Color.menu.text, row.selected ? 0.3 : 0.2)
          }
          Loader {
            active: row.toggle
            anchors.verticalCenter: parent.verticalCenter
            x: Math.round(menu.trunkCenter + menu.trunkLine.offset + menu.trunkLine.width / 2 - width / 2)
            width: Math.max(10, Math.round(menu.unit * 0.34))
            height: width
            sourceComponent: Image {
              anchors.fill: parent
              opacity: row.selected ? 0.9 : 0.55
              rotation: row.collapsed ? 0 : 90
              Behavior on rotation { NumberAnimation { duration: menu.dock.duration(120); easing.type: Easing.OutCubic } }
              source: row.selected ? menu.chevronSelected : menu.chevronNormal
              sourceSize: Qt.size(width * 2, height * 2)
              smooth: true
              mipmap: true
            }
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            x: row.contentX
            visible: !row.header && !row.toggle && modelData.checked === true
            textFormat: Text.PlainText
            text: "✓"
            color: row.selected ? Commons.Color.menu.selectedText : Commons.Color.accent
            font.pixelSize: Math.round(menu.unit * 0.36)
          }
          Loader {
            active: row.hasRowAgent && !row.hidden
            anchors.verticalCenter: parent.verticalCenter
            x: row.contentX
            sourceComponent: AgentBadge {
              state: row.modelData.state || ""
              size: Math.round(menu.unit * 0.34)
              motion: menu.dock.animates
            }
          }
          Loader {
            active: row.hasProjectBadge
            anchors.verticalCenter: parent.verticalCenter
            x: row.contentX
            sourceComponent: ProjectBadge {
              icon: row.modelData.projectIcon
              size: Math.round(menu.unit * 0.44)
              surface: Commons.Color.menu.background
            }
          }
          readonly property real textWidth: separator ? 0
            : rowLabel.x + rowLabel.implicitWidth - Style.spacing.rowPaddingX
            + (modelData.submenu ? arrow.implicitWidth + Style.spacing.lg : 0)
            + (metaLabel.visible ? metaWidth + Style.spacing.lg : 0)
            + (hasNoteBadge ? menu.noteBadgeSize + Style.spacing.xs : 0)
            + (toggle && !!modelData.state ? menu.groupBadgeSize + Style.spacing.sm : 0)
          Text {
            id: rowLabel
            visible: !row.separator
            anchors.verticalCenter: parent.verticalCenter
            x: row.contentX + (row.hasProjectBadge || (row.checks && !row.header && !row.toggle) ? menu.rowGutter : 0)
            width: Math.max(0, row.width - x - Style.spacing.rowPaddingX - row.rightWidth)
            elide: Text.ElideRight
            maximumLineCount: 1
            textFormat: Text.PlainText
            text: row.header ? modelData.header : modelData.text
            color: row.header ? Util.alpha(Commons.Color.menu.text, 0.55)
              : row.selected ? Commons.Color.menu.selectedText
              : modelData.destructive ? Commons.Color.urgent
              : row.toggle ? Util.alpha(Commons.Color.menu.text, 0.85) : Commons.Color.menu.text
            font.pixelSize: Math.round(menu.unit * (row.header ? 0.3 : row.toggle ? 0.34 : 0.36))
            font.bold: row.header || row.toggle
          }
          Loader {
            active: row.hasGroupBadge
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: metaLabel.visible ? metaLabel.left : parent.right
            anchors.rightMargin: metaLabel.visible ? Style.spacing.sm : Style.spacing.rowPaddingX
            sourceComponent: AgentBadge {
              state: row.modelData.state || ""
              size: menu.groupBadgeSize
              motion: menu.dock.animates
            }
          }
          Loader {
            active: row.hasNoteBadge
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: metaLabel.left
            anchors.rightMargin: Style.spacing.xs
            sourceComponent: ProjectBadge {
              icon: row.modelData.projectIcon
              size: menu.noteBadgeSize
              surface: Commons.Color.menu.background
            }
          }
          Text {
            id: metaLabel
            visible: row.hasMeta
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: Style.spacing.rowPaddingX
            width: row.metaWidth
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            maximumLineCount: 1
            textFormat: Text.PlainText
            text: row.metaText
            color: row.selected ? Util.alpha(Commons.Color.menu.selectedText, 0.75)
              : Util.alpha(Commons.Color.menu.text, 0.45)
            font.pixelSize: Math.round(menu.unit * 0.3)
          }
          // An entry with a submenu opens it in the menu's place.
          Text {
            id: arrow
            visible: !!modelData.submenu
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: Style.spacing.rowPaddingX
            textFormat: Text.PlainText
            text: "›"
            color: rowLabel.color
            font.pixelSize: rowLabel.font.pixelSize
          }
          MouseArea {
            id: rowMouse
            anchors.fill: parent
            enabled: !row.header && !row.hidden
            hoverEnabled: true
            onClicked: function(event) { menu.activate(index, event.y) }
          }
        }
      }
    }
  }

  Rectangle {
    visible: menuView.contentHeight > menuView.height
    x: menu.width - Style.spacing.sm / 2 - width / 2
    y: menuView.y + Math.min(menuView.height - height, menuView.height * menuView.visibleArea.yPosition)
    width: 3
    height: Math.max(12, menuView.height * menuView.visibleArea.heightRatio)
    radius: Style.cornerRadius > 0 ? 1.5 : 0
    color: Util.alpha(Commons.Color.menu.text, 0.3)
  }
}
