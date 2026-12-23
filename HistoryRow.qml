import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Entries.js" as Entries
import "Colors.js" as Colors

Rectangle {
  id: root

  required property int index
  required property var modelData
  property var strings
  property bool current: false
  property int mark: 0
  property bool expanded: false
  property var pointer
  property var info: null

  property bool showsOcr: true
  signal hovered()
  signal clicked(var mouse)
  signal pinToggled()
  signal dragStarted()
  signal dragEnded()

  readonly property color ink: current ? Commons.Color.menu.selectedText : Commons.Color.menu.text

  radius: Style.cornerRadius
  color: current ? Commons.Color.menu.selectedBackground : "transparent"

  function dragData() {
    var entry = modelData.entry
    if (entry.type === "text") return modelData.kind === "file" ? { "text/uri-list": entry.text } : { "text/plain": entry.text }
    return { "text/uri-list": Util.fileUrl(entry.path) + "\r\n" }
  }

  Drag.dragType: Drag.Automatic
  Drag.supportedActions: Qt.CopyAction
  Drag.onDragFinished: { Drag.active = false; dragEnded() }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    property point origin
    property bool dragged: false
    onPressed: function(mouse) { origin = Qt.point(mouse.x, mouse.y); dragged = false }
    onPositionChanged: function(mouse) {
      if (!pressed) {
        if (root.pointer.moved(root, mouse)) root.hovered()
        return
      }
      if (dragged || Math.abs(mouse.x - origin.x) + Math.abs(mouse.y - origin.y) < 12) return
      dragged = true
      root.Drag.mimeData = root.dragData()
      // 先に隠すと、掴んだ操作が無効になってドラッグを始められない。
      Qt.callLater(root.dragStarted)
      root.Drag.active = true
    }
    onClicked: function(mouse) { if (!dragged) root.clicked(mouse) }
  }

  Rectangle {
    id: swatch
    readonly property var parsed: root.modelData.kind === "color" ? Colors.parse(root.modelData.text) : null
    visible: parsed !== null
    anchors { left: parent.left; leftMargin: Style.space(12); verticalCenter: parent.verticalCenter }
    width: visible ? Style.space(24) : 0
    height: Style.space(24)
    radius: Style.space(4)
    color: parsed ? Qt.rgba(parsed.r, parsed.g, parsed.b, parsed.a) : "transparent"
    border.width: 1
    border.color: Util.alpha(Commons.Color.menu.text, 0.3)
  }

  SizedImage {
    id: thumb
    visible: root.modelData.imagePath.length > 0
    anchors { left: swatch.right; verticalCenter: parent.verticalCenter }
    height: parent.height - Style.space(16)
    width: visible ? Math.min(height, Style.space(160)) : 0
    url: visible ? Util.fileUrl(root.modelData.imagePath) : ""
  }

  Column {
    anchors { left: thumb.right; right: badge.left; rightMargin: Style.space(8); verticalCenter: parent.verticalCenter }
    anchors.leftMargin: thumb.visible || swatch.visible ? Style.space(10) : 0

    PlainText {
      width: parent.width
      visible: text !== ""
      color: root.ink
      font.pixelSize: Style.font.caption
      opacity: 0.65
      text: root.modelData.folder || (root.info && root.info.title ? root.info.title : "")
    }
    PlainText {
      width: parent.width
      color: root.ink
      font.pixelSize: Style.font.title
      opacity: root.modelData.kind === "text" || root.modelData.title ? 1 : 0.8
      wrapMode: root.expanded ? Text.Wrap : Text.NoWrap
      maximumLineCount: root.expanded ? 5 : 1
      text: {
        var data = root.modelData
        if (data.title && !(root.expanded && data.text && data.snippet)) return data.title
        if (data.kind === "image")
          return (root.showsOcr && data.ocrText) || (data.entry.capturedAt ? root.strings.t("imageFrom").arg(data.entry.capturedAt) : root.strings.t("image"))
        if (data.kind === "file")
          return data.fileCount === 1 ? Entries.baseName(data.text) : root.strings.tn("files", data.fileCount).arg(Commons.I18n.formatNumber(data.fileCount))
        return root.expanded ? data.text.trim() : data.text.trim().replace(/\s+/g, " ")
      }
    }
  }

  Rectangle {
    id: badge
    anchors { right: pin.left; verticalCenter: parent.verticalCenter }
    visible: root.mark > 0
    width: visible ? Math.max(height, number.implicitWidth + Style.space(10)) : 0
    height: Style.space(22)
    radius: height / 2
    color: Commons.Color.menu.selectedText
    PlainText {
      id: number
      anchors.centerIn: parent
      text: Commons.I18n.formatNumber(root.mark)
      color: Commons.Color.menu.background
      font.pixelSize: Style.font.caption
      font.bold: true
    }
  }

  Item {
    id: pin
    readonly property bool available: !root.modelData.snippet && root.modelData.entry.type !== "file"
    anchors.right: parent.right
    width: Style.space(36)
    height: parent.height
    PlainText {
      anchors.centerIn: parent
      visible: pin.available && (root.modelData.pinned || root.current)
      font.pixelSize: Style.font.title
      text: root.modelData.pinned ? "\u{F0403}" : "\u{F0931}"
      color: root.ink
      opacity: root.modelData.pinned ? 1 : 0.45
    }
    MouseArea { anchors.fill: parent; enabled: pin.available; cursorShape: Qt.PointingHandCursor; onClicked: root.pinToggled() }
  }
}
