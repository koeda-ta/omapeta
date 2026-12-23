import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Button {
  foreground: Commons.Color.menu.text
  accent: Commons.Color.menu.selectedText
  fontFamily: Style.font.menuFamily
  fontSize: Style.font.bodySmall
  bordered: true
  focusable: true
}
