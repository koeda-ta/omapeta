import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// 画像の大きさと形式を変える。描き込みは Omarchy の omasnap に任せる。
Item {
  id: root

  required property var strings
  required property string script
  property string path: ""
  property real percent: 100
  property int targetWidth: 0
  property int targetHeight: 0
  property string format: "png"
  property real quality: 80
  property var made: null
  property bool failed: false
  property bool stale: false
  property string pendingAction: ""
  signal send(string action, var entry)
  signal saved(string path)
  signal saveFailed()
  signal annotate(string path)

  readonly property int sourceWidth: probe.status === Image.Ready ? probe.implicitWidth : 0
  readonly property int sourceHeight: probe.status === Image.Ready ? probe.implicitHeight : 0
  readonly property var output: helper.running || stale || delay.running ? null : made

  function begin() {
    made = null
    failed = false
    pendingAction = ""
    percent = 100
    targetWidth = 0
    targetHeight = 0
    format = "png"
    resetSize()
    forceActiveFocus()
  }

  function resetSize() {
    if (!sourceWidth || !sourceHeight) return
    targetWidth = Math.max(1, Math.round(sourceWidth * percent / 100))
    targetHeight = Math.max(1, Math.round(sourceHeight * percent / 100))
    refresh()
  }

  function refresh() {
    if (!visible || !targetWidth) return
    failed = false
    delay.restart()
  }

  function perform(action) {
    if (!output) {
      pendingAction = action
      return
    }
    pendingAction = ""
    if (action === "save") helper.submit("save-image", { path: output.path })
    else send(action, { type: "image", path: output.path, mime: output.mime })
  }

  Keys.onReturnPressed: function(event) { perform(event.modifiers & Qt.ShiftModifier ? "copy" : "paste") }

  Image { id: probe; visible: false; asynchronous: true; cache: false; source: root.visible && root.path ? Util.fileUrl(root.path) : ""
    onStatusChanged: if (status === Image.Ready) Qt.callLater(root.resetSize)
  }

  Timer {
    id: delay
    interval: 250
    onTriggered: {
      if (helper.running) { root.stale = true; return }
      root.stale = false
      helper.submit("convert", { path: root.path, width: root.targetWidth, height: root.targetHeight, format: root.format, quality: Math.round(root.quality) })
    }
  }

  Helper {
    id: helper
    script: root.script
    onFinished: function(action, ok, result) {
      if (action === "save-image") {
        if (ok) root.saved(result.path)
        else root.saveFailed()
        return
      }
      if (root.stale) { delay.restart(); return }
      root.failed = !ok
      root.made = ok ? result : null
      if (ok && root.pendingAction) Qt.callLater(function() { root.perform(root.pendingAction) })
    }
  }

  SizedImage {
    id: picture
    anchors { left: parent.left; right: parent.right; top: parent.top; bottom: form.top; bottomMargin: Style.spacing.md }
    url: root.visible && root.path ? Util.fileUrl(root.path) : ""
  }

  Column {
    id: form
    anchors.bottom: buttons.top
    anchors.bottomMargin: Style.spacing.md
    width: parent.width
    spacing: Style.spacing.sm

    PanelSlider {
      width: parent.width
      minimum: 5
      maximum: 100
      step: 5
      value: root.percent
      trackColor: Util.alpha(Commons.Color.menu.text, 0.25)
      fillColor: Commons.Color.menu.text
      knobColor: Commons.Color.menu.text
      onMoved: function(next) { root.percent = next; root.resetSize() }
    }

    Row {
      spacing: Style.spacing.sm
      Field {
        id: widthField
        width: Style.space(80)
        text: root.targetWidth
        validator: IntValidator { bottom: 1; top: 20000 }
        onTextEdited: {
          if (!acceptableInput || !root.sourceWidth) return
          root.targetWidth = Number(text)
          root.targetHeight = Math.max(1, Math.round(root.targetWidth * root.sourceHeight / root.sourceWidth))
          root.refresh()
        }
      }
      PlainText { text: "×"; anchors.verticalCenter: parent.verticalCenter }
      Field {
        id: heightField
        width: Style.space(80)
        text: root.targetHeight
        validator: IntValidator { bottom: 1; top: 20000 }
        onTextEdited: {
          if (!acceptableInput || !root.sourceHeight) return
          root.targetHeight = Number(text)
          root.targetWidth = Math.max(1, Math.round(root.targetHeight * root.sourceWidth / root.sourceHeight))
          root.refresh()
        }
      }
      PlainText { text: "px"; anchors.verticalCenter: parent.verticalCenter }
      // 入力で切れた結び付きを、値が変わるたびに合わせ直す。
      Connections {
        target: root
        function onTargetWidthChanged() { if (Number(widthField.text) !== root.targetWidth) widthField.text = root.targetWidth }
        function onTargetHeightChanged() { if (Number(heightField.text) !== root.targetHeight) heightField.text = root.targetHeight }
      }
    }

    Row {
      spacing: Style.spacing.sm
      Repeater {
        model: ["png", "jpeg", "webp", "avif"]
        delegate: Action {
          required property string modelData
          text: modelData.toUpperCase()
          selected: root.format === modelData
          onClicked: { root.format = modelData; root.refresh() }
        }
      }
    }

    Row {
      visible: root.format !== "png"
      width: parent.width
      spacing: Style.spacing.md
      PlainText { id: qualityLabel; text: root.strings.t("quality").arg(Commons.I18n.formatNumber(Math.round(root.quality))); anchors.verticalCenter: parent.verticalCenter }
      PanelSlider {
        width: parent.width - qualityLabel.width - parent.spacing
        minimum: 10
        maximum: 100
        step: 5
        value: root.quality
        trackColor: Util.alpha(Commons.Color.menu.text, 0.25)
        fillColor: Commons.Color.menu.text
        knobColor: Commons.Color.menu.text
        onMoved: function(next) { root.quality = next; root.refresh() }
      }
    }

    PlainText {
      width: parent.width
      opacity: 0.75
      text: root.failed ? root.strings.t("convertFailed")
        : root.output ? root.strings.t("fileSize").arg(Commons.I18n.formatNumber(Math.max(1, Math.round(root.output.bytes / 1024))))
        : root.strings.t("converting")
    }
  }

  Flow {
    id: buttons
    anchors.bottom: parent.bottom
    width: parent.width
    spacing: Style.spacing.sm
    Action { text: root.strings.t("paste"); onClicked: root.perform("paste") }
    Action { text: root.strings.t("copy"); onClicked: root.perform("copy") }
    Action { text: root.strings.t("save"); onClicked: root.perform("save") }
    Action { text: root.strings.t("annotate"); onClicked: root.annotate(root.path) }
  }
}
