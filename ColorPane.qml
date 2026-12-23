import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Colors.js" as Colors

// 色味を直し、選んだ形式で貼る。
Item {
  id: root

  required property var strings
  property string original: ""
  property real hue: 0
  property real saturation: 0
  property real lightness: 0
  property real alpha: 1
  property int choice: 0
  readonly property var formats: ["HEX", "RGB", "HSL", "OKLCH"]
  // 動かすまでは元の値を使い、変換の丸めで色を変えない。
  property var exact: null
  readonly property var value: exact || Colors.fromHsl(hue, saturation, lightness, alpha)
  // 言語で長さが変わるので、いちばん長い名前に幅をそろえる。
  readonly property real labelWidth: Math.max(Style.space(70), hueRow.labelWidth, saturationRow.labelWidth, lightnessRow.labelWidth)
  signal send(string action, var entry)

  function begin() {
    var parsed = Colors.parse(original) || { r: 0, g: 0, b: 0, a: 1 }
    var hsl = Colors.toHsl(parsed)
    hue = hsl.h
    saturation = hsl.s
    lightness = hsl.l
    alpha = parsed.a
    exact = parsed
    choice = 0
    forceActiveFocus()
  }

  function submit(action) { send(action, { type: "text", text: Colors.format(value, formats[choice]) }) }

  Keys.onPressed: function(event) {
    if (event.key === Qt.Key_Up) choice = (choice + 3) % 4
    else if (event.key === Qt.Key_Down) choice = (choice + 1) % 4
    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) submit(event.modifiers & Qt.ShiftModifier ? "copy" : "paste")
    else return
    event.accepted = true
  }

  component Channel: Row {
    id: channel
    property string label
    readonly property real labelWidth: Math.ceil(name.implicitWidth)
    property real value
    property real maximum: 1
    signal moved(real value)
    width: parent.width
    spacing: Style.spacing.md
    PlainText { id: name; width: root.labelWidth; text: channel.label; anchors.verticalCenter: parent.verticalCenter }
    PanelSlider {
      width: channel.width - root.labelWidth - channel.spacing
      maximum: channel.maximum
      step: channel.maximum / 100
      value: channel.value
      trackColor: Util.alpha(Commons.Color.menu.text, 0.25)
      fillColor: Commons.Color.menu.text
      knobColor: Commons.Color.menu.text
      onMoved: function(next) { channel.moved(next) }
    }
  }

  Column {
    width: parent.width
    spacing: Style.spacing.md

    Rectangle {
      width: parent.width
      height: Style.space(90)
      radius: Style.cornerRadius
      color: Qt.rgba(root.value.r, root.value.g, root.value.b, root.value.a)
      border.width: 1
      border.color: Util.alpha(Commons.Color.menu.text, 0.3)
    }

    Channel { id: hueRow; label: root.strings.t("hue"); maximum: 360; value: root.hue; onMoved: function(next) { root.exact = null; root.hue = next } }
    Channel { id: saturationRow; label: root.strings.t("saturation"); value: root.saturation; onMoved: function(next) { root.exact = null; root.saturation = next } }
    Channel { id: lightnessRow; label: root.strings.t("lightness"); value: root.lightness; onMoved: function(next) { root.exact = null; root.lightness = next } }

    Column {
      width: parent.width
      Repeater {
        model: root.formats
        delegate: Rectangle {
          id: line
          required property string modelData
          required property int index
          width: parent.width
          height: Style.space(36)
          radius: Style.cornerRadius
          color: index === root.choice ? Commons.Color.menu.selectedBackground : "transparent"
          PlainText {
            anchors { left: parent.left; right: parent.right; leftMargin: Style.space(10); verticalCenter: parent.verticalCenter }
            text: Colors.format(root.value, line.modelData)
            color: line.index === root.choice ? Commons.Color.menu.selectedText : Commons.Color.menu.text
          }
          MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.choice = line.index }
        }
      }
    }
  }

  Row {
    anchors.bottom: parent.bottom
    spacing: Style.spacing.sm
    Action { text: root.strings.t("paste"); onClicked: root.submit("paste") }
    Action { text: root.strings.t("copy"); onClicked: root.submit("copy") }
  }
}
