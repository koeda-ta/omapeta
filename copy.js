// 導入手順のコピーボタン。文言は <html lang> で選ぶ
const [copied, failed] = { ja: ["コピーしました", "失敗しました"], en: ["Copied", "Couldn't copy"] }[document.documentElement.lang]
for (const b of document.querySelectorAll(".cmd button")) {
  const label = b.textContent
  b.onclick = async () => {
    try { await navigator.clipboard.writeText(b.previousElementSibling.textContent); b.textContent = copied }
    catch { b.textContent = failed }
    setTimeout(() => { b.textContent = label }, 1600)
  }
}
