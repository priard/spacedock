import QtQuick

// Double-buffered async Image: keeps the previous icon visible until a new
// source (such as a theme redraw) finishes decoding, so icons never flash
// blank during a theme switch. Frees the previous buffer once swapped.
Item {
  id: root

  property url source: ""
  property size sourceSize: Qt.size(width * 2, height * 2)
  property int fillMode: Image.PreserveAspectFit
  property bool smooth: true
  property bool mipmap: true
  property var metrics: null

  property bool frontA: true
  // Keep the faint shadow of enlarged artwork out of the indicator row.
  readonly property var frontFit: frontA ? imgA.fit : imgB.fit
  clip: !!frontFit && frontFit.scale + 2 * Math.max(Math.abs(frontFit.dx), Math.abs(frontFit.dy)) > 1

  function commit(isA) {
    var img = isA ? imgA : imgB
    var other = isA ? imgB : imgA
    if (String(img.source) !== String(root.source)) return
    // A failed refresh must not replace the last usable image.
    if (img.status !== Image.Ready || img.fit === undefined) return
    if (root.frontA !== isA) root.frontA = isA
    if (String(other.source) !== "") other.source = ""
  }

  function load(url) {
    var s = String(url || "")
    if (!s) {
      imgA.source = ""
      imgB.source = ""
      return
    }
    var front = frontA ? imgA : imgB
    var backIsA = !frontA
    var back = backIsA ? imgA : imgB
    if (String(front.source) === s && front.status === Image.Ready) return
    if (String(back.source) === s && back.status === Image.Ready) {
      commit(backIsA)
      return
    }
    back.source = url
    commit(backIsA)
  }

  onSourceChanged: load(source)
  Component.onCompleted: load(source)

  component Buffer: Image {
    readonly property var fit: status !== Image.Ready ? undefined : root.metrics ? root.metrics.lookup(this) : null
    anchors.centerIn: parent
    anchors.alignWhenCentered: false
    anchors.horizontalCenterOffset: fit ? fit.dx * width : 0
    anchors.verticalCenterOffset: fit ? fit.dy * height : 0
    width: root.width
    height: root.height
    // Artwork that cannot be measured keeps the same clear margin.
    scale: fit ? fit.scale : root.metrics ? 0.9 : 1
    sourceSize: root.sourceSize
    fillMode: root.fillMode
    smooth: root.smooth
    mipmap: root.mipmap
    asynchronous: true
  }

  Buffer {
    id: imgA
    visible: root.frontA
    onFitChanged: root.commit(true)
  }

  Buffer {
    id: imgB
    visible: !root.frontA
    onFitChanged: root.commit(false)
  }
}
