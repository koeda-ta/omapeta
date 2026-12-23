import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Entries.js" as Entries

Item {
  id: root

  property bool opened: false
  property var history: []
  property var pins: []
  property var ocr: ({})
  property var rows: []
  property var marks: []
  property int selectedIndex: 0

  // Super + Shift を押したまま V で選ぶ操作の状態。holding は開いたときの
  // キーがまだ離されていない間、cycled はその間に V で動かした後だけ true。
  property bool holding: false
  property bool cycled: false
  property bool superHeld: false
  property bool shiftHeld: false

  // Shift + ↑↓ の起点と、範囲選択を始める前からの選択。
  property int rangeAnchor: -1
  property var rangeBase: []

  readonly property var activeRow: rows[selectedIndex] || null
  readonly property string home: Quickshell.env("HOME")
  readonly property string ownDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/omapeta"
  readonly property string script: decodeURIComponent(String(Qt.resolvedUrl("omapeta.py")).replace(/^file:\/\//, ""))

  readonly property color foreground: Commons.Color.menu.text
  readonly property color selectedText: Commons.Color.menu.selectedText
  readonly property int margin: Style.spacing.panelPadding
  readonly property int rowHeight: Math.max(Style.space(50), Style.font.body + Style.font.caption + Style.spacing.rowPaddingX * 2)

  function open(payloadJson) {
    marks = []
    rangeAnchor = -1
    holding = false
    cycled = false
    search.text = ""
    rows = []
    opened = true
    rebuild()
    // ピンは上に置いたまま、最新の履歴から選び始める。
    selectedIndex = Math.max(0, rows.findIndex(function(row) { return !row.pinned }))
    pointerGate.reset()
    Qt.callLater(function() { search.forceActiveFocus() })
  }

  function close() {
    opened = false
    holding = false
    cycled = false
    // 閉じている間、コピー内容の写しを画面用に持ち続けない。
    rows = []
    marks = []
  }

  function toggle() {
    if (opened) close()
    else open("{}")
  }

  // Super + Shift + V が押されるたびに呼ばれる。
  function hold() {
    if (!opened) {
      open("{}")
      holding = true
      superHeld = true
      shiftHeld = true
    } else if (holding) {
      cycled = true
      step(1)
    } else {
      close()
    }
  }

  function trackModifier(key, pressed) {
    var isSuper = key === Qt.Key_Super_L || key === Qt.Key_Super_R || key === Qt.Key_Meta
    if (!isSuper && key !== Qt.Key_Shift) return
    if (pressed) {
      // 開いた直後に離したことを取り逃しても、押し直しを続きと誤解しない。
      if (!cycled) holding = false
      return
    }
    if (isSuper) superHeld = false
    else shiftHeld = false
    if (!holding || superHeld || shiftHeld) return
    // 両方離れてから貼る。押されたままだと別のショートカットになる。
    holding = false
    if (cycled) send("paste", activeRow)
  }

  function rebuild() {
    if (!opened) return
    var current = activeRow ? activeRow.key : ""
    rows = Entries.rows(history, pins, ocr, search.text, 100)
    var found = rows.findIndex(function(row) { return row.key === current })
    selectedIndex = found >= 0 ? found : Math.max(0, Math.min(selectedIndex, rows.length - 1))
    Qt.callLater(function() { list.positionViewAtIndex(root.selectedIndex, ListView.Contain) })
  }

  function select(index) {
    if (rows.length === 0) return
    rangeAnchor = -1
    pointerGate.reset()
    selectedIndex = Math.max(0, Math.min(index, rows.length - 1))
    list.positionViewAtIndex(selectedIndex, ListView.Contain)
  }

  function step(delta) {
    if (rows.length > 0) select((selectedIndex + delta + rows.length) % rows.length)
  }

  function selectRange(delta) {
    if (rows.length === 0) return
    if (rangeAnchor < 0) {
      rangeAnchor = selectedIndex
      rangeBase = marks
    }
    var anchor = rangeAnchor
    select(selectedIndex + delta)
    rangeAnchor = anchor
    marks = Entries.markRange(rangeBase, rows, anchor, selectedIndex)
  }

  function markNumber(key) {
    return marks.findIndex(function(mark) { return mark.key === key }) + 1
  }

  function toggleMark(row) {
    if (!row) return
    rangeAnchor = -1
    marks = markNumber(row.key)
      ? marks.filter(function(mark) { return mark.key !== row.key })
      : marks.concat([{ key: row.key, entry: row.entry }])
  }

  function togglePin(row) {
    if (row) pinHelper.submit("toggle-pin", row.entry)
  }

  function send(action, row) {
    var entries = marks.length ? marks.map(function(mark) { return mark.entry }) : row ? [row.entry] : []
    if (entries.length === 0) return
    close()
    pasteHelper.submit(action, entries)
  }

  function notify(message) {
    Quickshell.execDetached(["omarchy-notification-send", "Omapeta", message])
  }

  function handleKey(event) {
    trackModifier(event.key, true)
    var command = event.modifiers & (Qt.MetaModifier | Qt.ControlModifier)
    var shift = event.modifiers & Qt.ShiftModifier
    if (event.key === Qt.Key_Escape) {
      if (marks.length) {
        marks = []
        rangeAnchor = -1
      }
      else if (search.text) search.text = ""
      else close()
    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      if (holding) cycled = true
      else send(shift ? "copy" : "paste", activeRow)
    } else if (event.key === Qt.Key_Tab) {
      toggleMark(activeRow)
      select(selectedIndex + 1)
    } else if (event.key === Qt.Key_Backtab) {
      toggleMark(activeRow)
      select(selectedIndex - 1)
    } else if (command && event.key === Qt.Key_P) togglePin(activeRow)
    else if (event.key === Qt.Key_Up) shift ? selectRange(-1) : step(-1)
    else if (event.key === Qt.Key_Down) shift ? selectRange(1) : step(1)
    else if (event.key === Qt.Key_PageUp) select(selectedIndex - 6)
    else if (event.key === Qt.Key_PageDown) select(selectedIndex + 6)
    else return
    event.accepted = true
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  IpcHandler {
    target: "koeda.omapeta"
    function hold(): void { root.hold() }
  }

  // 履歴の記録は Omarchy 標準のクリップボードに任せ、ここでは読むだけにする。
  FileView {
    id: historyFile
    path: root.home + "/.local/state/omarchy/clipboard-history.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      root.history = Entries.parseList(text())
      root.rebuild()
      ocrDelay.restart()
    }
  }

  FileView {
    id: pinsFile
    path: root.ownDir + "/pins.json"
    printErrors: false
    onLoaded: {
      root.pins = Entries.parseList(text())
      root.rebuild()
    }
  }

  FileView {
    id: ocrFile
    path: root.ownDir + "/ocr.json"
    printErrors: false
    onLoaded: {
      root.ocr = Entries.parseOcr(text())
      root.rebuild()
    }
  }

  // 続けてコピーしている間は OCR を始めず、落ち着いてからまとめて読む。
  Timer {
    id: ocrDelay
    interval: 1500
    onTriggered: {
      if (ocrProc.running) restart()
      else ocrProc.running = true
    }
  }

  Process {
    id: ocrProc
    command: ["python3", root.script, "ocr"]
    onExited: ocrFile.reload()
  }

  Helper {
    id: pinHelper
    script: root.script
    onFinished: function(action, ok) {
      pinsFile.reload()
      if (!ok) root.notify(strings.t("pinFailed"))
    }
  }

  Helper {
    id: pasteHelper
    script: root.script
    onFinished: function(action, ok) { if (!ok) root.notify(strings.t("pasteFailed")) }
  }

  PointerMoveGate { id: pointerGate; referenceItem: card }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.title
    elide: Text.ElideRight
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "omapeta"

    Rectangle { anchors.fill: parent; color: Commons.Color.menu.scrim }
    MouseArea { anchors.fill: parent; onClicked: root.close() }

    BorderSurface {
      id: card
      width: Math.min(Style.space(875), panel.width - Style.gapsOut * 2)
      height: Math.min(Style.space(600), panel.height - Style.gapsOut * 2)
      anchors.centerIn: parent
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))
      padding: root.margin

      MouseArea { anchors.fill: parent; onClicked: search.forceActiveFocus() }

      Item {
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset

        Item {
          id: header
          width: parent.width
          height: Math.max(Style.space(34), Style.font.title + Style.spacing.controlPaddingY * 2)

          Label {
            anchors.fill: search
            verticalAlignment: Text.AlignVCenter
            visible: !search.text && !search.preeditText
            text: strings.t("search")
            font.pixelSize: Style.font.heading
            opacity: 0.58
          }

          // TextInput なので、日本語入力の変換中の文字もそのまま扱える。
          TextInput {
            id: search
            anchors.left: parent.left
            anchors.right: markCount.left
            anchors.rightMargin: Style.spacing.sm
            height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            focus: true
            color: root.foreground
            selectionColor: Commons.Color.menu.selectedBackground
            selectedTextColor: root.selectedText
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.heading
            Keys.priority: Keys.BeforeItem
            Keys.onPressed: function(event) { root.handleKey(event) }
            Keys.onReleased: function(event) { if (!event.isAutoRepeat) root.trackModifier(event.key, false) }
            onTextChanged: {
              root.rangeAnchor = -1
              root.rows = []
              root.selectedIndex = 0
              root.rebuild()
            }
          }

          Label {
            id: markCount
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.marks.length ? strings.tn("marked", root.marks.length).arg(Commons.I18n.formatNumber(root.marks.length)) : ""
            color: root.selectedText
            font.pixelSize: Style.font.body
          }
        }

        ListView {
          id: list
          anchors.top: header.bottom
          anchors.topMargin: Style.spacing.md
          anchors.bottom: hints.top
          anchors.bottomMargin: Style.spacing.md
          anchors.left: parent.left
          width: parent.width / 2 - root.margin
          model: root.rows
          clip: true
          spacing: Style.space(4)
          boundsBehavior: Flickable.StopAtBounds

          WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            target: null
            onWheel: function(event) { Util.wheelScroll(list, event, root.rowHeight * 3) }
          }

          delegate: Rectangle {
            id: row
            required property int index
            required property var modelData
            readonly property bool current: index === root.selectedIndex
            readonly property int mark: root.markNumber(modelData.key)

            width: ListView.view.width
            height: root.rowHeight
            radius: Style.cornerRadius
            color: current ? Commons.Color.menu.selectedBackground : "transparent"

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onPositionChanged: function(mouse) {
                if (pointerGate.moved(row, mouse)) root.selectedIndex = row.index
              }
              onClicked: function(mouse) {
                root.selectedIndex = row.index
                if (mouse.modifiers & Qt.ControlModifier) root.toggleMark(row.modelData)
                else root.send("paste", row.modelData)
              }
            }

            SizedImage {
              id: thumb
              visible: row.modelData.imagePath.length > 0
              anchors.left: parent.left
              anchors.leftMargin: Style.space(12)
              anchors.verticalCenter: parent.verticalCenter
              height: parent.height - Style.space(16)
              width: visible ? height : 0
              url: visible ? Util.fileUrl(row.modelData.imagePath) : ""
            }

            Label {
              anchors.left: thumb.right
              anchors.leftMargin: thumb.visible ? Style.space(10) : 0
              anchors.right: badge.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              color: row.current ? root.selectedText : root.foreground
              opacity: row.modelData.kind === "text" ? 1 : 0.72
              text: {
                var data = row.modelData
                if (data.kind === "image")
                  return data.ocrText || (data.entry.capturedAt ? strings.t("imageFrom").arg(data.entry.capturedAt) : strings.t("image"))
                if (data.kind === "file")
                  return data.fileCount === 1 ? Entries.baseName(data.text) : strings.tn("files", data.fileCount).arg(Commons.I18n.formatNumber(data.fileCount))
                return data.text.trim().replace(/\s+/g, " ")
              }
            }

            Rectangle {
              id: badge
              anchors.right: pin.left
              anchors.verticalCenter: parent.verticalCenter
              visible: row.mark > 0
              width: visible ? Math.max(height, number.implicitWidth + Style.space(10)) : 0
              height: Style.space(22)
              radius: height / 2
              color: root.selectedText

              Label {
                id: number
                anchors.centerIn: parent
                text: Commons.I18n.formatNumber(row.mark)
                color: Commons.Color.menu.background
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }

            Item {
              id: pin
              anchors.right: parent.right
              width: Style.space(36)
              height: parent.height

              Label {
                anchors.centerIn: parent
                visible: row.modelData.pinned || row.current
                text: row.modelData.pinned ? "\u{F0403}" : "\u{F0931}"
                color: row.current ? root.selectedText : root.foreground
                opacity: row.modelData.pinned ? 1 : 0.45
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.togglePin(row.modelData)
              }
            }
          }
        }

        Rectangle {
          id: divider
          visible: root.rows.length > 0
          anchors.left: list.right
          anchors.leftMargin: root.margin / 2
          anchors.top: list.top
          anchors.bottom: list.bottom
          width: Style.normalBorderWidth
          color: Util.alpha(Commons.Color.menu.border, 0.28)
        }

        Item {
          anchors.left: divider.right
          anchors.leftMargin: root.margin
          anchors.right: parent.right
          anchors.top: list.top
          anchors.bottom: list.bottom

          SizedImage {
            id: bigImage
            visible: !!root.activeRow && root.activeRow.imagePath.length > 0
            anchors.fill: parent
            url: visible ? Util.fileUrl(root.activeRow.imagePath) : ""
            verticalAlignment: Image.AlignTop
          }

          Flickable {
            id: preview
            visible: !!root.activeRow && !bigImage.visible
            anchors.fill: parent
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: previewText.implicitHeight

            WheelHandler {
              acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
              target: null
              onWheel: function(event) { Util.wheelScroll(preview, event, Style.font.title * 4) }
            }

            Label {
              id: previewText
              width: preview.width
              text: root.activeRow ? root.activeRow.text : ""
              wrapMode: Text.WrapAnywhere
              elide: Text.ElideNone
              onTextChanged: preview.contentY = 0
            }
          }
        }

        Label {
          anchors.centerIn: parent
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          visible: root.rows.length === 0
          opacity: 0.7
          text: search.text ? strings.t("noMatches").arg(search.text) : strings.t("empty")
        }

        Label {
          id: hints
          anchors.bottom: parent.bottom
          width: parent.width
          text: strings.t("hints")
          font.pixelSize: Style.font.caption
          opacity: 0.55
        }
      }
    }
  }
}
