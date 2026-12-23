import QtQuick
import qs.Commons

Item {
  id: root

  required property var strings
  property var settings: ({ folders: [], urlInfo: false, doubleCopy: false })
  required property string script
  property bool switching: false
  property var apps: []
  signal save(var settings)
  signal record(bool on)

  function begin() { folder.text = ""; folder.forceActiveFocus(); if (settings.record) appsHelper.submit("apps", null) }
  function change(values) { save(Object.assign({}, settings, values)) }

  function toggleApp(name) {
    var names = settings.excluded
    change({ excluded: names.indexOf(name) >= 0 ? names.filter(function(other) { return other !== name }) : names.concat([name]) })
  }

  Helper {
    id: appsHelper
    script: root.script
    onFinished: function(action, ok, result) { if (ok && result) root.apps = result }
  }

  Flickable {
  id: flick
  anchors.fill: parent
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  contentHeight: body.implicitHeight

  Column {
    id: body
    width: flick.width
    spacing: Style.spacing.md

    Option {
      label: root.strings.t("record")
      note: root.strings.t(root.switching ? "recordSwitching" : root.settings.record ? "recordOnNote" : "recordOffNote")
      on: root.settings.record
      enabled: !root.switching
      onToggled: root.record(!root.settings.record)
    }

    PlainText { visible: root.settings.record; text: root.strings.t("excluded"); font.bold: true }
    PlainText { visible: root.settings.record; width: parent.width; text: root.strings.t("excludedNote"); wrapMode: Text.Wrap; font.pixelSize: Style.font.bodySmall; opacity: 0.75 }
    Flow {
      visible: root.settings.record
      width: parent.width
      spacing: Style.space(4)
      Repeater {
        model: root.settings.record ? root.settings.excluded.concat(root.apps.filter(function(name) { return root.settings.excluded.indexOf(name) < 0 })) : []
        delegate: Action {
          required property string modelData
          text: modelData
          selected: root.settings.excluded.indexOf(modelData) >= 0
          onClicked: root.toggleApp(modelData)
        }
      }
    }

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
