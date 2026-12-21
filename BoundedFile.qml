import QtQuick
import Quickshell.Io

// Watch the path without asking FileView to buffer the whole file.
LatestProcess {
  id: reader
  required property string path
  signal snapshot(string contents)
  property FileView watcher: FileView {
    path: reader.path
    watchChanges: true
    preload: false
    blockAllReads: true
    printErrors: false
    onFileChanged: reader.reload()
  }
  function reload() {
    submit(["/usr/bin/timeout", "-k", "1", "2", "/usr/bin/dd", "if=" + path,
      "iflag=nofollow,nonblock,fullblock", "bs=65537", "count=1", "status=none"])
  }
  Component.onCompleted: reload()
  stdout: StdioCollector { id: data; waitForEnd: true }
  onDone: function(ok) { snapshot(ok && data.text.length <= 65536 ? data.text : "") }
}
