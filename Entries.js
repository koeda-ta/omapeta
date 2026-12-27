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

var COLOR = /^(#([0-9a-f]{3,4}|[0-9a-f]{6}|[0-9a-f]{8})|(rgb|hsl|oklch)a?\([^()]{5,50}\))$/i
var URL = /^https?:\/\/[^\s\/]+\S*$/i

function kindOf(entry, paths) {
  if (entry.type === "image") return "image"
  if (paths.length) return "file"
  var text = entry.text.length > 2048 ? "" : entry.text.trim()
  return COLOR.test(text) ? "color" : URL.test(text) ? "url" : "text"
}

// 空白と改行を除いた文字数。画像とファイルは文字数の条件では選ばない。
function passes(entry, kind, filter) {
  if (!filter) return true
  if (filter.kind && filter.kind !== kind) return false
  if (!filter.length) return true
  if (kind === "image" || kind === "file") return false
  var count = entry.text.replace(/\s+/g, "").length
  return filter.atMost ? count <= filter.length : count >= filter.length
}
// 一覧で読めるように、日本語の文字間の空白を詰め、①⑤ のように続く丸数字を戻す。
function tidy(text) {
  return String(text || "").replace(/\s+/g, " ").trim()
    .replace(/([\u3000-\u30ff\u3400-\u9fff\uff00-\uffef]) (?=[\u3000-\u30ff\u3400-\u9fff\uff00-\uffef])/g, "$1")
    .replace(/[\u2460-\u2473]{2,}/g, function(run) { return run.normalize("NFKC") })
}

// ピンを先頭に、残りを新しい順に並べる。
function rows(history, pins, ocr, query, limit, filter) {
  var terms = fold(query).split(/\s+/).filter(Boolean)
  var pinned = {}
  var out = []

  function push(entry, isPinned) {
    if (out.length >= limit) return
    var ocrText = entry.type === "image" ? String(ocr[baseName(entry.path)] || "") : ""
    if (!matches(entry, ocrText, terms)) return
    var paths = filePaths(entry)
    var kind = kindOf(entry, paths)
    if (!passes(entry, kind, filter)) return
    out.push({
      key: key(entry),
      entry: entry,
      pinned: isPinned,
      kind: kind,
      fileCount: paths.length,
      text: paths.length ? paths.join("\n") : entry.type === "text" ? entry.text.slice(0, TEXT_LIMIT) : "",
      ocrText: tidy(ocrText),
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

// 定型文のあるフォルダ名を、並べる順に返す。
function snippetFolders(snippets) {
  return snippets.map(function(snippet) { return snippet.folder })
    .filter(function(name, index, all) { return name && all.indexOf(name) === index })
    .sort(function(a, b) { return a.localeCompare(b) })
}

// フォルダごとに並べ、フォルダのないものは最後に置く。folder を指定しても、検索中は全部から探す。
// heading は、まとまりの最初の行にだけ入れる見出し（"" はフォルダなし）。
function snippetRows(snippets, query, folder) {
  var terms = fold(query).split(/\s+/).filter(Boolean)
  var shown = terms.length ? "" : folder || ""
  var headed = !shown && snippetFolders(snippets).length > 0
  return snippets.filter(function(snippet) {
    if (shown && snippet.folder !== shown) return false
    var text = fold([snippet.folder, snippet.name, snippet.text || ""].join("\n"))
    return terms.every(function(term) { return text.indexOf(term) >= 0 })
  }).sort(function(a, b) {
    return !a.folder - !b.folder || a.folder.localeCompare(b.folder) || a.name.localeCompare(b.name)
  }).map(function(snippet, index, sorted) {
    var image = snippet.type === "image"
    return {
      key: "snippet:" + snippet.id,
      entry: image ? { type: "image", path: snippet.path, mime: snippet.mime } : { type: "text", text: snippet.text },
      snippet: snippet, pinned: false, kind: image ? "image" : "text", fileCount: 0,
      title: snippet.name, folder: snippet.folder,
      heading: headed && (index === 0 || sorted[index - 1].folder !== snippet.folder) ? snippet.folder : null,
      text: image ? "" : snippet.text.slice(0, TEXT_LIMIT), ocrText: "", imagePath: image ? snippet.path : ""
    }
  })
}

function parseSnippets(raw) {
  try {
    var parsed = JSON.parse(String(raw || "[]"))
    return Array.isArray(parsed) ? parsed.filter(function(item) {
      return item && item.id && (item.type === "image" ? item.path : typeof item.text === "string")
    }).map(function(item) {
      return Object.assign({}, item, { name: String(item.name || ""), folder: String(item.folder || "") })
    }) : []
  } catch (e) {
    return []
  }
}

function fileRows(paths, query) {
  var terms = fold(query).split(/\s+/).filter(Boolean)
  return paths.filter(function(path) {
    return terms.every(function(term) { return fold(baseName(path)).indexOf(term) >= 0 })
  }).map(function(path) {
    return {
      key: "file:" + path, entry: { type: "file", path: path }, pinned: false, kind: "file", fileCount: 1,
      title: baseName(path), text: path, ocrText: "",
      imagePath: /\.(png|jpe?g|webp|gif|bmp)$/i.test(path) ? path : ""
    }
  })
}

// {{宛名}} のような穴の名前を、出てきた順に重複なく返す。
function placeholders(text) {
  var names = []
  String(text).replace(/\{\{([^{}\n]{1,40})\}\}/g, function(all, name) {
    var trimmed = name.trim()
    if (trimmed && names.indexOf(trimmed) < 0) names.push(trimmed)
    return all
  })
  return names
}

function fill(text, values) {
  return String(text).replace(/\{\{([^{}\n]{1,40})\}\}/g, function(all, name) {
    var value = values[name.trim()]
    return value === undefined ? all : value
  })
}

// 起点から今の行までを、画面の上から順に選択へ加える。
function markRange(base, rows, anchor, current) {
  var range = rows.slice(Math.min(anchor, current), Math.max(anchor, current) + 1)
  return base.concat(range.filter(function(row) {
    return !base.some(function(mark) { return mark.key === row.key })
  }).map(function(row) { return { key: row.key, entry: row.entry } }))
}

if (typeof module !== "undefined")
  module.exports = { parseList: parseList, parseOcr: parseOcr, key: key, rows: rows, markRange: markRange, baseName: baseName,
    snippetRows: snippetRows, snippetFolders: snippetFolders, parseSnippets: parseSnippets, fileRows: fileRows,
    placeholders: placeholders, fill: fill, tidy: tidy }
