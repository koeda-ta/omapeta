# Omapeta

![Omapeta の画面](preview.png)

Omarchy 用のクリップボード履歴パネルです。コピーした文章や画像を探して、ペタッと貼れます。

- **画像内の文字も検索**: スクリーンショットに写った文字で探せます
- **ピン留め**: よく使うものを先頭に固定します。履歴から押し出されても残ります
- **まとめて貼り付け**: 選んだ順に貼ります。文章は改行でつなぎ、画像は 1 枚ずつ貼ります
- **日本語入力に対応**: 検索欄で変換しながら入力できます

## 導入

Omarchy のプラグインは制限なしで動きます。入れる前にコードを確かめてください。

```bash
omarchy plugin add https://github.com/koeda-ta/omapeta.git --enable
```

`~/.config/hypr/bindings.lua` に次の行を加えると、`Super + Shift + V` で開きます。

```lua
o.bind("SUPER + SHIFT + V", "Omapeta", { ipc = "koeda.omapeta.hold" })
```

## 使い方

片手で貼るには、`Super + Shift` を押したまま `V` を続けて押して選び、指を離します。1 回だけ押して離すと、貼り付けずに開いたままになります。

| キー | 動作 |
|---|---|
| 文字を入力 | 検索（空白区切りで絞り込み） |
| `↑` `↓` | 移動 |
| `Enter` | 貼り付け |
| `Shift + Enter` | コピーだけする |
| `Shift + ↑` `↓` | 続けて複数選択 |
| `Tab` / `Ctrl + クリック` | 1 件ずつ選択 |
| `Super + P`（`Ctrl + P` も可） | ピン留め・解除 |
| `Esc` | 選択解除 → 検索を消す → 閉じる |

文章と画像を混ぜて `Shift + Enter` でコピーした場合、クリップボードに残るのは最後のまとまりだけです。

## 更新と削除

更新した後は、新しいコードを読み込むために shell を再起動します。

```bash
omarchy plugin update koeda.omapeta && omarchy restart shell
```

削除するときは、`bindings.lua` に加えた行も消します。ピン留めした内容は `~/.local/state/omapeta/` に残るので、不要なら手で消してください。

```bash
omarchy plugin remove koeda.omapeta
```

## 画像内の文字検索

`tesseract` に入っている言語データをすべて使います。日本語を読むには次を入れます。

```bash
sudo pacman -S tesseract-data-jpn
```

使う言語を絞るには、環境変数 `OMARCHY_OCR_LANGS` に `jpn+eng` のように指定します。

## 保存する内容

- 履歴の記録は Omarchy 標準のクリップボードが行います。Omapeta はそれを読むだけです
- ピン留めした内容と、画像から読み取った文字を `~/.local/state/omapeta/` に保存します。自分だけが読める権限ですが、**暗号化はしていません**
- 履歴から消えた画像の読み取り結果は、自動で消えます。ピン留めした内容は、解除するまで残ります
- 外部への通信はしません

履歴の項目を消すには、標準のパネル（`Super + Ctrl + V`）を使います。

## 制限

標準クリップボードの保存形式に依存するため、Omarchy の更新で動かなくなる可能性があります。Omarchy 4.6.1 で確認しています。

まだ初期の版です。日本語入力の変換、日本語の画像内検索、複数の画像を続けて貼る動作は、十分に試せていません。

## テスト

```bash
node --test tests/entries.test.js
```

```bash
python3 tests/test_omapeta.py
```

## English

Clipboard history panel for Omarchy: search (including text inside images, via Tesseract), pins, and multi-paste. The interface follows your Omarchy language (English and Japanese).

Install with the command under 導入, add the key binding shown there, then:

- `Super + Shift + V`: open. Keep holding `Super + Shift`, tap `V` to move, and release to paste
- `Shift + ↑ ↓` or `Tab`: select several, `Enter`: paste, `Shift + Enter`: copy only
- `Super + P`: pin, `Esc`: close

It reads the history kept by Omarchy's own clipboard. Pins and recognized text are stored unencrypted, readable only by you, in `~/.local/state/omapeta/`. Nothing is sent over the network.

## ライセンス

MIT
