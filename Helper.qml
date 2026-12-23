import QtQuick
import Quickshell.Io

// omapeta.py に JSON を stdin で渡して、頼まれた順に 1 つずつ動かす。
Process {
  id: root

  property string script: ""
  property var queue: []
  property string payload: ""

  signal finished(string action, bool ok)
  property string action: ""

  function submit(action, value) {
    queue = queue.concat([{ action: action, payload: JSON.stringify(value) }])
    next()
  }

  function next() {
    if (running || queue.length === 0) return
    var job = queue[0]
    queue = queue.slice(1)
    action = job.action
    payload = job.payload
    command = ["python3", script, job.action]
    stdinEnabled = true
    running = true
  }

  onStarted: {
    write(payload)
    payload = ""
    stdinEnabled = false
  }
  onExited: function(code) {
    finished(action, code === 0)
    Qt.callLater(next)
  }
}
