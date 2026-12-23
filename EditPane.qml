import QtQuick
import qs.Commons

// 貼る前に文章を直す。元の履歴は変えない。
Item {
  id: root

  required property var strings
  property string original: ""
  signal send(string action, var entry)

  function begin() {
    area.text = original
    area.input.cursorPosition = area.text.length
    area.input.forceActiveFocus()
  }

  function submit(action) {
    if (area.text.trim()) send(action, { type: "text", text: area.text })
  }

  Area {
    id: area
    anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; bottomMargin: Style.spacing.md }
  }

  Row {
    id: buttons
    anchors.bottom: parent.bottom
    spacing: Style.spacing.sm
    Action { text: root.strings.t("paste"); onClicked: root.submit("paste") }
    Action { text: root.strings.t("copy"); onClicked: root.submit("copy") }
  }
}
