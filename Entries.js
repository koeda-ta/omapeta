// 履歴・ピン・OCR 結果から表示用の行を作る、副作用のない関数群。

// 巨大なコピーで shell 全体が固まらないよう、検索と表示は先頭だけを使う。
// 貼り付けには元の entry を使うので、内容は欠けない。
var TEXT_LIMIT = 8192

function baseName(path) {
  return String(path || "").split("/").pop()
}

function normalize(value) {
  if (!value || typeof value !== "object") return null
  if (value.type === "text") {
    var text = String(value.text || "")
    return text.trim() ? { type: "text", text: text } : null
  }
  if (value.type === "image") {
    var path = String(value.path || "")
    if (path.charAt(0) !== "/") return null
    return {
      type: "image",
      path: path,
      mime: String(value.mime || "image/png"),
      capturedAt: String(value.capturedAt || "")
    }
  }
  return null
}

function parseList(raw) {
  try {
    var parsed = JSON.parse(String(raw || "[]"))
    return Array.isArray(parsed) ? parsed.map(normalize).filter(Boolean) : []
  } catch (e) {
    return []
  }
}

function parseOcr(raw) {
  try {
    var parsed = JSON.parse(String(raw || "{}"))
    return parsed && parsed.texts && typeof parsed.texts === "object" ? parsed.texts : {}
  } catch (e) {
    return {}
  }
}

// 画像のファイル名は内容のハッシュなので、ピン用の複製も同じ key になる。
function key(entry) {
  return entry.type === "image" ? "image:" + baseName(entry.path) : "text:" + entry.text
}

function filePaths(entry) {
  if (entry.type !== "text" || entry.text.indexOf("file://") !== 0) return []
  return entry.text.slice(0, TEXT_LIMIT).split(/\r?\n/).filter(function(line) {
    return line.indexOf("file:///") === 0
  }).map(function(line) {
    var path = line.trim().substring(7)
    try { return decodeURIComponent(path) } catch (e) { return path }
  })
}

// 全角・半角と大文字・小文字の違いを無視する。
function fold(text) {
  return String(text || "").normalize("NFKC").toLowerCase()
}

// OCR は日本語の文字間に空白を入れるため、空白を除いて比べる。
function squash(text) {
  return fold(text).replace(/\s+/g, "")
}

function matches(entry, ocrText, terms) {
  var plain = entry.type === "image" ? "" : fold(entry.text.slice(0, TEXT_LIMIT) + "\n" + filePaths(entry).join("\n"))
  var image = entry.type === "image" ? squash(ocrText) : ""
  return terms.every(function(term) {
    return plain.indexOf(term) >= 0 || image.indexOf(term) >= 0
  })
}

// ピンを先頭に、残りを新しい順に並べる。
function rows(history, pins, ocr, query, limit) {
  var terms = fold(query).split(/\s+/).filter(Boolean)
  var pinned = {}
  var out = []

  function push(entry, isPinned) {
    if (out.length >= limit) return
    var ocrText = entry.type === "image" ? String(ocr[baseName(entry.path)] || "") : ""
    if (!matches(entry, ocrText, terms)) return
    var paths = filePaths(entry)
    out.push({
      key: key(entry),
      entry: entry,
      pinned: isPinned,
      kind: entry.type === "image" ? "image" : paths.length ? "file" : "text",
      fileCount: paths.length,
      text: paths.length ? paths.join("\n") : entry.type === "text" ? entry.text.slice(0, TEXT_LIMIT) : "",
      ocrText: ocrText.replace(/\s+/g, " ").trim(),
      imagePath: entry.type === "image" ? entry.path
        : paths.length === 1 && /\.(png|jpe?g|webp|gif|bmp)$/i.test(paths[0]) ? paths[0] : ""
    })
  }

  pins.forEach(function(entry) {
    pinned[key(entry)] = true
    push(entry, true)
  })
  history.forEach(function(entry) {
    if (!pinned[key(entry)]) push(entry, false)
  })
  return out
}

// 起点から今の行までを、画面の上から順に選択へ加える。
function markRange(base, rows, anchor, current) {
  var range = rows.slice(Math.min(anchor, current), Math.max(anchor, current) + 1)
  return base.concat(range.filter(function(row) {
    return !base.some(function(mark) { return mark.key === row.key })
  }).map(function(row) { return { key: row.key, entry: row.entry } }))
}

if (typeof module !== "undefined")
  module.exports = { parseList: parseList, parseOcr: parseOcr, key: key, rows: rows, markRange: markRange, baseName: baseName }
