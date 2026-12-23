# Omapeta

![Omapeta の画面](preview.png)

Omarchy 用のクリップボード履歴パネルです。コピーした文章や画像を探して、ペタッと貼れます。

- **画像内の文字も検索**: スクリーンショットに写った文字で探せます
- **ピン留め**: よく使うものを先頭に固定します。履歴から押し出されても残ります
- **まとめて貼り付け**: 選んだ順に貼ります。文章は改行でつなぎ、画像は 1 枚ずつ貼ります
- **絞り込み**: 文章・URL・色・画像・ファイルの種類と、文字数で絞れます
- **定型文**: 文章や画像をフォルダ名を付けて登録できます。`{{宛名}}` と書いた所は、貼る前に入力できます
- **最近のファイル**: 登録したフォルダの新しいファイルを貼れます
- **文章を直して貼る**: 元の履歴は変わりません
- **画像を変えて貼る**: 大きさと形式（PNG・JPEG・WebP・AVIF）を変えられます。描き込みは omasnap で開きます
- **色を直して貼る**: HEX・RGB・HSL・OKLCH で貼れます。画面の色も拾えます
- **画面の文字を読み取る**: 選んだ範囲の文字をコピーします
- **ドラッグして渡す**: 項目をほかのアプリへドラッグできます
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
| `Super + E`（`Ctrl + E` も可） | 編集（文章・色・画像・定型文） |
| `Super + R`（`Ctrl + R` も可） | URL をブラウザで開く |
| `Ctrl + S` | 定型文に登録 |
| `Ctrl + N` | 定型文を新しく作る |
| `Ctrl + T` | 絞り込み。続けて `T` 文章、`U` URL、`C` 色、`I` 画像、`F` ファイル、`A` すべて |
| `Ctrl + 1` `2` `3` | 履歴・定型文・ファイルの切り替え |
| `Space`（検索欄が空のとき） | 拡大表示 |
| `Ctrl + Enter`（編集中） | 決定 |
| `Esc` | 編集をやめる → 選択解除 → 検索を消す → 閉じる |

右上のボタンで、画面の文字の読み取り、色の取得、設定ができます。キーを割り当てるなら、次の行を使います。キーは空いているものに変えてください。

```lua
o.bind("SUPER + ALT + O", "画面の文字を読み取る", { ipc = "koeda.omapeta.captureText" })
o.bind("SUPER + ALT + C", "画面の色を取る", { ipc = "koeda.omapeta.pickColor" })
```

設定では、ファイルを探すフォルダと、次の 2 つを変えられます。どちらも最初はオフです。

- **URL のタイトルと説明を表示**: 選んだ URL のページに接続します
- **2 回コピーで編集を開く**: 同じ内容を続けて 2 回コピーすると、編集画面が開きます

文章と画像を混ぜて `Shift + Enter` でコピーした場合、クリップボードに残るのは最後のまとまりだけです。

## 更新と削除

更新した後は、新しいコードを読み込むために shell を再起動します。

```bash
omarchy plugin update koeda.omapeta && omarchy restart shell
```

削除するときは、`bindings.lua` に加えた行も消します。ピン留めや定型文は `~/.local/state/omapeta/` に残るので、不要なら手で消してください。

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
- ピン留めした内容、定型文、設定、画像から読み取った文字、取得した URL の情報を `~/.local/state/omapeta/` に保存します。自分だけが読める権限ですが、**暗号化はしていません**
- 履歴から消えた画像の読み取り結果は、自動で消えます。ピン留めと定型文は、外すか消すまで残ります
- 最初の設定では、外部への通信はしません。「URL のタイトルと説明を表示」をオンにしたときだけ、選んだ URL に接続します

履歴の項目を消すには、標準のパネル（`Super + Ctrl + V`）を使います。

## 制限

標準クリップボードの保存形式に依存するため、Omarchy の更新で動かなくなる可能性があります。Omarchy 4.6.1 で確認しています。

まだ初期の版です。日本語入力の変換、日本語の画像内検索、複数の画像を続けて貼る動作は、十分に試せていません。

次の機能はまだありません: 履歴の暗号化、記録しないアプリの指定、一時的な履歴。

## テスト

```bash
node --test tests/entries.test.js
```

```bash
python3 tests/test_omapeta.py
```

## English

Clipboard history panel for Omarchy: search (including text inside images, via Tesseract), filters, pins, multi-paste, snippets with `{{placeholders}}`, recent files, drag and drop, and editing of text, colors and images before pasting. The interface follows your Omarchy language (English and Japanese).

Install with the command under 導入, add the key binding shown there, then:

- `Super + Shift + V`: open. Keep holding `Super + Shift`, tap `V` to move, and release to paste
- `Shift + ↑ ↓` or `Tab`: select several, `Enter`: paste, `Shift + Enter`: copy only
- `Super + E`: edit, `Super + P`: pin, `Ctrl + S`: save as snippet, `Ctrl + T`: filter, `Esc`: back or close

It reads the history kept by Omarchy's own clipboard. Pins, snippets and recognized text are stored unencrypted, readable only by you, in `~/.local/state/omapeta/`. Nothing is sent over the network unless you turn on page titles for URLs in settings. History encryption, app exclusions and temporary history are not available yet.

## ライセンス

MIT
