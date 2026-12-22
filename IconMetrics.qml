import QtQuick
import "Model.js" as Model

// One invisible sample surface per dock. Keep only the measurements, keyed
// by the full URL so theme and desktop entry revisions get a fresh fit.
Canvas {
  id: sampler
  visible: false
  width: 40
  height: width

  readonly property var cache: new Map()
  readonly property var pending: new Set()
  property int revision: 0

  function lookup(image) {
    const url = String(image.source)
    if (cache.has(url)) return cache.get(url)
    if (!available || !image.implicitWidth || !image.implicitHeight) return null
    if (!/^(file:|image:|data:image\/|qrc:)/i.test(url)) return null
    // Only bindings waiting for a measurement need to run again.
    const version = revision
    if (!pending.has(url)) {
      const factor = width / Math.max(image.implicitWidth, image.implicitHeight)
      pending.add(url)
      loadImage(url, Qt.size(Math.max(1, Math.round(image.implicitWidth * factor)),
                             Math.max(1, Math.round(image.implicitHeight * factor))))
      if (!isImageLoading(url)) Qt.callLater(flush)
    }
    // Keep the previous buffer visible until the fit is ready. A null
    // result, including a failed sample, displays the unmodified icon.
    return undefined
  }

  onImageLoaded: Qt.callLater(flush)
  onAvailableChanged: if (available && pending.size) Qt.callLater(flush)
  function flush() {
    if (!available || !pending.size) return
    const ctx = getContext("2d")
    let changed = false
    pending.forEach(function(url) {
      if (sampler.isImageLoading(url)) return
      let fit = null
      if (sampler.isImageLoaded(url)) {
        // Read the decoded sample directly, independent of screen scaling.
        const sample = ctx.createImageData(url)
        if (sample && sample.width <= 128 && sample.height <= 128)
          fit = Model.iconOptics(sample.data, sample.width, sample.height)
      }
      sampler.unloadImage(url)
      sampler.pending.delete(url)
      if (sampler.cache.size >= 256) sampler.cache.delete(sampler.cache.keys().next().value)
      sampler.cache.set(url, fit)
      changed = true
    })
    if (changed) revision++
  }
}
