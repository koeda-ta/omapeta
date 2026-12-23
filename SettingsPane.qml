import QtQuick
import qs.Commons

Item {
  id: root

  required property var strings
  property var settings: ({ folders: [], urlInfo: false, doubleCopy: false })
  signal save(var settings)

  function begin() { folder.text = ""; folder.forceActiveFocus() }
  function change(values) { save(Object.assign({}, settings, values)) }

  Column {
    width: parent.width
    spacing: Style.spacing.md

    PlainText { text: root.strings.t("folders"); font.bold: true }
    Repeater {
      model: root.settings.folders
      delegate: Item {
        id: line
        required property string modelData
        width: parent.width
        height: drop.height
        PlainText { anchors { left: parent.left; right: drop.left; rightMargin: Style.spacing.sm; verticalCenter: parent.verticalCenter } text: line.modelData; elide: Text.ElideMiddle }
        Action {
          id: drop
          anchors.right: parent.right
          text: root.strings.t("removeFolder")
          onClicked: root.change({ folders: root.settings.folders.filter(function(path) { return path !== line.modelData }) })
        }
      }
    }
    Row {
      width: parent.width
      spacing: Style.spacing.sm
      function add() {
        if (!folder.text.trim()) return
        root.change({ folders: root.settings.folders.concat([folder.text]) })
        folder.text = ""
      }
      Field { id: folder; width: parent.width - addButton.width - parent.spacing; placeholderText: "~/Documents"; Keys.onReturnPressed: parent.add() }
      Action { id: addButton; text: root.strings.t("addFolder"); onClicked: parent.add() }
    }

    Option { label: root.strings.t("urlInfo"); note: root.strings.t("urlInfoNote"); on: root.settings.urlInfo; onToggled: root.change({ urlInfo: !root.settings.urlInfo }) }
    Option { label: root.strings.t("doubleCopy"); note: root.strings.t("doubleCopyNote"); on: root.settings.doubleCopy; onToggled: root.change({ doubleCopy: !root.settings.doubleCopy }) }
  }

  component Option: Item {
    id: option
    property string label
    property string note
    property bool on
    signal toggled()
    width: parent.width
    height: Math.max(words.height, toggle.height)
    Column {
      id: words
      anchors { left: parent.left; right: toggle.left; rightMargin: Style.spacing.md }
      PlainText { width: parent.width; text: option.label; font.bold: true }
      PlainText { width: parent.width; text: option.note; wrapMode: Text.Wrap; font.pixelSize: Style.font.bodySmall; opacity: 0.75 }
    }
    Action { id: toggle; anchors.right: parent.right; selected: option.on; text: root.strings.t(option.on ? "on" : "off"); onClicked: option.toggled() }
  }
}
