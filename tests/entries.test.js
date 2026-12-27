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

test("種類と文字数で絞り込む", () => {
  const all = [text("#ff8800"), text("https://example.com/a"), text("短い"), text("あ".repeat(50)), image("/h", "x.png")]
  const only = filter => keys(E.rows(all, [], {}, "", 100, filter)).map(k => k.slice(0, 12))
  assert.deepEqual(only({ kind: "color" }), ["text:#ff8800"])
  assert.equal(only({ kind: "url" }).length, 1)
  assert.deepEqual(only({ kind: "image" }), ["image:x.png"])
  assert.equal(only({ kind: "text", length: 10 }).length, 1)
  assert.deepEqual(only({ kind: "text", length: 10, atMost: true }), ["text:短い"])
})

test("穴埋めの名前を取り出し、値を入れる", () => {
  const body = "{{宛名}} 様\n{{ 日付 }} の件、{{宛名}} 様へ"
  assert.deepEqual(E.placeholders(body), ["宛名", "日付"])
  assert.equal(E.fill(body, { 宛名: "$& 山田", 日付: "1/2" }), "$& 山田 様\n1/2 の件、$& 山田 様へ")
})

test("定型文を名前とフォルダで探す", () => {
  const list = E.parseSnippets(JSON.stringify([
    { id: "1", folder: "仕事", name: "挨拶", type: "text", text: "お世話になっております" },
    { id: "2", folder: "", name: "住所", type: "text", text: "東京" }, { id: "3" }]))
  assert.equal(list.length, 2)
  assert.deepEqual(E.snippetRows(list, "仕事").map(r => r.title), ["挨拶"])
})

test("定型文をフォルダごとに並べ、見出しを付ける", () => {
  const item = (id, folder, name) => ({ id, folder, name, type: "text", text: name })
  const list = [item("1", "", "住所"), item("2", "返信", "了解"), item("3", "仕事", "挨拶"), item("4", "仕事", "締め")]
  const titles = rows => rows.map(r => r.title)
  assert.deepEqual(E.snippetFolders(list), ["仕事", "返信"].sort((a, b) => a.localeCompare(b)))
  const all = E.snippetRows(list, "", "")
  assert.equal(all[all.length - 1].title, "住所")
  assert.deepEqual(all.map(r => r.heading).filter(h => h !== null), [...E.snippetFolders(list), ""])
  assert.deepEqual(titles(E.snippetRows(list, "", "返信")), ["了解"])
  assert.equal(E.snippetRows(list, "", "返信")[0].heading, null)
  assert.deepEqual(titles(E.snippetRows(list, "挨拶", "返信")), ["挨拶"])
  assert.equal(E.snippetRows([item("1", "", "住所")], "", "")[0].heading, null)
})

test("色を読み取り、形式を変える", () => {
  const C = require("../Colors.js")
  const orange = C.parse("#ff8800")
  assert.equal(C.format(orange, "RGB"), "rgb(255 136 0)")
  assert.equal(C.format(orange, "HSL"), "hsl(32 100% 50%)")
  for (const kind of ["HEX", "RGB", "OKLCH"]) assert.equal(C.format(C.parse(C.format(orange, kind)), "HEX"), "#ff8800")
  assert.equal(C.format(C.parse("rgba(0, 0, 0, 0.5)"), "HEX"), "#00000080")
  assert.equal(C.parse("rgb(a b c)"), null)
  assert.equal(C.parse("#12345"), null)
})

test("読み取った日本語の字間を詰め、英単語の間は残す", () => {
  assert.equal(E.tidy("明 日 の 打 ち 合 わ せ\nInvoice number 48213"), "明日の打ち合わせ Invoice number 48213")
  assert.equal(E.tidy("④⑧②①③ と ①"), "48213 と ①")
})
