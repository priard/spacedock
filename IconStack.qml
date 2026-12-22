import QtQuick
import "DockFit.js" as Fit

// Up to three app icons fanned out, the first in front: a folded workspace
// section or a folded shelf. A click on it is the owner's to handle.
Item {
  id: stack

  required property var dockWindow
  // Model items ({ key, ... }); the first three show.
  property var items: []
  property string agentState: ""
  // An app in it asks for attention: the whole stack hops.
  property bool urgent: false
  signal clicked()

  readonly property int small: Fit.stackSize(dockWindow.iconSize)
  readonly property int step: Fit.stackStep(small)
  readonly property int rise: Math.max(1, Math.round(small * 0.1))
  readonly property int shown: Math.min(Fit.STACK_MAX, items.length)
  readonly property int lift: Math.round(small * 0.35 * (bouncerLoader.item ? bouncerLoader.item.hop : 0))
  Loader {
    id: bouncerLoader
    readonly property bool wanted: stack.visible && stack.urgent && stack.dockWindow.dock.animates && stack.dockWindow.shown
    onWantedChanged: if (wanted) setSource(Qt.resolvedUrl("Bounce.qml"), { active: true }); else setSource("")
    Component.onCompleted: if (wanted) setSource(Qt.resolvedUrl("Bounce.qml"), { active: true })
  }
  readonly property int length: Fit.stackWidth(dockWindow.fit, shown)
  implicitWidth: dockWindow.vertical ? dockWindow.slotSize : length
  implicitHeight: dockWindow.vertical ? length : dockWindow.slotSize

  Repeater {
    model: stack.shown
    delegate: SmoothIcon {
      required property int index
      metrics: stack.dockWindow.iconMetrics
      readonly property var entry: stack.items[index]
      readonly property string ownerKey: entry ? entry.key : ""
      readonly property real start: stack.dockWindow.iconInset + index * stack.step
      readonly property real cross: Math.round((stack.dockWindow.slotSize - stack.small) / 2
        + stack.dockWindow.inward * (stack.dockWindow.iconOffset + (index - (stack.shown - 1) / 2) * stack.rise + stack.lift))
      x: stack.dockWindow.vertical ? cross : start
      y: stack.dockWindow.vertical ? start : cross
      z: stack.shown - index
      width: stack.small
      height: stack.small
      sourceSize: Qt.size(stack.small * 2, stack.small * 2)
      // Reusing a position must clear the previous app's buffer. Keep the
      // binding live for theme changes and other refreshes of the same app.
      onOwnerKeyChanged: {
        source = ""
        if (ownerKey) source = Qt.binding(function() { return stack.dockWindow.dock.iconFor(ownerKey) })
      }
    }
  }

  Loader {
    id: badgeLoader
    readonly property bool wanted: stack.agentState !== ""
    function load() {
      setSource(Qt.resolvedUrl("AgentBadge.qml"), {
        state: Qt.binding(function() { return stack.agentState }),
        motion: Qt.binding(function() { return stack.visible && stack.dockWindow.dock.animates && stack.dockWindow.shown }),
        size: Qt.binding(function() { return Math.round(stack.dockWindow.iconSize * 0.36) })
      })
    }
    onWantedChanged: if (wanted) load(); else setSource("")
    Component.onCompleted: if (wanted && !source.toString()) load()
    // The loader can still be resizing when the badge appears. Use the
    // badge's own size to keep the full pulse inside the stack.
    readonly property real start: stack.length - (item ? item.size + item.pulseMargin : 0)
    readonly property real cross: (stack.dockWindow.slotSize - height) / 2
      + stack.dockWindow.inward * (stack.small / 2 + stack.lift)
    x: stack.dockWindow.vertical ? cross : start
    y: stack.dockWindow.vertical ? start : cross
    z: 5
  }

  MouseArea {
    anchors.fill: parent
    enabled: stack.enabled
    cursorShape: Qt.PointingHandCursor
    onClicked: stack.clicked()
  }
}
