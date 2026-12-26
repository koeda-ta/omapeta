import QtQuick
import qs.Commons as Commons
import qs.Ui

// 押すと、定型文を編集する状態で Omapeta を開く。
BarWidget {
  id: root
  moduleName: "koeda.omapeta"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F0A38}"
    tooltipText: strings.t("manageSnippets")
    onPressed: function(mouseButton) { root.bar.run("omarchy-shell koeda.omapeta snippets") }
  }
}
