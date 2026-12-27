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
  property bool readsJapanese: true
  // 日本語の画面で読み取りデータがないと、日本語が無関係な英字として読まれる。
  readonly property bool needsJapanese: Commons.I18n.language === "ja" && !readsJapanese
  property var rows: []
  property var marks: []
  property var snippets: []
  // 定型文を絞り込んでいるフォルダ。空ならすべて。
  property string shownFolder: ""
  readonly property var folders: Entries.snippetFolders(snippets)
  property var files: []
  property var settings: ({ folders: [], urlInfo: false, doubleCopy: false, record: false, excluded: [], localsend: false })
  // LocalSend で送るもの、見つかった端末、Enter で送る端末。
  property var outbox: []
  property var devices: []
  property int deviceIndex: 0
  property var urlInfos: ({})

  // "history" / "snippets" / "files"
  property string tab: "history"
  // バーから開いたとき。定型文を選んでも貼り付けず、編集する。
  property bool managing: false
  // 右側に開いている画面。空なら内容の表示。
  property string pane: ""
  property bool expanded: false
  property bool filterOpen: false
  property string filterKind: ""
  property int filterLength: 0
  property bool filterAtMost: false
  property bool dragging: false
  // 持ち手で動かした、画面中央からのずれ。シェルを再起動するまで覚えておく。
  property real moveX: 0
  property real moveY: 0
  property bool settingsReady: false
  // 鍵が読めず、履歴を出せない。
  property bool locked: false
  property bool temporary: false
  property bool editNewest: false
  // すべて消す操作は、もう一度押されるまで実行しない。
  property bool clearing: false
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
    pane = ""
    tab = "history"
    managing = false
    shownFolder = ""
    dragging = false
    clearFilter()
    search.text = ""
    rows = []
    opened = true
    rebuild()
    // ピンは上に置いたまま、最新の履歴から選び始める。
    selectedIndex = Math.max(0, rows.findIndex(function(row) { return !row.pinned }))
    pointerGate.reset()
    Qt.callLater(function() { search.forceActiveFocus() })
  }

  function manageSnippets() {
    // 編集中の内容を、もう一度開く操作で消してしまわない。
    if (opened && pane) return
    if (!opened) open("{}")
    setTab("snippets")
    managing = true
  }

  function close() {
    opened = false
    holding = false
    cycled = false
    // 閉じている間、コピー内容の写しを画面用に持ち続けない。
    rows = []
    marks = []
    files = []
    outbox = []
    pane = ""
    dragging = false
  }

  function clearFilter() {
    filterOpen = false
    filterKind = ""
    filterLength = 0
    filterAtMost = false
  }

  function refresh(index) {
    if (index) ocrDelay.restart()
    if (loadProc.running) loadProc.again = true
    else loadProc.running = true
  }

  function setTemporary(on) {
    if (!settings.record) {
      showPane("settings")
      return
    }
    marks = []
    temporary = on
    history = []
    pins = []
    restart()
    storeHelper.submit("temporary", on)
  }

  function forget(row) {
    if (row && settings.record && tab === "history" && !row.pinned) storeHelper.submit("forget", row.entry)
  }

  function setFilter(kind) {
    filterKind = filterKind === kind ? "" : kind
    restart()
  }

  function showFolder(name) {
    shownFolder = name
    marks = []
    restart()
  }

  // すべてと各フォルダを順に切り替える。
  function stepFolder(delta) {
    var choices = [""].concat(folders)
    showFolder(choices[(choices.indexOf(shownFolder) + delta + choices.length) % choices.length])
  }

  function newSnippet() {
    var folder = tab === "snippets" ? shownFolder : ""
    setTab("snippets")
    if (folder) showFolder(folder)
    addSnippet(null)
  }

  function saveSnippet(snippet) {
    // 絞り込んだまま別のフォルダに移したときは、移した先を出す。
    var folder = shownFolder ? snippet.folder.trim().slice(0, 60) : ""
    storeHelper.submit("snippet-save", snippet)
    setTab("snippets")
    if (folder) showFolder(folder)
  }

  function setTab(name) {
    tab = name
    shownFolder = ""
    marks = []
    clearFilter()
    pane = ""
    if (name === "files") filesProc.running = true
    restart()
    search.forceActiveFocus()
  }

  // 条件が変わったので、先頭から選び直す。
  function restart() {
    rangeAnchor = -1
    rows = []
    selectedIndex = 0
    rebuild()
  }

  function showPane(name) {
    pane = name
    var target = { edit: editPane, fill: fillPane, snippet: snippetPane, color: colorPane, image: imagePane, settings: settingsPane }[name]
    Qt.callLater(function() { if (root.pane === name) target.begin() })
  }

  function closePane() {
    pane = ""
    search.forceActiveFocus()
  }

  function submitPane() {
    if (pane === "snippet") snippetPane.submit()
    else if (pane === "edit") editPane.submit("paste")
    else if (pane === "fill") fillPane.submit("paste")
    else if (pane === "color") colorPane.submit("paste")
    else if (pane === "image") imagePane.perform("paste")
    else if (pane === "localsend") sendToDevice(devices[deviceIndex])
  }

  function editRow(row) {
    if (!row) return
    if (row.snippet) {
      snippetPane.snippet = row.snippet
      showPane("snippet")
    } else if (row.imagePath) {
      imagePane.path = row.imagePath
      showPane("image")
    } else if (row.kind === "color") {
      colorPane.original = row.entry.text
      showPane("color")
    } else if (row.entry.type === "text" && row.kind !== "file") {
      editPane.original = row.entry.text
      showPane("edit")
    }
  }

  function addSnippet(row) {
    if (row && (row.snippet || row.kind === "file")) return
    snippetPane.snippet = !row ? { type: "text", text: "", folder: tab === "snippets" ? shownFolder : "" }
      : row.entry.type === "image" ? { type: "image", path: row.entry.path, mime: row.entry.mime }
      : { type: "text", text: row.entry.text }
    showPane("snippet")
  }

  function openUrl(row) {
    if (!row || row.kind !== "url") return
    var url = row.entry.text.trim()
    close()
    Quickshell.execDetached(["omarchy-launch-browser", url])
  }

  function annotate(path) {
    close()
    Quickshell.execDetached(["omasnap", "--file", path])
  }

  function captureText() {
    close()
    Quickshell.execDetached(["python3", "-B", script, "capture-text"])
  }

  function pickColor() {
    close()
    if (!pickProc.running) pickProc.running = true
  }

  function openColor(value) {
    open("{}")
    colorPane.original = value
    showPane("color")
  }

  // 直した内容をそのまま渡す。
  function sendEntry(action, entry) {
    close()
    pasteHelper.submit(action, [entry])
  }

  function toggle() {
    if (opened) close()
    else open("{}")
  }

  // バーの一覧で選んだ定型文を貼る。入力する所があれば、パネルで入力してもらう。
  function pasteSnippet(id) {
    var row = Entries.snippetRows(snippets, "").find(function(item) { return item.snippet.id === id })
    if (!row) return
    if (row.entry.type === "text" && Entries.placeholders(row.entry.text).length) {
      open("{}")
      setTab("snippets")
      fillPane.template = row.entry.text
      showPane("fill")
    } else {
      close()
      pasteHelper.submit("paste", [row.entry])
    }
  }

  // Super + Shift + V（定型文は B）が押されるたびに呼ばれる。
  function hold(name) {
    if (!opened) {
      open("{}")
      if (name !== "history") setTab(name)
      holding = true
      superHeld = true
      shiftHeld = true
    } else if (!pane && tab !== name) {
      cycled = false
      setTab(name)
    } else if (holding) {
      cycled = true
      step(1)
    } else if (!pane) {
      // 編集中の内容を、開くキーで消してしまわない。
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
    // ドラッグ中に行を作り直すと、運んでいる内容が失われる。
    if (!opened || dragging) return
    var current = activeRow ? activeRow.key : ""
    rows = tab === "snippets" ? Entries.snippetRows(snippets, search.text, shownFolder)
      : tab === "files" ? Entries.fileRows(files, search.text)
      : Entries.rows(history, pins, ocr, search.text, 100, { kind: filterKind, length: filterLength, atMost: filterAtMost })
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
    if (row && tab === "history") storeHelper.submit("toggle-pin", row.entry)
  }

  // 選んだ順の内容。選択がなければ、今の行。
  function picked(row) {
    return marks.length ? marks.map(function(mark) { return mark.entry }) : row ? [row.entry] : []
  }

  // 右側に送り先を出す。開くたびに端末を探し直す。
  function openSend() {
    if (!settings.localsend || !picked(activeRow).length) return
    outbox = picked(activeRow)
    pane = "localsend"
    if (!devicesProc.running) devicesProc.running = true
  }

  function sendToDevice(device) {
    if (!device || !outbox.length) return
    var entries = outbox
    close()
    notify(tr.t("localsendSending").arg(device.alias))
    localsendHelper.targets.push(device.alias)
    localsendHelper.submit("localsend-send", { ip: device.ip, entries: entries })
  }

  // 送り先を出している間は、キーで端末を選ぶ。
  function handleSendKey(event) {
    var count = devices.length
    if (event.key === Qt.Key_Escape) closePane()
    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) sendToDevice(devices[deviceIndex])
    else if (count && event.key === Qt.Key_Up) deviceIndex = (deviceIndex + count - 1) % count
    else if (count && event.key === Qt.Key_Down) deviceIndex = (deviceIndex + 1) % count
    event.accepted = true
  }

  function send(action, row) {
    if (managing && tab === "snippets" && action === "paste") {
      editRow(row || activeRow)
      return
    }
    var entries = picked(row)
    if (entries.length === 0) return
    if (!marks.length && row.snippet && row.entry.type === "text" && Entries.placeholders(row.entry.text).length) {
      fillPane.template = row.entry.text
      showPane("fill")
      return
    }
    close()
    pasteHelper.submit(action, entries)
  }

  function notify(message) {
    Quickshell.execDetached(["omarchy-notification-send", "Omapeta", message])
  }

  function pickFilter(event) {
    var kinds = { T: "text", U: "url", C: "color", I: "image", F: "file" }
    var letter = String(event.text).toUpperCase()
    if (letter === "A") filterKind = ""
    else if (kinds[letter]) filterKind = kinds[letter]
    else return false
    restart()
    return true
  }

  function handleKey(event) {
    trackModifier(event.key, true)
    var wasClearing = clearing
    if (event.key !== Qt.Key_Shift) clearing = false
    var command = event.modifiers & (Qt.MetaModifier | Qt.ControlModifier)
    var shift = event.modifiers & Qt.ShiftModifier
    if (pane === "localsend") return handleSendKey(event)
    if (filterOpen && !search.text && !command && pickFilter(event)) {
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_Escape) {
      if (marks.length) {
        marks = []
        rangeAnchor = -1
      }
      else if (search.text) search.text = ""
      else if (tab === "snippets" && shownFolder) showFolder("")
      else if (filterOpen) { clearFilter(); restart() }
      else close()
    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      if (holding) cycled = true
      else if (command) openSend()
      else send(shift ? "copy" : "paste", activeRow)
    } else if (event.key === Qt.Key_Tab) {
      toggleMark(activeRow)
      select(selectedIndex + 1)
    } else if (event.key === Qt.Key_Backtab) {
      toggleMark(activeRow)
      select(selectedIndex - 1)
    } else if (command && event.key === Qt.Key_P) togglePin(activeRow)
    else if (command && event.key === Qt.Key_E) editRow(activeRow)
    else if (command && event.key === Qt.Key_R) openUrl(activeRow)
    else if (command && event.key === Qt.Key_S) addSnippet(activeRow)
    else if (command && event.key === Qt.Key_N) newSnippet()
    // 検索欄が空の間は、← → で定型文のフォルダを切り替える。
    else if ((event.key === Qt.Key_Left || event.key === Qt.Key_Right) && tab === "snippets" && !pane
        && folders.length && !search.text && !search.preeditText && !command && !shift)
      stepFolder(event.key === Qt.Key_Left ? -1 : 1)
    else if (command && event.key === Qt.Key_L) setTemporary(!temporary)
    else if (event.key === Qt.Key_Delete && settings.record && tab === "history" && (shift || search.cursorPosition === search.length)) {
      if (!shift) forget(activeRow)
      else if (wasClearing) storeHelper.submit("forget", null)
      else clearing = true
    }
    else if (command && event.key === Qt.Key_1) setTab("history")
    else if (command && event.key === Qt.Key_2) setTab("snippets")
    else if (command && event.key === Qt.Key_3) setTab("files")
    else if (command && event.key === Qt.Key_T && tab === "history") {
      if (filterOpen) { clearFilter(); restart() }
      else filterOpen = true
    }
    else if (event.key === Qt.Key_Space && !search.text && !command) expanded = !expanded
    else if (event.key === Qt.Key_Up) shift ? selectRange(-1) : step(-1)
    else if (event.key === Qt.Key_Down) shift ? selectRange(1) : step(1)
    else if (event.key === Qt.Key_PageUp) select(selectedIndex - 6)
    else if (event.key === Qt.Key_PageDown) select(selectedIndex + 6)
    else return
    event.accepted = true
  }

  Commons.Translations { id: tr; directory: Qt.resolvedUrl("i18n") }

  IpcHandler {
    target: "koeda.omapeta"
    function hold(): void { root.hold("history") }
    function holdSnippets(): void { root.hold("snippets") }
    function snippets(): void { root.manageSnippets() }
    function snippetList(): string {
      return JSON.stringify(root.snippets.map(function(item) { return { id: item.id, name: item.name, folder: item.folder } }))
    }
    function pasteSnippet(id: string): void { root.pasteSnippet(id) }
    function captureText(): void { root.captureText() }
    function pickColor(): void { root.pickColor() }
  }

  // 標準のクリップボードが記録しているときは、そのファイルの変化を見て読み直す。
  FileView {
    path: root.settingsReady && !root.settings.record ? root.home + "/.local/state/omarchy/clipboard-history.json" : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.refresh(true)
  }

  // Omapeta が記録するときは、これが標準の代わりにコピーを見張る。
  Process {
    id: recordProc
    running: root.settingsReady && root.settings.record && !recordRetry.running
    command: ["setpriv", "--pdeathsig", "TERM", "python3", "-B", root.script, "record"]
    stdout: SplitParser {
      onRead: function(line) {
        if (line === "double" && root.settings.doubleCopy && !root.opened) root.editNewest = true
        if (line === "changed" || root.editNewest) root.refresh(line === "changed")
      }
    }
    onExited: if (root.settings.record) recordRetry.restart()
  }

  Timer { id: recordRetry; interval: 5000 }

  Process {
    id: loadProc
    property bool again: false
    command: ["python3", "-B", root.script, "load"]
    stdout: StdioCollector { id: loaded }
    onExited: function(code) {
      if (again) {
        again = false
        Qt.callLater(function() { loadProc.running = true })
        return
      }
      var data = null
      try { data = JSON.parse(loaded.text) } catch (e) {}
      if (code !== 0 || !data) {
        if (!root.locked) root.notify(tr.t("locked"))
        root.locked = true
        return
      }
      root.locked = false
      root.history = Entries.parseList(JSON.stringify(data.history))
      root.pins = Entries.parseList(JSON.stringify(data.pins))
      root.ocr = Entries.parseOcr(JSON.stringify(data.ocr))
      root.readsJapanese = data.readsJapanese !== false
      root.snippets = Entries.parseSnippets(JSON.stringify(data.snippets))
      if (root.folders.indexOf(root.shownFolder) < 0) root.shownFolder = ""
      root.temporary = data.temporary
      root.rebuild()
      if (root.editNewest) {
        root.editNewest = false
        root.open("{}")
        root.editRow(root.rows.find(function(row) { return !row.pinned }) || root.activeRow)
      }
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
    command: ["python3", "-B", root.script, "ocr"]
    onExited: root.refresh(false)
  }

  Process {
    id: settingsProc
    running: true
    command: ["python3", "-B", root.script, "settings"]
    stdout: StdioCollector { onStreamFinished: {
      try { root.settings = JSON.parse(text) } catch (e) {}
      root.settingsReady = true
      root.refresh(true)
    } }
  }

  Process {
    id: filesProc
    command: ["python3", "-B", root.script, "files"]
    stdout: StdioCollector {
      onStreamFinished: {
        if (!root.opened) return
        try { root.files = JSON.parse(text) } catch (e) { root.files = [] }
        root.rebuild()
      }
    }
  }

  Process {
    id: devicesProc
    command: ["python3", "-B", root.script, "localsend-devices"]
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.devices = JSON.parse(text) } catch (e) { root.devices = [] }
        root.deviceIndex = Math.max(0, Math.min(root.deviceIndex, root.devices.length - 1))
      }
    }
  }

  Process {
    id: pickProc
    // パネルが消えてから、画面を止めて色を選ぶ。
    command: ["sh", "-c", "sleep 0.25; exec hyprpicker --autocopy --lowercase-hex --no-fancy"]
    stdout: StdioCollector {
      onStreamFinished: {
        var found = /#[0-9a-f]{6}/i.exec(text)
        if (found) root.openColor(found[0])
      }
    }
  }

  // 同じ内容が短い間に 2 回コピーされたら、編集を開く。
  Process {
    id: copyWatch
    property string last: ""
    property double lastAt: 0
    running: root.settings.doubleCopy && !root.settings.record
    command: ["setpriv", "--pdeathsig", "TERM", "wl-paste", "--watch", "sh", "-c",
      "[ \"$CLIPBOARD_STATE\" = data ] && head -c 8000000 | sha256sum"]
    stdout: SplitParser {
      onRead: function(line) {
        var now = Date.now(), gap = now - copyWatch.lastAt
        var same = line === copyWatch.last && gap > 80 && gap < 600
        copyWatch.last = same ? "" : line
        copyWatch.lastAt = now
        if (same && !root.opened) editDelay.restart()
      }
    }
  }

  // 標準の履歴に書き込まれるのを待ってから開く。
  Timer {
    id: editDelay
    interval: 300
    onTriggered: {
      root.open("{}")
      root.editRow(root.activeRow)
    }
  }

  // 選んだまま少し止まった URL だけを調べる。
  Timer {
    id: urlDelay
    interval: 500
    running: root.opened && root.settings.urlInfo && !!root.activeRow && root.activeRow.kind === "url" && !root.urlInfos[root.activeRow.text.trim()]
    onTriggered: urlHelper.submit("url-info", { url: root.activeRow.text.trim() })
  }

  Helper {
    id: urlHelper
    script: root.script
    onFinished: function(action, ok, result) {
      if (!ok || !result) return
      var next = Object.assign({}, root.urlInfos)
      next[result.url] = result
      root.urlInfos = next
    }
  }

  Helper {
    id: storeHelper
    script: root.script
    onFinished: function(action, ok, result) {
      if (result && result.folders) {
        root.settings = result
        if (!result.urlInfo) root.urlInfos = ({})
        if (root.tab === "files") filesProc.running = true
      }
      root.refresh(action.startsWith("record-"))
      if (!ok) root.notify(tr.t(action === "toggle-pin" ? "pinFailed" : action.startsWith("record-") ? "recordFailed" : "failed"))
    }
  }

  Helper {
    id: pasteHelper
    script: root.script
    onFinished: function(action, ok) { if (!ok) root.notify(tr.t("pasteFailed")) }
  }

  // 相手が受け取るまで終わらないので、貼り付けとは別に動かす。
  Helper {
    id: localsendHelper
    property var targets: []
    script: root.script
    onFinished: function(action, ok) {
      var alias = targets.shift()
      root.notify(tr.t(ok ? "localsendSent" : "localsendFailed").arg(alias))
    }
  }

  PointerMoveGate { id: pointerGate; referenceItem: card }

  component Icon: Action {
    property string label
    bordered: false
    tooltipText: label
    iconSize: Style.font.title
    horizontalPadding: Style.space(8)
    focusable: false
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "omapeta"
    // ドラッグ中はパネルを隠し、下のアプリに落とせるようにする。
    shownKeyboardFocus: root.dragging ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    mask: root.dragging ? nothing : null
    Region { id: nothing }

    Shortcut { sequences: ["Ctrl+Return", "Ctrl+Enter"]; enabled: root.opened && root.pane !== ""; onActivated: root.submitPane() }
    Shortcut { sequence: "Escape"; enabled: root.opened && root.pane !== ""; onActivated: root.closePane() }

    Rectangle { anchors.fill: parent; color: Commons.Color.menu.scrim; visible: !root.dragging }
    MouseArea { anchors.fill: parent; onClicked: root.close() }

    BorderSurface {
      id: card
      opacity: root.dragging ? 0 : 1
      width: Math.min(Style.space(root.expanded ? 1400 : 960), panel.width - Style.gapsOut * 2)
      height: Math.min(Style.space(root.expanded ? 1000 : 640) + titleBar.height, panel.height - Style.gapsOut * 2)
      // 大きさが変わっても、画面の外にはみ出さないようにする。
      readonly property real rangeX: Math.max(0, (panel.width - width) / 2)
      readonly property real rangeY: Math.max(0, (panel.height - height) / 2)
      anchors.centerIn: parent
      anchors.horizontalCenterOffset: Math.round(Math.max(-rangeX, Math.min(rangeX, root.moveX)))
      anchors.verticalCenterOffset: Math.round(Math.max(-rangeY, Math.min(rangeY, root.moveY)))
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))
      padding: root.margin

      MouseArea { anchors.fill: parent; onClicked: if (!root.pane) search.forceActiveFocus() }

      // タイトルバー。掴んでウィンドウを動かす。ダブルクリックで中央に戻す。
      Rectangle {
        id: titleBar
        readonly property int edge: Math.max(1, Style.space(2))
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: edge }
        height: Style.space(36)
        topLeftRadius: card.radius
        topRightRadius: card.radius
        color: Util.alpha(Commons.Color.menu.text, 0.1)

        MouseArea {
          anchors.fill: parent
          cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
          property point origin
          property point start
          onPressed: function(mouse) {
            origin = mapToItem(null, mouse.x, mouse.y)
            // はみ出した分を覚えたままだと、戻すときに動き出さない。
            start = Qt.point(card.anchors.horizontalCenterOffset, card.anchors.verticalCenterOffset)
          }
          onPositionChanged: function(mouse) {
            var now = mapToItem(null, mouse.x, mouse.y)
            root.moveX = start.x + now.x - origin.x
            root.moveY = start.y + now.y - origin.y
          }
          onDoubleClicked: { root.moveX = 0; root.moveY = 0 }
        }

        PlainText {
          anchors.centerIn: parent
          text: "Omapeta"
          font.bold: true
          opacity: 0.8
        }

        Rectangle {
          anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
          width: Style.space(46)
          topRightRadius: card.radius
          color: closeArea.containsMouse ? Commons.Color.urgent : "transparent"
          PlainText {
            anchors.centerIn: parent
            text: "\u{F0156}"
            font.pixelSize: Style.font.title
            color: closeArea.containsMouse ? Commons.Color.menu.background : Commons.Color.menu.text
          }
          MouseArea { id: closeArea; anchors.fill: parent; hoverEnabled: true; onClicked: root.close() }
        }
      }

      Item {
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset + titleBar.height
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset

        Item {
          id: header
          width: parent.width
          height: Math.max(Style.space(34), Style.font.title + Style.spacing.controlPaddingY * 2)

          PlainText {
            anchors.fill: search
            verticalAlignment: Text.AlignVCenter
            visible: !search.text && !search.preeditText
            text: tr.t(root.tab === "snippets" ? "searchSnippets" : root.tab === "files" ? "searchFiles" : "search")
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
            onTextChanged: root.restart()
          }

          PlainText {
            id: markCount
            anchors.right: icons.left
            anchors.rightMargin: Style.spacing.sm
            anchors.verticalCenter: parent.verticalCenter
            text: root.marks.length ? tr.tn("marked", root.marks.length).arg(Commons.I18n.formatNumber(root.marks.length)) : ""
            color: root.selectedText
            font.pixelSize: Style.font.body
          }

          Row {
            id: icons
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            Icon { iconText: "\u{F05F9}"; label: tr.t(root.temporary ? "temporaryOff" : "temporaryOn"); selected: root.temporary; onClicked: root.setTemporary(!root.temporary) }
            Icon { iconText: "\u{F113D}"; label: tr.t("captureText"); onClicked: root.captureText() }
            Icon { iconText: "\u{F020A}"; label: tr.t("pickColor"); onClicked: root.pickColor() }
            Icon { iconText: "\u{F0493}"; label: tr.t("settings"); selected: root.pane === "settings"; onClicked: root.pane === "settings" ? root.closePane() : root.showPane("settings") }
          }
        }

        Row {
          id: tabs
          anchors { top: header.bottom; topMargin: Style.spacing.sm; left: parent.left }
          spacing: Style.space(4)
          Action { text: tr.t("tabHistory"); focusable: false; bordered: false; selected: root.tab === "history"; onClicked: root.setTab("history") }
          Action { text: tr.t("tabSnippets"); focusable: false; bordered: false; selected: root.tab === "snippets"; onClicked: root.setTab("snippets") }
          Action { text: tr.t("tabFiles"); focusable: false; bordered: false; selected: root.tab === "files"; onClicked: root.setTab("files") }
          Action { visible: root.tab === "snippets"; text: tr.t("newSnippet"); focusable: false; onClicked: root.newSnippet() }
          Icon {
            visible: root.tab === "history"
            iconText: "\u{F0236}"
            label: tr.t("filter")
            selected: root.filterOpen
            onClicked: {
              if (root.filterOpen) { root.clearFilter(); root.restart() }
              else root.filterOpen = true
              search.forceActiveFocus()
            }
          }
        }

        Row {
          id: filters
          visible: root.filterOpen
          anchors { top: tabs.bottom; topMargin: visible ? Style.spacing.sm : 0; left: parent.left; right: parent.right }
          height: visible ? implicitHeight : 0
          spacing: Style.space(4)
          Repeater {
            model: ["", "text", "url", "color", "image", "file"]
            delegate: Action {
              required property string modelData
              focusable: false
              text: tr.t({ "": "filterAll", text: "filterText", url: "filterUrl", color: "filterColor", image: "filterImage", file: "filterFile" }[modelData])
              selected: root.filterKind === modelData
              onClicked: { root.filterKind = modelData; root.restart(); search.forceActiveFocus() }
            }
          }
          PanelSlider {
            width: Style.space(150)
            anchors.verticalCenter: parent.verticalCenter
            // 短い側を細かく選べるよう、値は 2 乗で増やす。
            maximum: 45
            integer: true
            step: 1
            value: Math.sqrt(root.filterLength)
            trackColor: Util.alpha(root.foreground, 0.25)
            fillColor: root.foreground
            knobColor: root.foreground
            onMoved: function(next) { root.filterLength = next * next; root.restart() }
          }
          Action {
            focusable: false
            text: root.filterLength === 0 ? tr.t("lengthAny") : tr.t(root.filterAtMost ? "lengthMax" : "lengthMin").arg(Commons.I18n.formatNumber(root.filterLength))
            onClicked: { root.filterAtMost = !root.filterAtMost; root.restart(); search.forceActiveFocus() }
          }
        }

        Flow {
          id: folderBar
          visible: root.tab === "snippets" && root.folders.length > 0
          anchors { top: filters.bottom; topMargin: visible ? Style.spacing.sm : 0; left: parent.left; right: parent.right }
          height: visible ? implicitHeight : 0
          spacing: Style.space(4)
          Repeater {
            model: [""].concat(root.folders)
            delegate: Action {
              required property string modelData
              focusable: false
              text: modelData || tr.t("filterAll")
              // 検索中は全部のフォルダから探すので、「すべて」を選んだ形にする。
              selected: (search.text ? "" : root.shownFolder) === modelData
              onClicked: { search.text = ""; root.showFolder(modelData); search.forceActiveFocus() }
            }
          }
        }

        ListView {
          id: list
          anchors.top: folderBar.bottom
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

          delegate: Column {
            id: item
            required property int index
            required property var modelData
            readonly property bool headed: typeof modelData.heading === "string"
            width: ListView.view.width

            PlainText {
              visible: item.headed
              width: parent.width
              leftPadding: Style.space(12)
              topPadding: item.index > 0 ? Style.space(10) : 0
              bottomPadding: Style.space(4)
              text: item.headed ? "\u{F024B}  " + (item.modelData.heading || tr.t("noFolder")) : ""
              font.pixelSize: Style.font.caption
              font.bold: true
              opacity: 0.6
            }

            HistoryRow {
              id: row
              index: item.index
              modelData: item.modelData
              width: parent.width
              // 定型文は名前で選ぶので、たくさん見えるように詰める。
              height: root.expanded ? Style.space(130)
                : modelData.snippet ? Math.max(Style.space(36), Style.font.title + Style.spacing.rowPaddingX * 2) : root.rowHeight
              strings: tr
              pointer: pointerGate
              expanded: root.expanded
              showsOcr: !root.needsJapanese
              current: index === root.selectedIndex
              mark: root.markNumber(modelData.key)
              info: modelData.kind === "url" ? root.urlInfos[modelData.text.trim()] || null : null
              onHovered: if (!root.pane) root.selectedIndex = index
              onClicked: function(mouse) {
                root.selectedIndex = index
                if (root.pane) root.closePane()
                else if (mouse.modifiers & Qt.ControlModifier) root.toggleMark(modelData)
                else root.send("paste", modelData)
              }
              onPinToggled: root.togglePin(modelData)
              onDragStarted: root.dragging = true
              onDragEnded: root.close()
            }
          }
        }

        Rectangle {
          id: divider
          visible: root.rows.length > 0 || root.pane !== ""
          anchors.left: list.right
          anchors.leftMargin: root.margin / 2
          anchors.top: list.top
          anchors.bottom: list.bottom
          width: Style.normalBorderWidth
          color: Util.alpha(Commons.Color.menu.border, 0.28)
        }

        Item {
          id: side
          anchors.left: divider.right
          anchors.leftMargin: root.margin
          anchors.right: parent.right
          anchors.top: list.top
          anchors.bottom: list.bottom

          SizedImage {
            id: bigImage
            visible: !root.pane && !!root.activeRow && root.activeRow.imagePath.length > 0
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: actions.top; bottomMargin: Style.spacing.md }
            url: visible ? Util.fileUrl(root.activeRow.imagePath) : ""
            verticalAlignment: Image.AlignTop
          }

          Column {
            id: about
            readonly property var info: root.activeRow && root.activeRow.kind === "url" ? root.urlInfos[root.activeRow.text.trim()] || null : null
            visible: !root.pane && info !== null && (info.title !== "" || info.description !== "")
            width: parent.width
            height: visible ? implicitHeight : 0
            spacing: Style.space(6)
            bottomPadding: Style.spacing.md
            Row {
              width: parent.width
              spacing: Style.space(8)
              Image {
                id: siteIcon
                visible: status === Image.Ready
                width: visible ? Style.space(20) : 0
                height: Style.space(20)
                sourceSize { width: 64; height: 64 }
                fillMode: Image.PreserveAspectFit
                source: about.info && about.info.icon ? about.info.icon : ""
              }
              PlainText { width: parent.width - siteIcon.width - parent.spacing; text: about.info ? about.info.title : ""; font.pixelSize: Style.font.title; font.bold: true; wrapMode: Text.Wrap; maximumLineCount: 3 }
            }
            PlainText { width: parent.width; text: about.info ? about.info.description : ""; wrapMode: Text.Wrap; maximumLineCount: 5; opacity: 0.8 }
          }

          Flow {
            id: actions
            visible: !root.pane && !!root.activeRow
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            spacing: Style.spacing.sm
            Action { focusable: false; visible: !!root.activeRow && (root.activeRow.kind !== "file" || root.activeRow.imagePath !== ""); text: tr.t("edit"); onClicked: root.editRow(root.activeRow) }
            Action { focusable: false; visible: root.tab === "history" && !!root.activeRow && root.activeRow.kind !== "file"; text: tr.t("addSnippet"); onClicked: root.addSnippet(root.activeRow) }
            Action { focusable: false; visible: !!root.activeRow && root.activeRow.kind === "url"; text: tr.t("openUrl"); onClicked: root.openUrl(root.activeRow) }
            Action { focusable: false; visible: !!root.settings.localsend; text: tr.t("localsendButton"); onClicked: root.openSend() }
          }

          Column {
            visible: root.pane === "localsend"
            width: parent.width
            spacing: Style.spacing.sm

            PlainText {
              width: parent.width
              opacity: 0.65
              text: tr.t("localsendOutbox")
              font.pixelSize: Style.font.caption
            }
            PlainText {
              width: parent.width
              bottomPadding: Style.spacing.md
              wrapMode: Text.WrapAnywhere
              maximumLineCount: 4
              text: root.outbox.map(function(entry) {
                // コピーしたファイルは、エンコードされた URL ではなく名前で出す。
                var files = Entries.filePaths(entry)
                return entry.type === "image" ? tr.t("image") : entry.type === "file" ? Entries.baseName(entry.path)
                  : files.length ? files.map(Entries.baseName).join("\n") : entry.text.slice(0, 300).trim()
              }).join("\n")
            }
            PlainText {
              width: parent.width
              text: tr.t("localsendDevices")
              color: root.selectedText
              font.pixelSize: Style.font.title
              font.bold: true
            }
            PlainText {
              width: parent.width
              visible: root.devices.length === 0 || devicesProc.running
              wrapMode: Text.Wrap
              opacity: 0.7
              text: tr.t(devicesProc.running ? "localsendSearching" : "emptyDevices")
            }
            Repeater {
              model: root.devices
              delegate: Action {
                required property var modelData
                required property int index
                width: parent.width
                focusable: false
                selected: index === root.deviceIndex
                text: modelData.alias + (modelData.model ? "（" + modelData.model + "）" : "")
                onClicked: root.sendToDevice(modelData)
              }
            }
          }

          EditPane { id: editPane; anchors.fill: parent; visible: root.pane === "edit"; strings: tr; onSend: function(action, entry) { root.sendEntry(action, entry) } }
          FillPane { id: fillPane; anchors.fill: parent; visible: root.pane === "fill"; strings: tr; onSend: function(action, entry) { root.sendEntry(action, entry) } }
          ColorPane { id: colorPane; anchors.fill: parent; visible: root.pane === "color"; strings: tr; onSend: function(action, entry) { root.sendEntry(action, entry) } }
          ImagePane {
            id: imagePane
            anchors.fill: parent
            visible: root.pane === "image"
            strings: tr
            script: root.script
            onSend: function(action, entry) { root.sendEntry(action, entry) }
            onSaved: function(path) { root.notify(tr.t("savedTo").arg(path)) }
            onSaveFailed: root.notify(tr.t("failed"))
            onAnnotate: function(path) { root.annotate(path) }
          }
          SnippetPane {
            id: snippetPane
            anchors.fill: parent
            visible: root.pane === "snippet"
            strings: tr
            onSave: function(snippet) { root.saveSnippet(snippet) }
            onRemove: function(snippet) { storeHelper.submit("snippet-delete", snippet); root.setTab("snippets") }
          }
          SettingsPane {
            id: settingsPane
            anchors.fill: parent
            visible: root.pane === "settings"
            strings: tr
            settings: root.settings
            script: root.script
            switching: storeHelper.running && storeHelper.action.startsWith("record-")
            onRecord: function(on) { storeHelper.submit(on ? "record-on" : "record-off", null) }
            onSave: function(settings) { storeHelper.submit("settings-save", settings) }
          }

          Flickable {
            id: preview
            visible: !root.pane && !!root.activeRow && !bigImage.visible
            anchors { left: parent.left; right: parent.right; top: about.bottom; bottom: actions.top; bottomMargin: Style.spacing.md }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: previewText.implicitHeight

            WheelHandler {
              acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
              target: null
              onWheel: function(event) { Util.wheelScroll(preview, event, Style.font.title * 4) }
            }

            PlainText {
              id: previewText
              width: preview.width
              text: root.activeRow ? root.activeRow.text : ""
              wrapMode: Text.WrapAnywhere
              elide: Text.ElideNone
              onTextChanged: preview.contentY = 0
            }
          }
        }

        PlainText {
          anchors.centerIn: parent
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          visible: root.rows.length === 0 && !root.pane
          opacity: 0.7
          text: search.text ? tr.t("noMatches").arg(search.text)
            : tr.t(root.tab === "snippets" ? "emptySnippets" : root.tab === "files" ? "emptyFiles" : root.locked ? "locked" : root.filterKind || root.filterLength ? "noFiltered" : root.temporary ? "emptyTemporary" : "empty")
        }

        PlainText {
          id: hints
          anchors.bottom: parent.bottom
          width: parent.width
          text: tr.t(root.clearing ? "clearConfirm" : root.temporary && !root.pane && root.tab === "history" ? "hintsTemporary" : root.pane === "localsend" ? "hintsLocalsend" : root.pane ? "hintsPane" : root.filterOpen && !search.text ? "filterKeys"
            : root.tab === "snippets" ? (root.managing ? "hintsManage" : "hintsSnippets") : root.tab === "files" ? "hintsFiles" : root.needsJapanese && root.activeRow && root.activeRow.kind === "image" ? "hintsNoJapanese" : "hints")
          font.pixelSize: Style.font.caption
          opacity: 0.55
        }
      }
    }
  }
}
