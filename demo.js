// 日本語と英語のページで共通の動作。文言は <html lang> で選ぶ
const texts = {
  ja: {
    items: ["明日の打ち合わせは 15 時からでお願いします。", "いつもお世話になっております。", "東京都千代田区丸の内 1-9-1"],
    paste: label => label + " を貼り付け", image: "画像：", pin: label => label + " をピン留め",
    none: "一致する履歴はありません", hint: "履歴を選ぶと、ここに貼り付きます。",
    copy: "コピー", copied: "コピーしました", failed: "失敗しました",
  },
  en: {
    items: ["Can we meet at 3 pm tomorrow?", "Thanks for getting in touch.", "1 Example Street, Springfield"],
    paste: label => "Paste " + label, image: "image: ", pin: label => "Pin " + label,
    none: "Nothing matches", hint: "Choose something and it sticks here.",
    copy: "Copy", copied: "Copied", failed: "Couldn't copy",
  },
}
const t = texts[document.documentElement.lang]
const items = [
  { id: 1, text: t.items[0] },
  { id: 2, image: true, text: "Invoice number 48213\nTotal due Friday" },
  { id: 3, text: "https://github.com/koeda-ta/omapeta" },
  { id: 4, text: t.items[1], pinned: true },
  { id: 5, text: t.items[2] },
  { id: 6, text: "omarchy theme list" },
]
const $ = id => document.getElementById(id)
const fold = s => s.normalize("NFKC").toLowerCase()
let current = 1, anchor = null, marks = []

function shown() {
  const terms = fold($("q").value).split(/\s+/).filter(Boolean)
  return [...items.filter(i => i.pinned), ...items.filter(i => !i.pinned)]
    .filter(i => terms.every(term => fold(i.text).includes(term)))
}
function el(tag, cls, text) {
  const e = document.createElement(tag)
  if (cls) e.className = cls
  if (text !== undefined) e.textContent = text
  return e
}
function draw() {
  const list = shown()
  current = Math.max(0, Math.min(current, list.length - 1))
  $("rows").replaceChildren(...list.map((item, n) => {
    const li = el("li", "row" + (n === current ? " current" : ""))
    const label = item.text.replace(/\s+/g, " ")
    const paste = el("button", "item")
    paste.type = "button"
    paste.setAttribute("aria-label", t.paste((item.image ? t.image : "") + label))
    if (item.image) paste.append(el("span", "thumb", item.text))
    paste.append(el("span", "label", label))
    const mark = marks.indexOf(item.id)
    if (mark >= 0) paste.append(el("span", "badge", mark + 1))
    paste.onclick = () => { stick([item]) }
    const pin = el("button", "pin")
    pin.type = "button"
    pin.setAttribute("aria-pressed", !!item.pinned)
    pin.setAttribute("aria-label", t.pin(label))
    pin.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M16 12V4h1V2H7v2h1v8l-2 2v2h5v6h2v-6h5v-2z"/></svg>'
    pin.onclick = () => {
      item.pinned = !item.pinned
      draw()
      const at = shown().indexOf(item)
      $("rows").children[at].querySelector(".pin").focus()
    }
    li.append(paste, pin)
    return li
  }))
  if (!list.length) $("rows").append(el("li", "none", t.none))
}
function emptyDesk() {
  $("bits").replaceChildren(el("p", "hint", t.hint))
  $("clear").hidden = true
}
function stick(chosen) {
  if (!chosen.length) return
  if ($("clear").hidden) $("bits").replaceChildren()
  const groups = []
  for (const item of chosen) {
    const last = groups.at(-1)
    if (!item.image && last && !last.image) last.text += "\n" + item.text
    else groups.push({ image: item.image, text: item.text })
  }
  for (const g of groups) $("bits").append(el("div", "bit new" + (g.image ? " pic" : ""), g.text))
  while ($("bits").children.length > 4) $("bits").firstChild.remove()
  $("clear").hidden = false
  marks = []; anchor = null
  draw()
}
$("q").oninput = () => { current = 0; marks = []; anchor = null; draw() }
$("q").onkeydown = e => {
  if (e.isComposing) return
  const list = shown()
  if (e.key === "ArrowDown" || e.key === "ArrowUp") {
    e.preventDefault()
    if (!list.length) return
    const step = e.key === "ArrowDown" ? 1 : -1
    if (e.shiftKey) {
      anchor ??= current
      current = Math.max(0, Math.min(current + step, list.length - 1))
      marks = list.slice(Math.min(anchor, current), Math.max(anchor, current) + 1).map(i => i.id)
    } else {
      anchor = null
      current = (current + step + list.length) % list.length
    }
    draw()
  } else if (e.key === "Enter") {
    e.preventDefault()
    stick(marks.length ? marks.map(id => items.find(i => i.id === id)) : list.slice(current, current + 1))
  } else if (e.key === "Escape") {
    if (marks.length) marks = []
    else $("q").value = ""
    anchor = null
    draw()
  }
}
$("clear").onclick = () => { emptyDesk(); $("q").focus() }
for (const b of document.querySelectorAll(".cmd button")) b.onclick = async () => {
  try { await navigator.clipboard.writeText(b.previousElementSibling.textContent); b.textContent = t.copied }
  catch { b.textContent = t.failed }
  setTimeout(() => { b.textContent = t.copy }, 1600)
}
emptyDesk()
draw()
