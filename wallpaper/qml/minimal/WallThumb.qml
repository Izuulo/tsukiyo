import QtQuick
import QtQuick.Window
import "../services"

// A wallpaper's picture on a card, as sharp as the card is big. The 640×360 thumbnail shows at
// once; when the card is bigger than that on screen (or crops the picture to another shape), the
// full-size picture fades in on top, decoded at the card's own pixel size: the original file for a
// picture, a full-size still (HiRes / `wallfx stills`) for a video or a Wallpaper Engine scene.
// Drop-in for the views' thumbnail Image: same fillMode / smooth / status, `item` instead of source
// (a model item: thumb, path, type, weId, videoFile). sourceSize / asynchronous / cache are accepted
// and ignored. minimalUi.hiresPreviews off (Settings → Picker) leaves only the thumbnail.
Item {
  id: wt

  property var item: null
  property int fillMode: Image.PreserveAspectCrop
  property size sourceSize
  property bool asynchronous: true
  property bool cache: true
  property bool hires: true          // a view can switch it off for cards it knows are tiny
  property real oversample: 1.25     // decode a bit bigger than the card: views zoom the selected one
  property real minHiresWidth: 200   // smaller cards keep the thumbnail

  readonly property url thumbSource: item && item.thumb ? ImageService.fileUrl(item.thumb) : ""
  readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
  readonly property bool _want: hires && HiRes.enabled && !!item && width * _dpr >= minHiresWidth
  readonly property url hiresSource: _want ? HiRes.source(item) : ""
  readonly property bool hiresReady: hi.status === Image.Ready
  readonly property int status: (lo.status === Image.Ready || hi.status === Image.Ready) ? Image.Ready : lo.status
  readonly property real implicitAspect: hi.status === Image.Ready && hi.implicitHeight > 0 ? hi.implicitWidth / hi.implicitHeight
    : lo.implicitHeight > 0 ? lo.implicitWidth / lo.implicitHeight : 16 / 9

  // decode size: in 128 px steps and only ever growing, so a card that animates its size doesn't
  // make the picture load again and again (it resets when the card shows another wallpaper)
  property int _bw: 0
  property int _bh: 0
  function _grow() {
    const w = Math.ceil(width * _dpr * oversample / 128) * 128
    const h = Math.ceil(height * _dpr * oversample / 128) * 128
    if (w > _bw) _bw = Math.min(w, 7680)
    if (h > _bh) _bh = Math.min(h, 4320)
  }
  onWidthChanged: _grow()
  onHeightChanged: _grow()
  onItemChanged: { _bw = 0; _bh = 0; _grow() }
  Component.onCompleted: _grow()

  Image {
    id: lo
    anchors.fill: parent
    source: wt.thumbSource
    fillMode: wt.fillMode
    smooth: wt.smooth
    asynchronous: true
    cache: false
    sourceSize.width: 640
    sourceSize.height: 360
    visible: !(hi.status === Image.Ready && hi.opacity >= 1)
  }
  Image {
    id: hi
    anchors.fill: parent
    source: wt._bw > 0 && wt._bh > 0 ? wt.hiresSource : ""
    fillMode: wt.fillMode
    smooth: wt.smooth
    mipmap: wt.smooth
    asynchronous: true
    cache: true
    sourceSize.width: wt._bw
    sourceSize.height: wt._bh
    opacity: status === Image.Ready ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
  }
}
