import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Entries.js" as Entries

// 定型文の {{宛名}} のような穴を、貼る直前に埋める。
Item {
  id: root

  required property var strings
  property string template: ""
  property var names: []
  property var values: ({})
  signal send(string action, var entry)

  function preset(name) {
    var now = new Date(), locale = Qt.locale(Commons.I18n.formatLocale)
    if (/^(日付|今日|date|today)$/i.test(name)) return now.toLocaleDateString(locale, Locale.ShortFormat)
    if (/^(時刻|time)$/i.test(name)) return now.toLocaleTimeString(locale, Locale.ShortFormat)
    return ""
  }

  function begin() {
    var next = {}
    var found = Entries.placeholders(template)
    found.forEach(function(name) { next[name] = preset(name) })
    values = next
    names = []
    names = found
    Qt.callLater(function() { if (fields.count) fields.itemAt(0).focusField() })
  }

  function submit(action) { send(action, { type: "text", text: Entries.fill(template, values) }) }

  function set(name, value) {
    var next = Object.assign({}, values)
    next[name] = value
    values = next
  }

  Column {
    id: form
    width: parent.width
    spacing: Style.spacing.md

    Repeater {
      id: fields
      model: root.names
      delegate: Column {
        id: line
        required property string modelData
        required property int index
        width: form.width
        spacing: Style.space(4)
        function focusField() { field.forceActiveFocus(); field.selectAll() }
        PlainText { text: line.modelData; width: parent.width }
        Field {
          id: field
          width: parent.width
          Component.onCompleted: text = root.preset(line.modelData)
          onTextChanged: root.set(line.modelData, text)
          Keys.onReturnPressed: {
            if (line.index + 1 < fields.count) fields.itemAt(line.index + 1).focusField()
            else root.submit("paste")
          }
        }
      }
    }
  }

  Flickable {
    anchors { left: parent.left; right: parent.right; top: form.bottom; bottom: buttons.top; topMargin: Style.spacing.md; bottomMargin: Style.spacing.md }
    clip: true
    contentHeight: result.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    PlainText {
      id: result
      width: parent.width
      wrapMode: Text.Wrap
      elide: Text.ElideNone
      opacity: 0.75
      text: Entries.fill(root.template, root.values)
    }
  }

  Row {
    id: buttons
    anchors.bottom: parent.bottom
    spacing: Style.spacing.sm
    Action { text: root.strings.t("paste"); onClicked: root.submit("paste") }
    Action { text: root.strings.t("copy"); onClicked: root.submit("copy") }
  }
}
