import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Entries.js" as Entries

// 押すと定型文の一覧を出し、選んだものを貼る。右クリックは定型文の編集。
BarWidget {
  id: root
  moduleName: "koeda.omapeta"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool opened: false
  property var snippets: []
  // 中を開いているフォルダ。空なら一番上。
  property string folder: ""
  readonly property var folders: Entries.snippetFolders(snippets)
  readonly property var shown: snippets.filter(function(item) { return item.folder === root.folder })
    .sort(function(a, b) { return a.name.localeCompare(b.name) })

  function open() {
    folder = ""
    listProc.running = true
    opened = true
  }

  function close() { opened = false }

  function call(args) {
    close()
    root.bar.run("omarchy-shell koeda.omapeta " + args)
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // 定型文はパネル側が読み込んでいるものを使う。
  Process {
    id: listProc
    command: ["omarchy-shell", "koeda.omapeta", "snippetList"]
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.snippets = JSON.parse(text) } catch (e) { root.snippets = [] }
      }
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F0A38}"
    tooltipText: strings.t("snippetMenu")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.call("snippets")
      else if (root.opened) root.close()
      else root.open()
    }
  }

  PopupCard {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.opened
    contentWidth: fittedContentWidth(Style.space(280))
    contentHeight: fittedContentHeight(menu.implicitHeight, Style.space(480))

    Flickable {
      anchors.fill: parent
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      contentWidth: width
      contentHeight: menu.implicitHeight

      Column {
        id: menu
        width: parent.width

        PopupMenuRow { visible: root.folder !== ""; text: "‹  " + root.folder; onTriggered: root.folder = "" }
        Repeater {
          model: root.folder ? [] : root.folders
          delegate: PopupMenuRow {
            required property string modelData
            text: "\u{F024B}  " + modelData
            submenu: true
            onTriggered: root.folder = modelData
          }
        }
        Repeater {
          model: root.shown
          delegate: PopupMenuRow {
            required property var modelData
            clip: true
            text: modelData.name.slice(0, 40)
            onTriggered: root.call("pasteSnippet " + modelData.id)
          }
        }
        PopupMenuRow { text: strings.t("manageSnippets"); onTriggered: root.call("snippets") }
      }
    }
  }
}
