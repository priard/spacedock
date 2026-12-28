import { test } from "node:test"
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"

// Verify MinimizedGroup captures single static frames (never live streams),
// caps captures at Model.MINIMIZED_THUMBS, waits for fresh awake confirmation
// of both displays, and immediately releases captures on DPMS, sleep or lock.
test("Qt Quick guards minimized window thumbnails against sleep, lock and live streaming", t => {
  const dir = mkdtempSync(join(tmpdir(), "sd-min-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  const write = (file, text) => writeFileSync(join(dir, file), text)
  function mock(uri, types) {
    const path = uri.replaceAll(".", "/")
    mkdirSync(join(dir, path), { recursive: true })
    const defs = ["module " + uri]
    for (const [type, source] of Object.entries(types)) {
      const singleton = source.startsWith("QtObject")
      defs.push((singleton ? "singleton " : "") + type + " 1.0 " + type + ".qml")
      write(path + "/" + type + ".qml", (singleton ? "pragma Singleton\n" : "") + "import QtQuick\n" + source)
    }
    write(path + "/qmldir", defs.join("\n") + "\n")
  }
  mock("Quickshell", {
    Quickshell: "QtObject { property var screens: [] }",
    PanelWindow: "Item { property var screen; property color color; property var mask; property int exclusionMode }",
    Region: "Item { property Item item }",
    ExclusionMode: "QtObject { enum Mode { Normal, Ignore } }"
  })
  mock("Quickshell.Hyprland", {
    Hyprland: `QtObject {
      property var monitors: ({values: []})
      property var query
      property int queries: 0
      property int views: 0
      property int peakViews: 0
      property int frames: 0
      property int liveCount: 0
      signal rawEvent(var event)
    }`
  })
  mock("Quickshell.Io", {
    Process: `import Quickshell.Hyprland
    Item {
      property bool running
      property var command
      property var stdout
      signal exited(int code, int status)
      onRunningChanged: if (running) { Hyprland.query = this; Hyprland.queries++ }
    }`,
    StdioCollector: "Item { property string text }"
  })
  mock("Quickshell.Wayland", {
    ScreencopyView: `import Quickshell.Hyprland
    Rectangle {
      color: "red"
      property var captureSource
      property bool live
      property bool hasContent
      property size constraintSize
      property size sourceSize: captureSource?.portrait ? Qt.size(900, 1600) : Qt.size(3840, 2160)
      Component.onCompleted: {
        Hyprland.views++
        Hyprland.peakViews = Math.max(Hyprland.peakViews, Hyprland.views)
        if (live) Hyprland.liveCount++
        Hyprland.frames++
        if (!captureSource.stall) hasContent = true
      }
      onLiveChanged: if (live) Hyprland.liveCount++
      Component.onDestruction: Hyprland.views--
    }`
  })
  mock("qs.Commons", {
    Style: "QtObject { property var font: ({ family: 'monospace' }); property int cornerRadius: 8; property int normalBorderWidth: 1; property var spacing: ({ md:6, sm:4 }) }",
    Color: `QtObject {
      property color background: "black"
      property color foreground: "white"
      property color accent: "blue"
    }`,
    Util: "QtObject { function alpha(c, a) { return c } }"
  })
  for (const file of ["Model.js", "DockFit.js", "KeyedModel.qml", "LatestProcess.qml", "SmoothIcon.qml", "DockRow.qml", "MinimizedGroup.qml", "tests/tst_minimized.qml"])
    copyFileSync(new URL("../" + file, import.meta.url), join(dir, file.split("/").pop()))

  const runner = ["/usr/lib/qt6/bin/qmltestrunner", "/usr/lib64/qt6/bin/qmltestrunner"].find(existsSync) || "qmltestrunner6"
  const result = spawnSync(runner, ["-o", "-,txt", "-input", dir, "-import", dir], {
    cwd: dir, timeout: 22000, encoding: "utf8",
    env: { PATH: process.env.PATH, LANG: "C.UTF-8", QT_QPA_PLATFORM: "offscreen", QT_QUICK_BACKEND: "software",
      QML_DISABLE_DISK_CACHE: "1", HOME: dir, XDG_CACHE_HOME: dir, XDG_CONFIG_HOME: dir, XDG_RUNTIME_DIR: dir }
  })
  if (result.error?.code === "ENOENT") return t.skip("requires Qt 6 qmltestrunner")
  const log = result.stdout + result.stderr
  assert.equal(result.status, 0, log)
  assert.doesNotMatch(log, /QWARN|Binding loop|TypeError|ReferenceError|Unable to assign/, log)
})
