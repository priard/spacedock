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
      property QtObject appLibrary: QtObject { function iconSource(icon) { return "" } }
    }
  }

  function check(ok, label) { if (!ok) throw Error(label) }
  Timer {
    running: true
    repeat: true
    interval: 50
    property int step: 0
    onTriggered: {
      if (!dock.omarchyDockReady || dock.omarchyDockBusy) return
      const store = dock.children.find(i => i instanceof Dock.ConfigStore)
      if (!store || !store.loaded || store.request || store.confirming || store.hasPending()) return
      if (step === 0 && scenario === "auto") {
        if (!dock.onboardingVisible) return
        check(!store.saved.onboardingHideDock, "consume one-time opt-in")
        step = 2
      }
      if (step === 0) {
        if (!dock.onboardingVisible) return
        check(!dock.onboardingHidden, "no optimistic hide")
        if (scenario === "disabled" || scenario === "off" || scenario === "offline") {
          check(!dock.omarchyDockActive, "settings tip only")
          check(dock.omarchyDockInfo.needsRestart === (scenario === "offline"), "IPC health")
          dock.dismissOnboarding()
          step = 9
          return
        }
        check(dock.omarchyDockActive, "active before consent")
        if (scenario === "keep") {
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
        check(dock.omarchyDockVisibility === "off" && !dock.onboardingHidden, "honor external changes")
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
        if (scenario === "disable") {
          dock.setOmarchyDockMode("minimize", true)
          step = 3
        } else {
          dock.setOmarchyDockMode("on", true)
          step = 4
        }
        return
      }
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
