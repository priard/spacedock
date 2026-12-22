import QtQuick
import Quickshell
import "Dock" as Dock

// Run the actual async config store, watchers, IPC checks and command queue.
// The fixture supplies a private HOME and a recording CLI.
ShellRoot {
  id: harness
  readonly property string scenario: Quickshell.env("WELCOME_CASE")
  Dock.Spacedock {
    id: dock
    shell: QtObject {
      property bool sessionLocked: harness.scenario === "locked"
      property QtObject appLibrary: QtObject { function iconSource(icon) { return "" } }
    }
  }

  function check(ok, label) { if (!ok) throw Error(label) }
  function button(item, label) {
    if (item.visible && (item.label === label || item.text === label) && item.clicked) return item
    for (const child of item.children) {
      const match = button(child, label)
      if (match) return match
    }
    return null
  }
  Timer {
    running: true
    repeat: true
    interval: 50
    property int step: 0
    onTriggered: {
      const store = dock.children.find(i => i instanceof Dock.ConfigStore)
      if (dock.dockSetupPending) {
        check(!dock.dockWindows.length && !dock.onboardingVisible, "second dock during setup")
        if (dock.shell.sessionLocked && store.loaded && dock.onboardingReady) {
          check(!dock.omarchyDockReady && !dock.omarchyDockBusy, "setup while locked")
          dock.shell.sessionLocked = false
        }
        return
      }
      if (!dock.omarchyDockReady || dock.omarchyDockBusy) return
      if (!store || !store.loaded || store.request || store.confirming || store.hasPending()) return
      if (step === 0 && ["locked", "auto"].includes(scenario)) {
        if (!dock.onboardingVisible) return
        check(!store.saved.onboardingHideDock && store.saved.onboardingAutoHid, "confirmed one-time hide")
        step = 2
      }
      if (step === 0) {
        if (!dock.onboardingVisible) return
        check(!store.saved.onboardingAutoHid, "no optimistic hide")
        if (scenario === "repair") {
          check(dock.omarchyDockInfo.needsVisibility && dock.omarchyDockChoice === "minimize", "disabled externally")
          dock.dismissOnboarding()
          dock.settingsPage = "behavior"
          dock.settingsOpen = true
          step = 6
          return
        }
        if (scenario === "disabled" || scenario === "off" || scenario === "offline") {
          check(!dock.omarchyDockActive && dock.onboardingHidden === (scenario === "off"), "existing dock state")
          check(dock.omarchyDockInfo.needsRestart === (scenario === "offline"), "IPC health")
          dock.dismissOnboarding()
          step = 9
          return
        }
        check(dock.omarchyDockActive, "active before consent")
        if (scenario === "fresh" || scenario === "keep") {
          if (scenario === "fresh") check(store.saved.pins?.shelf?.[0] === "Fixture", "import pins without hiding the dock")
          dock.dismissOnboarding()
          step = 9
          return
        }
        if (scenario === "save") store.revision = "stale"
        dock.setOmarchyDockMode("off", true)
        step = 1
        return
      }
      if (step === 1 && scenario === "external") {
        check(dock.omarchyDockVisibility === "off" && !dock.config.onboardingAutoHid, "honor external changes")
        dock.dismissOnboarding()
        step = 9
        return
      }
      if (step === 1 && (scenario === "save" || scenario === "cli")) {
        check(dock.onboardingVisible && dock.omarchyDockActive && !dock.config.onboardingAutoHid, "retry after failure")
        dock.setOmarchyDockMode("off", true)
        step = 2
        return
      }
      if (step <= 2) {
        check(dock.onboardingVisible && dock.onboardingHidden && dock.omarchyDockPluginEnabled, "hide without disabling")
        check(store.saved.omarchyDockRestore === "always" && dock.omarchyDockBackground === "glassy", "keep original settings")
        if (scenario === "locked") {
          dock.dismissOnboarding()
          step = 9
        } else if (scenario === "later") {
          dock.dismissOnboarding()
          dock.settingsPage = "behavior"
          dock.settingsOpen = true
          step = 6
        } else if (scenario === "disable" || scenario === "ignored") {
          dock.setOmarchyDockMode("minimize", true)
          step = scenario === "ignored" ? 7 : 3
        } else {
          dock.setOmarchyDockMode("on", true)
          step = 4
        }
        return
      }
      if (step === 6) {
        const panel = dock.children.find(i => i instanceof Loader && i.item instanceof Dock.SettingsPanel)?.item
        if (!panel || !panel.visible) return
        const repair = scenario === "repair"
        check(store.saved.onboardingSeen && dock.omarchyDockChoice === (repair ? "minimize" : "off"), "settings after dismiss")
        button(panel.contentItem, dock.t(repair ? "settings.enableMinimize" : "settings.omarchyDock.minimize")).clicked()
        step = repair ? 5 : 3
        return
      }
      if (step === 7) {
        check(dock.onboardingHidden && !store.saved.onboardingSeen, "unconfirmed disable must leave the dock hidden")
        dock.dismissOnboarding()
        step = 9
        return
      }
      if (step === 5) check(dock.omarchyDockInfo.minimizeReady && !dock.omarchyDockPluginEnabled, "repair without enabling")
      if (step === 3) {
        check(dock.omarchyDockInfo.minimizeReady && dock.omarchyDockBackground === "none", "minimize only")
        dock.setOmarchyDockMode("on")
        step = 4
        return
      }
      if (step === 4) {
        check(dock.omarchyDockActive && dock.omarchyDockVisibility === "always", "restored visibility")
        check(dock.omarchyDockBackground === "glassy", "restored background")
      }
      check(store.saved.onboardingSeen && !store.saved.onboardingAutoHid, "onboarding completed")
      console.log("SPACEDOCK_POPUPS_OK")
      Qt.quit()
    }
  }
}
