import QtQuick
import qs.Commons
import qs.Ui

// 定型文と画像の登録・編集。
Item {
  id: root

  required property var strings
  property var snippet: ({})
  property bool confirming: false
  signal save(var snippet)
  signal remove(var snippet)

  readonly property bool isImage: snippet.type === "image"

  function begin() {
    confirming = false
    nameField.text = snippet.name || ""
    folderField.text = snippet.folder || ""
    area.text = snippet.text || ""
    nameField.forceActiveFocus()
  }

  function submit() {
    if (!isImage && !area.text.trim()) return
    var next = Object.assign({}, snippet, { name: nameField.text, folder: folderField.text })
    if (!isImage) next.text = area.text
    save(next)
  }

  Column {
    id: form
    width: parent.width
    spacing: Style.space(6)
    PlainText { text: root.strings.t("name") }
    Field { id: nameField; width: parent.width; Keys.onReturnPressed: folderField.forceActiveFocus() }
    PlainText { text: root.strings.t("folder") }
    Field { id: folderField; width: parent.width; Keys.onReturnPressed: root.isImage ? root.submit() : area.input.forceActiveFocus() }
    PlainText { visible: !root.isImage; text: root.strings.t("content") }
  }

  Area {
    id: area
    visible: !root.isImage
    anchors { left: parent.left; right: parent.right; top: form.bottom; bottom: tip.top; topMargin: Style.space(6); bottomMargin: Style.space(6) }
  }

  SizedImage {
    visible: root.isImage
    anchors.fill: area
    url: root.isImage ? Util.fileUrl(root.snippet.path) : ""
  }

  PlainText {
    id: tip
    anchors.bottom: buttons.top
    anchors.bottomMargin: Style.spacing.md
    width: parent.width
    wrapMode: Text.Wrap
    opacity: 0.7
    font.pixelSize: Style.font.bodySmall
    text: root.isImage ? "" : root.strings.t("placeholderTip")
  }

  Row {
    id: buttons
    anchors.bottom: parent.bottom
    spacing: Style.spacing.sm
    Action { text: root.strings.t("save"); onClicked: root.submit() }
    Action {
      visible: !!root.snippet.id
      text: root.strings.t(root.confirming ? "deleteConfirm" : "delete")
      onClicked: {
        if (root.confirming) root.remove(root.snippet)
        else root.confirming = true
      }
    }
  }
}
