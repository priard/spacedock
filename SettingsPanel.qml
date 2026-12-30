import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// Settings and About, opened as a centered floating Omarchy window (with its
// native titlebar; Hyprland can still tile, move or resize it). Opened from
// the menu button's right-click menu or `omarchy-shell spacedock settings`;
// Escape closes it. Every change is written at once.
FloatingWindow {
  id: panel

  required property var dock
  readonly property var config: dock.config
  readonly property bool hasBackground: Model.hasBackground(config)
  function t(key, a1, a2) { return panel.dock.t(key, a1, a2) }
  function close() { panel.dock.settingsOpen = false }

  title: panel.t("menu.settings")
  color: Commons.Color.popups.background
  implicitWidth: Math.round(1040 * Style.fontScale)
  implicitHeight: Math.round(700 * Style.fontScale)
  minimumSize: Qt.size(Math.round(480 * Style.fontScale),
    Math.max(Math.round(380 * Style.fontScale), header.height + navColumn.y + navColumn.implicitHeight + Style.spacing.md))
  visible: dock.settingsOpen
  // Closed by the compositor, from its titlebar or a shortcut.
  onClosed: panel.close()
  Component.onCompleted: panel.dock.refreshOmarchyDock()

  readonly property real pixelScale: panel.devicePixelRatio > 0 ? panel.devicePixelRatio : 1
  // Sizes in whole device pixels, so every gap and control comes out alike.
  function px(v) { return Math.round(v * panel.pixelScale) / panel.pixelScale }
  function pxUp(v) { return Math.ceil(v * panel.pixelScale - 0.001) / panel.pixelScale }
  readonly property real hairline: Model.stroke(1, panel.pixelScale)
  readonly property int fontSize: Math.round(13 * Style.fontScale)
  readonly property int pad: Style.spacing.xxl * 2
  readonly property int groupGap: Style.spacing.lg * 2
  readonly property color text: Commons.Color.popups.text
  readonly property color muted: Util.alpha(Commons.Color.popups.text, 0.6)

  // The page shown on the right; the sidebar picks it.
  property string page: "appearance"
  readonly property var pages: ["appearance", "icons", "behavior", "workspaces", "shelf", "folders", "extras", "about"]
  // Material Design outlines from the Nerd Font Omarchy ships, as in its apps.
  readonly property var pageIcons: ({
    appearance: 0xF0E0C, icons: 0xF0832, behavior: 0xF062E, workspaces: 0xF0A1D,
    shelf: 0xF10A9, folders: 0xF0256, extras: 0xF0A66, about: 0xF02FD
  })
  // Community contributors shown on the About page (GitHub usernames).
  readonly property var contributors: ["nimph977", "silvaivanilto"]
  readonly property color line: Util.alpha(panel.text, 0.2)

  Rectangle {
    id: card
    anchors.fill: parent
    color: Commons.Color.popups.background
    // A narrow tile keeps the sidebar's icons and drops its labels.
    readonly property bool narrow: width < Math.round(720 * Style.fontScale)
    focus: true
    Keys.onEscapePressed: panel.close()

    // ---- header
    Item {
      id: header
      width: card.width
      height: Math.round(panel.fontSize * 4)
      Text {
        textFormat: Text.PlainText
        x: panel.pad
        anchors.verticalCenter: parent.verticalCenter
        // The sidebar names the page, unless it is down to its icons.
        text: panel.t(card.narrow ? "settings.page." + panel.page : "settings.title")
        color: panel.text
        font.family: Style.font.family
        font.pixelSize: panel.fontSize
        font.bold: true
      }
      Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: panel.hairline
        color: panel.line
      }
    }

    // ---- sidebar
    Item {
      id: sidebar
      y: header.height
      width: card.narrow ? panel.pad * 2 + Math.round(panel.fontSize * 1.5) : Math.round(220 * Style.fontScale)
      height: card.height - y
      clip: true
      Column {
        id: navColumn
        x: Style.spacing.md
        // Put the first label level with the first one of the page.
        y: panel.pad - Math.round(panel.fontSize * 0.65)
        width: sidebar.width - x * 2
        Repeater {
          model: panel.pages
          delegate: Rectangle {
            id: nav
            required property string modelData
            readonly property bool current: panel.page === modelData
            readonly property color ink: current ? Commons.Color.accent : panel.text
            width: parent.width
            height: Math.round(panel.fontSize * 2.6)
            radius: Model.corner(Style.cornerRadius, 6)
            color: current ? Style.selectedAccentFill : navMouse.containsMouse ? Style.hoverFill : "transparent"
            Text {
              id: navIcon
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              x: panel.pad - Style.spacing.md
              width: Math.round(panel.fontSize * 1.5)
              horizontalAlignment: card.narrow ? Text.AlignHCenter : Text.AlignLeft
              text: String.fromCodePoint(panel.pageIcons[nav.modelData])
              color: nav.ink
              font.family: Style.font.family
              font.pixelSize: Math.round(panel.fontSize * 1.3)
            }
            Text {
              textFormat: Text.PlainText
              visible: !card.narrow
              anchors.verticalCenter: parent.verticalCenter
              x: navIcon.x + navIcon.width + Style.spacing.xl
              width: Math.max(0, nav.width - x - Style.spacing.md)
              elide: Text.ElideRight
              text: panel.t("settings.page." + nav.modelData)
              color: nav.ink
              font.family: Style.font.family
              font.pixelSize: panel.fontSize
            }
            MouseArea {
              id: navMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { panel.page = nav.modelData; scroller.contentY = 0 }
            }
          }
        }
      }
      Rectangle {
        anchors.right: parent.right
        width: panel.hairline
        height: parent.height
        color: panel.line
      }
    }

    Flickable {
      id: scroller
      // At fractional scales a clip flush with the content cuts off the
      // left border of the buttons. Leave it a little room.
      readonly property int gutter: Style.spacing.xs
      x: sidebar.width + panel.pad - gutter
      y: sidebar.y
      width: card.width - x - panel.pad
      height: sidebar.height
      contentHeight: column.implicitHeight + panel.pad * 2
      clip: true
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: column
        x: scroller.gutter
        y: panel.pad
        // Keep switches near their labels in a window as wide as the screen.
        width: Math.min(scroller.width - scroller.gutter, Math.round(860 * Style.fontScale))
        spacing: panel.groupGap

        // ---- appearance
        Page {
          name: "appearance"
          ChoiceRow {
            option: "background"
            label: panel.t("settings.background")
            hint: panel.hasBackground ? panel.t("settings.backgroundHint") : panel.t("settings.noBackgroundHint")
            options: ["theme", "bar", "black", "accent", "none"]
          }
          SliderRow {
            option: "opacity"
            visible: panel.config.background !== "none"
            label: panel.t("settings.opacity")
            from: 0; to: 100; unit: "%"
          }
          SwitchRow {
            option: "blur"
            visible: panel.hasBackground
            label: panel.t("settings.blur")
            hint: panel.t("settings.blurHint")
          }
          SwitchRow {
            option: "shadow"
            visible: panel.hasBackground
            label: panel.t("settings.shadow")
          }
          SwitchRow {
            option: "border"
            visible: panel.config.background !== "none"
            label: panel.t("settings.border")
          }
          ChoiceRow {
            option: "corners"
            label: !panel.hasBackground && !panel.config.border ? panel.t("settings.workspaceCorners") : panel.t("settings.corners")
            hint: panel.hasBackground ? panel.t("settings.cornersHint")
              : panel.config.border ? panel.t("settings.borderCornersHint") : panel.t("settings.workspaceCornersHint")
            options: ["theme", "rounded", "square"]
          }
          SliderRow {
            option: "radius"
            visible: panel.config.corners === "rounded"
            label: panel.t("settings.radius")
            from: 0; to: 32; unit: " px"
          }
          ChoiceRow {
            option: "density"
            label: panel.t("settings.density")
            options: Model.DENSITIES
          }
        }

        // ---- icons
        Page {
          name: "icons"
          SliderRow {
            option: "iconSize"
            label: panel.t("settings.iconSize")
            from: 24; to: 64; unit: " px"
          }
          ChoiceRow {
            option: "iconSet"
            label: panel.t("settings.iconSet")
            hint: panel.t("settings.iconSetHint")
            options: [""].concat(panel.dock.iconSets)
            optionText: function(v) {
              if (v === "") return panel.t("settings.iconSet.omarchy")
              var key = "settings.iconSet." + v
              var tr = panel.t(key)
              return tr !== key ? tr : v.charAt(0).toUpperCase() + v.slice(1)
            }
          }
          ChoiceRow {
            option: "hover"
            label: panel.t("settings.hover")
            options: ["scale", "lift", "glow", "none"]
          }
          ChoiceRow {
            option: "attention"
            label: panel.t("settings.attention")
            hint: panel.t("settings.attentionHint")
            options: ["bounce", "pulse", "off"]
          }
          SwitchRow {
            option: "agentStatus"
            label: panel.t("settings.agentStatus")
            hint: panel.t("settings.agentStatusHint")
          }
          SwitchRow {
            option: "agentIcons"
            label: panel.t("settings.agentIcons")
            hint: panel.t("settings.agentIconsHint")
          }
        }

        // ---- behaviour
        Page {
          name: "behavior"
          ChoiceRow {
            option: "position"
            equalWidths: true
            label: panel.t("settings.position")
            hint: panel.dock.barEdge ? panel.t("settings.positionHint") : ""
            options: panel.dock.positions
            value: panel.dock.position
          }
          ChoiceRow {
            option: "autohide"
            equalWidths: true
            label: panel.t("settings.autohide")
            hint: panel.t("settings.autohideHint")
            options: ["off", "smart", "always"]
          }
          ChoiceRow {
            option: "menuButton"
            equalWidths: true
            label: panel.t("settings.menuButton")
            hint: panel.t("settings.menuButtonHint")
            options: ["menu", "grid", "hidden"]
          }
          SwitchRow { option: "dragFollow"; label: panel.t("settings.dragFollow"); hint: panel.t("settings.dragFollowHint") }
          ChoiceRow {
            option: "motion"
            equalWidths: true
            label: panel.t("settings.motion")
            hint: panel.t("settings.motionHint")
            options: ["theme", "reduced", "off"]
          }
          Button {
            visible: panel.dock.omarchyDockReady && !panel.dock.omarchyDockBusy
              && (!panel.dock.omarchyDockInfo.known || panel.dock.omarchyDockPluginEnabled === null || panel.dock.omarchyDockInfo.needsRestart)
            label: panel.t("settings.retryDock")
            onClicked: panel.dock.refreshOmarchyDock()
          }
          ChoiceRow {
            equalWidths: true
            visible: panel.dock.omarchyDockReady && panel.dock.omarchyDockInfo.known
            enabled: !panel.dock.omarchyDockBusy && panel.dock.omarchyDockPluginEnabled !== null
            opacity: enabled ? 1 : 0.55
            label: panel.t("settings.omarchyDock")
            actionLabel: panel.dock.omarchyDockInfo.needsVisibility ? panel.t("settings.enableMinimize") : ""
            onActionClicked: panel.dock.setOmarchyDockMode("minimize")
            hint: panel.dock.omarchyDockInfo.needsRestart ? panel.t("settings.dockUnavailable")
              : panel.dock.omarchyDockInfo.needsVisibility ? panel.t("settings.minimizeUnavailable")
              : panel.t("settings.omarchyDockHint." + (panel.dock.omarchyDockChoice || "off"))
            options: panel.dock.omarchyDockPluginEnabled !== null ? Model.OMARCHY_DOCK_CHOICES : ["off", "on"]
            value: panel.dock.omarchyDockChoice
            optionText: function(v) { return panel.t("settings.omarchyDock." + v) }
            onPicked: function(v) { panel.dock.setOmarchyDockMode(v) }
          }
          Column {
            spacing: Style.spacing.sm
            Row {
              spacing: Style.spacing.xxl
              Text {
                textFormat: Text.PlainText
                text: panel.t("settings.launcherShortcuts")
                color: panel.text
                font.family: Style.font.family
                font.pixelSize: panel.fontSize
              }
              ActionLink {
                objectName: "copyLauncherShortcuts"
                text: panel.t(copied.running ? "settings.shortcutsCopied" : "settings.copyShortcuts")
                onClicked: {
                  Quickshell.clipboardText = 'o.rebind("SUPER + ALT + SPACE", "Spacedock apps", hl.dsp.global("spacedock:apps"))'
                  copied.restart()
                }
                Timer { id: copied; interval: 2200 }
              }
            }
            Hint { text: panel.t("settings.launcherShortcutsHint") }
          }
        }

        // ---- workspaces
        Page {
          name: "workspaces"
          SwitchRow { option: "defaultSpaces"; label: panel.t("settings.defaultSpaces"); hint: panel.t("settings.defaultSpacesHint") }
          ChoiceRow {
            option: "workspaceLaunch"
            equalWidths: true
            label: panel.t("settings.workspaceLaunch")
            hint: panel.t("settings.workspaceLaunchHint")
            options: ["double", "single"]
          }
          SwitchRow { option: "collapse"; label: panel.t("settings.collapse"); hint: panel.t("settings.collapseHint") }
          SwitchRow { option: "collapseSingle"; label: panel.t("settings.collapseSingle"); hint: panel.t("settings.collapseSingleHint") }
          SwitchRow { option: "minimizedPreviews"; label: panel.t("settings.minimizedPreviews"); hint: panel.t("settings.minimizedPreviewsHint") }
          SwitchRow { option: "previews"; label: panel.t("settings.previews"); hint: panel.t("settings.previewsHint") }
          SwitchRow { option: "layoutIcons"; label: panel.t("settings.layoutIcons"); hint: panel.t("settings.layoutIconsHint") }
        }

        // ---- shelf
        Page {
          name: "shelf"
          SwitchRow { option: "shelf"; label: panel.t("settings.shelf"); hint: panel.t("settings.shelfHint") }
          SwitchRow { option: "shelfCollapse"; label: panel.t("settings.shelfCollapse"); hint: panel.t("settings.shelfCollapseHint") }
        }

        // ---- extras
        Page {
          name: "extras"
          SwitchRow {
            option: "trash"
            primary: true
            label: panel.t("settings.trash")
            hint: panel.config.trash && panel.dock.trash.count < 0 ? panel.t("settings.trashUnavailable") : panel.t("settings.trashHint")
          }
          SwitchRow {
            option: "trashCount"
            visible: panel.config.trash
            label: panel.t("settings.trashCount")
          }
          Separator {}
          SwitchRow {
            option: "tailnet"
            primary: true
            label: panel.t("settings.tailnet")
            hint: panel.t("settings.tailnetHint")
          }
          ExtraChoice {
            visible: panel.config.tailnet
            label: panel.t("settings.tailnetFold")
            value: panel.config.tailnetFold
            options: ["auto", "open", "folded"]
            onPicked: function(v) { panel.dock.setOption("tailnetFold", v) }
          }
          Separator {}
          SwitchRow {
            option: "drives"
            primary: true
            label: panel.t("settings.drives")
            hint: panel.t("settings.drivesHint")
          }
          Repeater {
            model: panel.config.drives ? [
              { key: "sort", options: Model.FOLDER_SORTS },
              { key: "display", options: Model.FOLDER_DISPLAYS },
              { key: "view", options: Model.FOLDER_VIEWS }
            ] : []
            delegate: ExtraChoice {
              required property var modelData
              label: panel.t("settings.drive." + modelData.key)
              value: panel.config.driveFolder[modelData.key]
              options: modelData.options
              prefix: "folder." + modelData.key + "."
              onPicked: function(v) { panel.dock.setDriveOption(modelData.key, v) }
            }
          }
        }

        // ---- folders
        Page {
          name: "folders"
          Hint { text: panel.t("settings.folderDropHint") }
          Repeater {
            model: panel.config.folders
            delegate: Item {
              required property var modelData
              required property int index
              width: column.width
              height: panel.px(panel.fontSize * 2)
              Image {
                id: folderIcon
                anchors.verticalCenter: parent.verticalCenter
                width: parent.height
                height: parent.height
                sourceSize.width: width * 2
                sourceSize.height: height * 2
                fillMode: Image.PreserveAspectFit
                source: panel.dock.folderIconSource(modelData.icon)
              }
              Row {
                anchors.left: folderIcon.right
                anchors.leftMargin: Style.spacing.lg
                anchors.right: removeButton.left
                anchors.rightMargin: Style.spacing.md
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.spacing.md
                Text {
                  id: folderName
                  textFormat: Text.PlainText
                  text: modelData.name
                  width: Math.min(implicitWidth, parent.width * 0.45)
                  elide: Text.ElideRight
                  color: panel.text
                  font.family: Style.font.family
                  font.pixelSize: panel.fontSize
                }
                Text {
                  textFormat: Text.PlainText
                  text: modelData.path
                  width: Math.max(0, parent.width - folderName.width - parent.spacing)
                  elide: Text.ElideMiddle
                  color: panel.muted
                  font.family: Style.font.family
                  font.pixelSize: panel.fontSize
                }
              }
              Button {
                id: removeButton
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                label: panel.t("settings.remove")
                onClicked: panel.dock.removeFolder(index)
              }
            }
          }
          Row {
            spacing: Style.spacing.md
            Field {
              id: newFolder
              width: column.width - addButton.width - Style.spacing.md
              placeholder: panel.t("settings.folderPath")
              onCommitted: function(text) { if (panel.dock.addFolder(text)) newFolder.clear() }
            }
            Button {
              id: addButton
              label: panel.t("settings.folderAdd")
              onClicked: { if (panel.dock.addFolder(newFolder.current)) newFolder.clear() }
            }
          }
        }

        // ---- about
        Page {
          name: "about"
          Row {
            spacing: Style.spacing.md
            Text {
              textFormat: Text.PlainText
              text: "Spacedock"
              color: panel.text
              font.family: Style.font.family
              font.pixelSize: panel.fontSize
              font.bold: true
            }
            Text {
              textFormat: Text.PlainText
              text: panel.t("settings.version", panel.dock.version)
              color: panel.muted
              font.family: Style.font.family
              font.pixelSize: panel.fontSize
            }
          }
          Hint { text: panel.t("settings.aboutText") }
          Hint { text: panel.t("settings.license") }
          Row {
            spacing: Style.spacing.xxl
            AboutLink {
              label: panel.t("settings.repo")
              url: "https://github.com/priard/spacedock"
            }
            AboutLink {
              label: panel.t("settings.xProfile", "@priard")
              url: "https://x.com/priard"
            }
          }
          Separator {}
          Column {
            width: column.width
            spacing: Style.spacing.sm
            Hint { text: panel.t("settings.contributors") }
            Flow {
              width: column.width
              spacing: Style.spacing.lg
              Repeater {
                model: panel.contributors
                delegate: ActionLink {
                  required property string modelData
                  text: "@" + modelData
                  onClicked: Quickshell.execDetached(["xdg-open", "https://github.com/" + modelData])
                }
              }
            }
          }
        }
      }
    }

    Rectangle {
      visible: scroller.contentHeight > scroller.height
      width: Style.spacing.xs
      radius: Style.cornerRadius > 0 ? width / 2 : 0
      x: scroller.x + scroller.width + (panel.pad - width) / 2
      y: scroller.y + scroller.height * scroller.visibleArea.yPosition
      height: scroller.height * scroller.visibleArea.heightRatio
      color: Util.alpha(panel.text, 0.3)
    }
  }

  // ---- building blocks

  component AboutLink: ActionLink {
    required property string label
    required property string url
    text: label + " ↗"
    onClicked: Quickshell.execDetached(["xdg-open", url])
  }

  component ActionLink: Text {
    id: link
    signal clicked()
    textFormat: Text.PlainText
    color: Commons.Color.accent
    font.family: Style.font.family
    font.pixelSize: panel.fontSize
    font.underline: linkMouse.containsMouse
    MouseArea {
      id: linkMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: link.clicked()
    }
  }

  // One settings page: shown while it is the one picked.
  component Page: Column {
    property string name
    visible: panel.page === name
    width: column.width
    spacing: panel.groupGap
  }

  component Separator: Rectangle {
    width: column.width
    height: panel.hairline
    color: panel.line
  }

  component ExtraChoice: Row {
    id: choice
    required property string label
    required property string value
    required property var options
    property string prefix: "settings.option."
    signal picked(string value)
    width: column.width
    spacing: Style.spacing.xxl
    Text {
      id: optionLabel
      textFormat: Text.PlainText
      text: choice.label
      width: Math.max(implicitWidth, Math.round(panel.fontSize * 7.5))
      height: panel.px(panel.fontSize * 2)
      verticalAlignment: Text.AlignVCenter
      color: panel.text
      font.family: Style.font.family
      font.pixelSize: panel.fontSize
    }
    Flow {
      width: choice.width - optionLabel.width - choice.spacing
      spacing: panel.px(Style.spacing.md)
      Repeater {
        model: choice.options
        delegate: Button {
          required property string modelData
          compact: true
          label: panel.t(choice.prefix + modelData)
          selected: choice.value === modelData
          onClicked: choice.picked(modelData)
        }
      }
    }
  }

  // Match the widest option in each Behavior row. Other pages can have
  // arbitrary numbers of options, including names from installed icon sets.
  component ChoiceRow: Column {
    id: choice
    property bool equalWidths: false
    property string actionLabel: ""
    signal actionClicked()
    property string option: ""
    property string label
    property string hint
    property var value: option ? panel.config[option] : undefined
    property var options: []
    property var optionText: null
    signal picked(var value)
    width: column.width
    spacing: Style.spacing.sm
    Row {
      spacing: Style.spacing.xxl
      Text { textFormat: Text.PlainText; text: choice.label; color: panel.text; font.family: Style.font.family; font.pixelSize: panel.fontSize }
      ActionLink {
        visible: choice.actionLabel !== ""
        text: choice.actionLabel
        onClicked: choice.actionClicked()
      }
    }
    Hint { visible: choice.hint !== ""; text: choice.hint }
    Flow {
      id: choices
      width: parent.width
      spacing: panel.px(Style.spacing.md)
      topPadding: Style.spacing.xs
      readonly property real cellWidth: choice.equalWidths
        ? panel.pxUp(children.reduce((widest, item) => Math.max(widest, item.implicitWidth), 0)) : 0
      Repeater {
        model: choice.options
        delegate: Button {
          required property var modelData
          width: choice.equalWidths ? choices.cellWidth : implicitWidth
          label: choice.optionText ? choice.optionText(modelData) : panel.t("settings.option." + modelData)
          selected: choice.value === modelData
          onClicked: choice.option ? panel.dock.setOption(choice.option, modelData) : choice.picked(modelData)
        }
      }
    }
  }

  // A title and its value, a track below; the file is written on release.
  component SliderRow: Column {
    id: slider
    property string option: ""
    property string label
    property real value: option ? panel.config[option] : 0
    property real from: 0
    property real to: 100
    property string unit: ""
    property real live: value
    property bool dragging: false
    signal moved(real value)
    onValueChanged: if (!dragging) live = value
    width: column.width
    spacing: Style.spacing.sm
    Item {
      width: parent.width
      height: sliderTitle.implicitHeight
      Text { textFormat: Text.PlainText; id: sliderTitle; text: slider.label; color: panel.text; font.family: Style.font.family; font.pixelSize: panel.fontSize }
      Text {
        textFormat: Text.PlainText
        anchors.right: parent.right
        text: Math.round(slider.live) + slider.unit
        color: panel.muted
        font.family: Style.font.family
        font.pixelSize: panel.fontSize
      }
    }
    Item {
      width: parent.width
      height: Math.round(panel.fontSize * 1.4)
      Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: panel.px(4)
        radius: Style.cornerRadius > 0 ? 2 : 0
        color: Util.alpha(panel.text, 0.15)
        Rectangle {
          width: parent.width * (slider.live - slider.from) / (slider.to - slider.from)
          height: parent.height
          radius: Style.cornerRadius > 0 ? 2 : 0
          color: Commons.Color.accent
        }
      }
      Rectangle {
        // Round in every theme, like the knob of Omarchy's own sliders.
        width: Math.round(14 * Style.fontScale)
        height: width
        radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: (parent.width - width) * (slider.live - slider.from) / (slider.to - slider.from)
        color: Commons.Color.accent
        border.pixelAligned: false
        border.width: Model.stroke(2, panel.pixelScale)
        border.color: Commons.Color.popups.background
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        function at(x) {
          var f = Math.max(0, Math.min(1, x / width))
          return Math.round(slider.from + f * (slider.to - slider.from))
        }
        onPressed: function(e) { slider.dragging = true; slider.live = at(e.x) }
        onPositionChanged: function(e) { if (pressed) slider.live = at(e.x) }
        onReleased: {
          slider.dragging = false
          if (slider.live !== slider.value)
            slider.option ? panel.dock.setOption(slider.option, slider.live) : slider.moved(slider.live)
        }
        onCanceled: { slider.dragging = false; slider.live = slider.value }
      }
    }
  }

  component Hint: Text {
    textFormat: Text.PlainText
    width: column.width
    visible: text !== ""
    wrapMode: Text.WordWrap
    color: panel.muted
    font.family: Style.font.family
    font.pixelSize: Math.round(panel.fontSize * 0.9)
  }

  component SwitchRow: Item {
    id: row
    property string option: ""
    property string label
    property string hint
    property bool checked: option ? !!panel.config[option] : false
    property bool primary: false
    signal toggled()
    width: column.width
    height: Math.max(knobTrack.height, texts.implicitHeight)
    Column {
      id: texts
      width: parent.width - knobTrack.width - Style.spacing.xl
      spacing: Style.spacing.xxs
      // A section's own switch heads it in spaced capitals, as in Omarchy's apps.
      Text {
        textFormat: Text.PlainText
        text: row.label
        color: !row.primary ? panel.text : row.checked ? Commons.Color.accent : panel.muted
        font.family: Style.font.family
        font.pixelSize: row.primary ? Math.round(panel.fontSize * 0.9) : panel.fontSize
        font.capitalization: row.primary ? Font.AllUppercase : Font.MixedCase
        font.letterSpacing: row.primary ? 1.5 : 0
      }
      Hint { width: texts.width; text: row.hint }
    }
    Rectangle {
      id: knobTrack
      // The look of Omarchy's ToggleSwitch: an outlined track, a filled knob.
      readonly property real inset: panel.px(height * 0.14)
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      height: panel.px(20 * Style.fontScale)
      width: panel.px(height * 1.9)
      radius: Style.cornerRadius > 0 ? height / 2 : 0
      color: row.checked ? Style.selectedAccentFill : Util.alpha(panel.text, 0.04)
      border.pixelAligned: false
      border.width: Model.stroke(1, panel.pixelScale)
      border.color: row.checked ? Commons.Color.accent : Util.alpha(panel.text, 0.4)
      Behavior on color { ColorAnimation { duration: panel.dock.duration(120) } }
      Rectangle {
        width: parent.height - parent.inset * 2
        height: width
        radius: Style.cornerRadius > 0 ? width / 2 : 0
        y: parent.inset
        x: row.checked ? parent.width - width - parent.inset : parent.inset
        color: row.checked ? Commons.Color.accent : panel.muted
        Behavior on x { NumberAnimation { duration: panel.dock.duration(120); easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: panel.dock.duration(120) } }
      }
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: row.option ? panel.dock.setOption(row.option, !row.checked) : row.toggled()
    }
  }

  // A one-line text field; Enter or leaving it commits.
  component Field: Rectangle {
    id: field
    property string value
    property string placeholder
    property alias maximumLength: input.maximumLength
    property alias horizontalAlignment: input.horizontalAlignment
    readonly property string current: input.text
    signal committed(string text)
    function clear() { input.text = "" }
    height: panel.px(panel.fontSize * 2)
    radius: Model.corner(Style.cornerRadius, 6)
    color: Util.alpha(panel.text, 0.06)
    border.pixelAligned: false
    border.width: Model.stroke(1, panel.pixelScale)
    border.color: input.activeFocus ? Commons.Color.accent : Util.alpha(panel.text, 0.15)
    onValueChanged: if (!input.activeFocus) input.text = value
    Component.onCompleted: input.text = value
    TextInput {
      id: input
      anchors.fill: parent
      anchors.leftMargin: Style.spacing.md
      anchors.rightMargin: Style.spacing.md
      verticalAlignment: TextInput.AlignVCenter
      clip: true
      color: panel.text
      selectionColor: Commons.Color.accent
      font.family: Style.font.family
      font.pixelSize: panel.fontSize
      onAccepted: { field.committed(text); focus = false }
      onActiveFocusChanged: if (!activeFocus && text !== field.value) field.committed(text)
      Keys.onEscapePressed: panel.close()
      Text {
        textFormat: Text.PlainText
        anchors.fill: parent
        verticalAlignment: Text.AlignVCenter
        visible: !input.text && !input.activeFocus
        text: field.placeholder
        color: panel.muted
        font.family: Style.font.family
        font.pixelSize: panel.fontSize
      }
    }
  }

  component Button: Rectangle {
    id: button
    property string label
    property bool selected: false
    property bool compact: false
    signal clicked()
    implicitWidth: panel.pxUp(buttonText.implicitWidth + (compact ? Style.spacing.lg : Style.spacing.xl) * 2)
    height: panel.px(panel.fontSize * 2)
    radius: Model.corner(Style.cornerRadius, 6)
    color: button.selected ? Style.selectedAccentFill : buttonMouse.containsMouse ? Style.hoverFill : Util.alpha(panel.text, 0.06)
    border.pixelAligned: false
    border.width: Model.stroke(1, panel.pixelScale)
    border.color: button.selected ? Commons.Color.accent : Util.alpha(panel.text, 0.15)
    Text {
      id: buttonText
      textFormat: Text.PlainText
      anchors.centerIn: parent
      text: button.label
      color: button.selected ? Commons.Color.accent : panel.text
      font.family: Style.font.family
      font.pixelSize: button.compact ? Math.round(panel.fontSize * 0.9) : panel.fontSize
    }
    MouseArea {
      id: buttonMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: button.clicked()
    }
  }
}
