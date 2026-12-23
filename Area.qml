import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// 複数行の入力欄。貼り付けた文字の書式は受け取らない。
BorderSurface {
  id: root

  property alias text: edit.text
  property alias input: edit

  color: "transparent"
  radius: Style.cornerRadius
  borderSpec: Border.controlSpec(edit.activeFocus ? "focus" : "normal", Commons.Color.menu.text, Commons.Color.menu.selectedText)

  Flickable {
    id: flick
    anchors.fill: parent
    anchors.margins: Style.space(10)
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: edit.height

    function reveal(area) {
      if (area.y < contentY) contentY = area.y
      else if (area.y + area.height > contentY + height) contentY = area.y + area.height - height
    }

    TextEdit {
      id: edit
      width: flick.width
      height: Math.max(flick.height, contentHeight)
      textFormat: TextEdit.PlainText
      wrapMode: TextEdit.Wrap
      selectByMouse: true
      color: Commons.Color.menu.text
      selectionColor: Commons.Color.menu.selectedBackground
      selectedTextColor: Commons.Color.menu.selectedText
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.title
      onCursorRectangleChanged: flick.reveal(cursorRectangle)
    }
  }
}
