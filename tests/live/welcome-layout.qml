import QtQuick
import Quickshell
import "Dock" as Dock

// Measure the real translations on a 720p output, including the expanded tip.
ShellRoot {
  id: harness
  readonly property string scenario: Quickshell.env("WELCOME_CASE")
  readonly property var edges: ["bottom", "left", "right", "top"]
  Dock.Spacedock {
    id: dock
    shell: QtObject {
      property QtObject bar: QtObject {
        property bool barHidden: true
        property string position: "top"
        property int barSize: 36
      }
      property QtObject appLibrary: QtObject { function iconSource(icon) { return "" } }
    }
  }

  function find(item, match) {
    if (match(item)) return item
    for (const child of item.children) {
      const result = find(child, match)
      if (result) return result
    }
    return null
  }
  function loaded(w, match) { return w.contentItem.children.find(i => i instanceof Loader && match(i.item))?.item }
  function check(ok, label) { if (!ok) throw Error(scenario + ": " + label) }
  function checkRow(buttons, label) {
    const first = buttons[0], gap = buttons[1].x - first.x - first.width
    check(gap > 0 && first.height > 0, label + " spacing")
    buttons.forEach((b, i) => {
      check(b.visible && b.y === first.y && b.height === first.height && b.width === first.width, label + " alignment")
      check(Math.abs(b.x - i * (first.width + gap)) < 1, label + " gap")
      const text = b.children.find(i => i instanceof Text)
      check(!text.truncated && text.implicitWidth <= b.width, label + " clipped " + b.label)
    })
  }
  Timer {
    running: true
    repeat: true
    interval: 60
    property int step: 0
    onTriggered: {
      if (!dock.omarchyDockReady || dock.omarchyDockBusy) return
      if (step < edges.length) {
        const w = dock.dockWindows[0]
        if (!w || !dock.onboardingVisible || w.position !== edges[step]) return
        const overlay = loaded(w, i => i instanceof Dock.DockOverlay)
        const card = overlay && loaded(overlay, i => i instanceof Dock.OnboardingPopup)
        if (!card || card.reveal < 1 || !overlay.visible) return
        const named = name => find(card, i => i.objectName === "onboarding" + name)
        const extra = named("Keep")
        check(extra.visible === (scenario !== "disabled" && scenario !== "repair"), "wrong actions")
        check(card.dockHidden === (scenario === "auto" || scenario === "off"), "wrong welcome state")
        const body = named("Body").text
        check(!body.includes("Super+Alt+") && !body.includes("bindings.lua"), "unexpected launcher shortcut instructions")
        check(body.includes(dock.t("onboarding.settingsBody")), "missing settings instructions")
        check(body.includes(dock.t("onboarding.restoreHint")) === extra.visible, "wrong restore instructions")
        if (scenario === "off") check(body.includes(dock.t("onboarding.hiddenBody")), "claiming an earlier hide")
        if (extra.visible && !card.expanded) {
          named("Details").children.find(i => i instanceof MouseArea).clicked(null)
          return
        }
        const label = edges[step], scroll = named("Scroll")
        const title = named("Title")
        check(title && title.mapToItem(scroll, 0, 0).x === 0, label + " title alignment")
        check(!scroll.interactive && scroll.contentHeight <= scroll.height, label + " requires scrolling")
        check(card.x >= 0 && card.y >= 0 && card.x + card.width <= overlay.width
          && card.y + card.height <= overlay.height, label + " clipped popup")
        const buttons = [named("Primary"), named("Secondary")]
        if (extra.visible) buttons.push(extra)
        checkRow(buttons, label)
        const row = buttons[0].parent
        check(row.y + row.height <= card.bubbleHeight - card.pad, label + " clipped actions")
        if (++step < edges.length) dock.setOption("position", edges[step])
        else {
          dock.dismissOnboarding()
          dock.setOption("position", "bottom")
          dock.shell.bar.barHidden = false
          dock.settingsPage = "behavior"
          dock.settingsOpen = true
        }
        return
      }
      const panel = dock.children.find(i => i instanceof Loader && i.item instanceof Dock.SettingsPanel)?.item
      if (!panel || !panel.visible || panel.page !== "behavior") return
      const scroll = find(panel.contentItem, i => i instanceof Flickable)
      check(scroll.contentHeight <= scroll.height, "behavior requires scrolling")
      const copy = find(panel.contentItem, i => i.objectName === "copyLauncherShortcuts")
      copy.clicked()
      check(Quickshell.clipboardText === 'o.rebind("SUPER + ALT + SPACE", "Spacedock apps", hl.dsp.global("spacedock:apps"))',
        "only rebind the launcher, leave Super+Space alone")
      for (const key of ["position", "autohide", "menuButton", "motion", "omarchyDock"]) {
        const row = find(panel.contentItem, i => i.visible && i.label === dock.t("settings." + key))
        const choices = row.children.find(i => i instanceof Flow)
        const buttons = choices.children.filter(i => i instanceof Rectangle)
        check(buttons.length === row.options.length, key + " options")
        checkRow(buttons, key)
        const widest = Math.max(...buttons.map(b => b.implicitWidth))
        check(buttons[0].width === Math.ceil(widest), key + " stretched buttons")
      }
      console.log("SPACEDOCK_POPUPS_OK")
      Qt.quit()
    }
  }
}
