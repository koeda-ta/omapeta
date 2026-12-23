const test = require("node:test")
const assert = require("node:assert")
const E = require("../Entries.js")

const text = t => ({ type: "text", text: t })
const image = (dir, name) => ({ type: "image", path: `${dir}/${name}`, mime: "image/png", capturedAt: "" })
const keys = rows => rows.map(r => r.key)

test("ピンが先頭に来て、履歴側と重複しない", () => {
  const rows = E.rows([text("a"), text("b"), image("/h", "x.png")], [text("b"), image("/p", "x.png")], {}, "", 100)
  assert.deepEqual(keys(rows), ["text:b", "image:x.png", "text:a"])
  assert.equal(rows[1].entry.path, "/p/x.png")
})

test("空白区切りの語をすべて含むものだけ残る", () => {
  assert.deepEqual(keys(E.rows([text("foo bar"), text("foo")], [], {}, "BAR foo", 100)), ["text:foo bar"])
})

test("全角と半角を区別しない", () => {
  assert.equal(E.rows([text("ＡＢＣ１２３")], [], {}, "abc123", 100).length, 1)
})

test("OCR が日本語の文字間に入れた空白を無視して画像を探す", () => {
  const rows = E.rows([image("/h", "x.png"), image("/h", "y.png")], [], { "x.png": "請 求 書 の\n控え" }, "請求書", 100)
  assert.deepEqual(keys(rows), ["image:x.png"])
})

test("壊れた JSON や不正な項目を読み飛ばす", () => {
  assert.deepEqual(E.parseList("{"), [])
  assert.deepEqual(E.parseList('[null, 3, {"type":"image","path":"rel"}, {"type":"text","text":" "}]'), [])
  assert.deepEqual(E.parseOcr("[]"), {})
})

test("コピーしたファイルの名前で探せる", () => {
  const rows = E.rows([text("file:///tmp/%E8%A6%8B%E7%A9%8D.pdf")], [], {}, "見積", 100)
  assert.equal(rows[0].kind, "file")
})

test("長い項目は表示だけ切り、貼り付ける内容は残す", () => {
  const row = E.rows([text("x".repeat(20000))], [], {}, "", 100)[0]
  assert.equal(row.text.length, 8192)
  assert.equal(row.entry.text.length, 20000)
})

test("範囲選択は上から順に加わり、戻ると縮む", () => {
  const rows = E.rows(["a", "b", "c", "d"].map(text), [], {}, "", 100)
  const base = [{ key: "text:c", entry: text("c") }]
  assert.deepEqual(keys(E.markRange([], rows, 2, 0)), ["text:a", "text:b", "text:c"])
  assert.deepEqual(keys(E.markRange([], rows, 2, 1)), ["text:b", "text:c"])
  assert.deepEqual(keys(E.markRange(base, rows, 1, 3)), ["text:c", "text:b", "text:d"])
})
