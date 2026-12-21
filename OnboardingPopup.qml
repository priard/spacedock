import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// One-time speech-bubble popover anchored snugly beside the app launcher icon
// (or the dock's start when hidden), with a pointer beak aimed at the launcher.
// Opening or dismissing the bubble never changes another plugin.
Item {
  id: card
  objectName: "spacedockOnboarding"

  required property var dockWindow
  property real maxWidth: 360
  property real maxHeight: 360
  // Anchor centre along the dock axis, in card-local coordinates.
  property real anchorOffset: -1

  readonly property var dock: dockWindow.dock
  readonly property bool autoHidden: !!dock.onboardingHidden
  property bool expanded: false
  readonly property bool dockActive: !!dock.omarchyDockActive
  readonly property bool hasAppsButton: dock.config.menuButton !== "hidden"
  readonly property string pos: dockWindow.position || "bottom"
  readonly property bool vertical: !!dockWindow.vertical
  readonly property int fontSize: Math.round(13 * Style.fontScale)
  readonly property int pad: Style.spacing.lg * 2
  readonly property int bw: Math.max(1, Style.normalBorderWidth)
  readonly property int beakSquare: 2 * Math.round(5.5 * Style.fontScale)
  readonly property int beakHalf: Math.ceil(beakSquare * Math.SQRT1_2)
  readonly property int beakDepth: Math.max(0, beakHalf - bw)
  readonly property color popupBg: Commons.Color.popups.background
  readonly property color textColor: Commons.Color.popups.text
  readonly property color mutedColor: {
    var base = Model.over(Qt.rgba(textColor.r, textColor.g, textColor.b, 0.72), popupBg)
    var r = Model.readable(base, popupBg, 4.5)
    return Qt.rgba(r.r, r.g, r.b, 1)
  }

  // Subtle fade and slight inward drift from the dock edge.
  property real reveal: 0
  Component.onCompleted: {
    if (dock.duration(200) <= 0) reveal = 1
    else revealAnim.start()
  }
  NumberAnimation on reveal {
    id: revealAnim
    running: false
    from: 0
    to: 1
    duration: dock.duration(200)
    easing.type: Easing.OutCubic
  }
  readonly property real drift: (1 - reveal) * Math.round(8 * Style.fontScale)
  transform: Translate {
    x: -dockWindow.inwardX * card.drift
    y: -dockWindow.inwardY * card.drift
  }
  opacity: reveal

  readonly property real availW: Math.max(0, maxWidth - (vertical ? beakDepth : 0))
  readonly property real availH: Math.max(0, maxHeight - (vertical ? 0 : beakDepth))
  readonly property int bubbleWidth: Math.max(0, Math.min(availW, Math.round(382 * Style.fontScale)))
  readonly property int innerWidth: Math.max(0, bubbleWidth - pad * 2)
  readonly property int chromeHeight: pad * 2 + headerRow.height + actionsBox.height + details.height + Style.spacing.md * 2 + Style.spacing.xs
  readonly property int bodyCap: Math.max(0, Math.floor(availH) - chromeHeight)
  readonly property int bodyHeight: Math.min(Math.ceil(bodyText.implicitHeight), bodyCap)
  readonly property int bubbleHeight: Math.max(0, Math.min(availH, chromeHeight + bodyHeight))

  width: vertical ? bubbleWidth + beakDepth : bubbleWidth
  height: vertical ? bubbleHeight : bubbleHeight + beakDepth

  Rectangle {
    id: bubble
    x: card.pos === "left" ? card.beakDepth : 0
    y: card.pos === "top" ? card.beakDepth : 0
    width: card.bubbleWidth
    height: card.bubbleHeight
    radius: Model.corner(Style.cornerRadius, 10)
    color: card.popupBg
    border.width: card.bw
    border.color: Commons.Color.popups.border
    clip: true

    Item {
      id: headerRow
      x: card.pad
      y: card.pad
      width: card.innerWidth
      height: Math.max(launcherBadge.height, titleText.implicitHeight, closeText.implicitHeight)

      // Exact miniature of the dock's launcher icon so the user spots it at a glance.
      Item {
        id: launcherBadge
        objectName: "onboardingLauncherIcon"
        visible: card.hasAppsButton
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        readonly property int side: Math.round(card.fontSize * 1.25)
        width: visible ? side : 0
        height: visible ? side : 0
        readonly property string art: dock.glyphSource ? dock.glyphSource("spacedock-apps") : ""
        SmoothIcon {
          visible: launcherBadge.art !== ""
          anchors.fill: parent
          sourceSize: Qt.size(width * 2, height * 2)
          source: launcherBadge.art
        }
        Grid {
          visible: launcherBadge.art === ""
          readonly property int sq: Math.max(2, Math.round(launcherBadge.side * 0.22))
          anchors.centerIn: parent
          columns: 3
          spacing: Math.max(1, Math.round(launcherBadge.side * 0.1))
          Repeater {
            model: launcherBadge.art === "" ? 9 : 0
            delegate: Rectangle {
              width: parent.sq
              height: parent.sq
              radius: Style.cornerRadius > 0 ? 1 : 0
              color: card.textColor
            }
          }
        }
      }

      Text {
        id: titleText
        textFormat: Text.PlainText
        anchors.left: launcherBadge.right
        anchors.leftMargin: launcherBadge.visible ? Style.spacing.sm : 0
        anchors.right: closeText.left
        anchors.rightMargin: Style.spacing.md
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        text: dock.t(card.autoHidden || card.dockActive ? "onboarding.welcomeTitle" : "onboarding.settingsTitle")
        color: card.textColor
        font.pixelSize: Math.round(card.fontSize * 1.08)
        font.bold: true
      }

      Text {
        id: closeText
        objectName: "onboardingClose"
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: "✕"
        color: closeMouse.containsMouse ? Commons.Color.accent : card.mutedColor
        font.pixelSize: card.fontSize
        MouseArea {
          id: closeMouse
          anchors.fill: parent
          anchors.margins: -Style.spacing.sm
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: dock.dismissOnboarding()
        }
      }
    }

    Flickable {
      id: bodyScroll
      x: card.pad
      y: headerRow.y + headerRow.height + Style.spacing.md
      width: card.innerWidth
      height: card.bodyHeight
      contentWidth: width
      contentHeight: bodyText.implicitHeight
      clip: true
      interactive: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds

      Text {
        id: bodyText
        objectName: "onboardingBody"
        textFormat: Text.PlainText
        width: bodyScroll.width
        wrapMode: Text.WordWrap
        text: {
          var tip = dock.t(card.hasAppsButton ? "onboarding.settingsBody" : "onboarding.settingsBodyNoButton")
          if (!card.autoHidden && !card.dockActive) return tip
          var intro = dock.t(card.autoHidden ? "onboarding.autoHidBody" : "onboarding.turnOffBody")
          var paragraphs = [intro, dock.t("onboarding.disableHint")]
          if (card.expanded) paragraphs.push(tip, dock.t("onboarding.privacy"))
          return paragraphs.join("\n\n")
        }
        color: card.mutedColor
        font.pixelSize: Math.round(card.fontSize * 0.94)
        lineHeight: 1.25
      }
    }

    Text {
      id: details
      objectName: "onboardingDetails"
      x: card.pad
      y: bodyScroll.y + bodyScroll.height
      visible: card.dockActive || card.autoHidden
      width: card.innerWidth
      height: card.dockActive || card.autoHidden ? Math.ceil(card.fontSize * 1.5) + Style.spacing.md : 0
      verticalAlignment: Text.AlignBottom
      textFormat: Text.PlainText
      text: dock.t(card.expanded ? "onboarding.less" : "onboarding.details")
      font.pixelSize: card.fontSize
      font.underline: detailsMouse.containsMouse
      color: card.textColor
      MouseArea {
        id: detailsMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          card.expanded = !card.expanded
          bodyScroll.contentY = 0
        }
      }
    }

    Item {
      id: actionsBox
      x: card.pad
      y: details.y + details.height + Style.spacing.md + Style.spacing.xs
      width: card.innerWidth
      readonly property bool stack: primaryBtn.idealWidth + secondaryBtn.idealWidth + Style.spacing.md > width
      readonly property real firstRow: stack ? primaryBtn.height + secondaryBtn.height + Style.spacing.sm : Math.max(primaryBtn.height, secondaryBtn.height)
      height: firstRow + (extraBtn.visible ? Style.spacing.sm + extraBtn.height : 0)

      ActionButton {
        id: primaryBtn
        objectName: "onboardingPrimary"
        primary: true
        x: 0
        y: 0
        width: actionsBox.stack ? actionsBox.width : Math.min(actionsBox.width, idealWidth)
        label: dock.t(card.autoHidden || card.dockActive ? "onboarding.disable" : "onboarding.openSettings")
        onClicked: {
          if (card.autoHidden || card.dockActive) dock.setOmarchyDockMode("minimize", true)
          else { dock.dismissOnboarding(); dock.settingsOpen = true }
        }
      }

      ActionButton {
        id: secondaryBtn
        objectName: "onboardingSecondary"
        x: actionsBox.stack ? 0 : primaryBtn.width + Style.spacing.md
        y: actionsBox.stack ? primaryBtn.height + Style.spacing.sm : 0
        width: actionsBox.stack ? actionsBox.width : Math.min(Math.max(0, actionsBox.width - primaryBtn.width - Style.spacing.md), idealWidth)
        label: dock.t(card.autoHidden ? "onboarding.restoreDock"
          : card.dockActive ? "onboarding.turnOff" : "onboarding.gotIt")
        onClicked: {
          if (card.autoHidden || card.dockActive) dock.setOmarchyDockMode(card.autoHidden ? "on" : "off", true)
          else dock.dismissOnboarding()
        }
      }

      ActionButton {
        id: extraBtn
        objectName: "onboardingKeep"
        visible: card.autoHidden || card.dockActive
        width: actionsBox.width
        y: actionsBox.firstRow + Style.spacing.sm
        label: dock.t(card.autoHidden ? "onboarding.keepHidden" : "onboarding.keepBoth")
        onClicked: dock.dismissOnboarding()
      }
    }
  }

  // Speech-bubble pointer beak clipped cleanly outside the card's border so
  // its rotated square overlaps the border seamlessly with no visible seam.
  Item {
    id: beakClip
    objectName: "onboardingBeak"
    readonly property real margin: Math.max(bubble.radius, 4) + card.beakHalf
    readonly property real span: card.vertical ? bubble.height : bubble.width
    readonly property real target: card.anchorOffset >= 0 ? card.anchorOffset : margin
    readonly property real centre: Math.max(margin, Math.min(span - margin, target))
    visible: card.beakDepth > 0 && span >= margin * 2
    clip: true
    width: card.vertical ? card.beakHalf : card.beakHalf * 2
    height: card.vertical ? card.beakHalf * 2 : card.beakHalf
    x: card.pos === "left" ? 0
      : card.pos === "right" ? bubble.width - card.bw
      : Math.round(centre - card.beakHalf)
    y: card.pos === "top" ? 0
      : card.pos === "bottom" ? bubble.height - card.bw
      : Math.round(centre - card.beakHalf)

    Rectangle {
      width: card.beakSquare
      height: card.beakSquare
      rotation: 45
      antialiasing: true
      color: card.popupBg
      border.width: card.bw
      border.color: Commons.Color.popups.border
      x: card.pos === "left" ? beakClip.width - width / 2
        : card.pos === "right" ? -width / 2
        : (beakClip.width - width) / 2
      y: card.pos === "top" ? beakClip.height - height / 2
        : card.pos === "bottom" ? -height / 2
        : (beakClip.height - height) / 2
    }
  }

  component ActionButton: Rectangle {
    id: btn
    required property string label
    property bool primary: false
    signal clicked()
    readonly property real idealWidth: Math.ceil(btnText.implicitWidth) + Style.spacing.lg * 3
    readonly property color fill: btn.primary
      ? (btnMouse.containsMouse ? Util.alpha(Commons.Color.accent, 0.24) : Style.selectedAccentFill)
      : (btnMouse.containsMouse ? Style.hoverFill : Util.alpha(card.textColor, 0.06))
    readonly property color ink: {
      var bg = Model.over(fill, card.popupBg)
      var r = Model.readable(btn.primary ? Commons.Color.accent : card.textColor, bg, 4.5)
      return Qt.rgba(r.r, r.g, r.b, 1)
    }
    height: Math.round(card.fontSize * 2.15)
    radius: Model.corner(Style.cornerRadius, 6)
    color: btn.fill
    border.width: 1
    border.color: btn.primary ? Commons.Color.accent
      : btnMouse.containsMouse ? Util.alpha(card.textColor, 0.3) : Util.alpha(card.textColor, 0.16)
    Text {
      id: btnText
      textFormat: Text.PlainText
      anchors.centerIn: parent
      width: Math.max(0, parent.width - Style.spacing.md * 2)
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
      text: btn.label
      color: btn.ink
      font.pixelSize: Math.round(card.fontSize * 0.95)
      font.bold: btn.primary
    }
    MouseArea {
      id: btnMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: btn.clicked()
    }
  }
}
