# Omapeta

![履歴を移動して色を編集し、画像に写った番号で検索する様子](https://koeda-ta.github.io/omapeta/readme/history.gif)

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
- **暗号化・除外アプリ・一時的な履歴**: 設定で「Omapeta で記録する」をオンにすると使えます
- **日本語入力に対応**: 検索欄で変換しながら入力できます

<table>
<tr>
<td width="50%" valign="top"><b>画像内の文字も検索</b><br><img src="https://koeda-ta.github.io/omapeta/readme/search.gif" alt="写っている番号「48213」を入力し、請求書の画像を見つける様子"></td>
<td width="50%" valign="top"><b>定型文</b><br><img src="https://koeda-ta.github.io/omapeta/readme/fill.gif" alt="定型文の宛名に「山田」と入力し、文面ができあがる様子"></td>
</tr>
<tr>
<td width="50%" valign="top"><b>まとめて貼り付け</b><br><img src="https://koeda-ta.github.io/omapeta/readme/multi.gif" alt="履歴の 3 件を選び、選んだ順に番号が付く様子"></td>
<td width="50%" valign="top"><b>ピン留め</b><br><img src="https://koeda-ta.github.io/omapeta/readme/pin.gif" alt="色の項目をピン留めし、一覧の先頭に固定する様子"></td>
</tr>
<tr>
<td width="50%" valign="top"><b>画像を変えて貼る</b><br><img src="https://koeda-ta.github.io/omapeta/readme/image.gif" alt="画像を縮小し、形式を WebP に変える様子"></td>
<td width="50%" valign="top"><b>色を直して貼る</b><br><img src="https://koeda-ta.github.io/omapeta/readme/color.gif" alt="色相を動かして色を変え、貼り付ける形式を選ぶ様子"></td>
</tr>
<tr>
<td width="50%" valign="top"><b>ドラッグして渡す</b><br><img src="https://koeda-ta.github.io/omapeta/readme/drag.gif" alt="履歴のコマンドをつかみ、端末に落とす様子"></td>
<td width="50%" valign="top"><b>画面の文字を読み取る</b><br><img src="https://koeda-ta.github.io/omapeta/readme/capture.gif" alt="請求書の一部を囲み、写っている文字が履歴に入る様子"></td>
</tr>
</table>

本物の画面を録り、1.8 倍速にしています。ほかの機能の動きは[紹介ページ](https://koeda-ta.github.io/omapeta/)で見られます。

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
| `Ctrl + L` | 一時的な履歴を始める・やめて消す（※） |
| `Delete` | 履歴から 1 件消す（※） |
| `Shift + Delete` を 2 回 | 履歴をすべて消す。ピン留めは残る（※） |
| `Ctrl + Enter`（編集中） | 決定 |
| `Esc` | 編集をやめる → 選択解除 → 検索を消す → 閉じる |

※「Omapeta で記録する」がオンのときに使えます。

右上のボタンで、画面の文字の読み取り、色の取得、設定ができます。キーを割り当てるなら、次の行を使います。キーは空いているものに変えてください。

```lua
o.bind("SUPER + ALT + O", "画面の文字を読み取る", { ipc = "koeda.omapeta.captureText" })
o.bind("SUPER + ALT + C", "画面の色を取る", { ipc = "koeda.omapeta.pickColor" })
```

設定では、ファイルを探すフォルダと、次の 2 つを変えられます。どちらも最初はオフです。

- **URL のタイトルと説明を表示**: 選んだ URL のページに接続します
- **2 回コピーで編集を開く**: 同じ内容を続けて 2 回コピーすると、編集画面が開きます

文章と画像を混ぜて `Shift + Enter` でコピーした場合、クリップボードに残るのは最後のまとまりだけです。

## Omapeta で記録する

最初は Omarchy 標準のクリップボードが履歴を記録し、Omapeta はそれを読むだけです。標準の履歴は暗号化されません。

設定（右上の歯車）で「Omapeta で記録する」をオンにすると、標準のクリップボードを止め、Omapeta が代わりに記録します。それまでの履歴は暗号化して移し、読み戻して確かめてから、元の履歴を消します。`python-cryptography` と `secret-tool`（`libsecret`）が要ります。

- **暗号化**: 履歴・ピン留め・定型文・画像・画像から読み取った文字を暗号化します。設定（除外するアプリの名前やフォルダ）は暗号化しません
- **記録しないアプリ**: 選んだアプリが前面にあるとき、または離れて 1 秒以内のコピーは残しません。主なパスワード管理アプリは最初から入っています。ブラウザの拡張機能は見分けられません
- **一時的な履歴**: 使っている間は、普段の履歴とピン留めを隠します。やめるか、ログアウトすると消えます。その間に自分でピン留め・定型文に登録したものは残ります

履歴は 500 件、画像は合計 200 MB までで、超えると古いものから消えます。

暗号化の鍵は、デスクトップの鍵束（GNOME Keyring など）に置きます。守れるのは、保存先のフォルダだけを写し取られた場合です。**あなたの権限で動くほかのプログラムは防げません。** 鍵束にパスワードがない設定では、鍵束のファイルも一緒に写されると読まれます。鍵を失うと、履歴・ピン留め・定型文は戻せません。画面に出す画像の写しは、ログアウトで消えるメモリ上の場所に置きます。

オンの間、標準のパネル（`Super + Ctrl + V`）は開きません。同じキーで Omapeta を開くには、`bindings.lua` に次の行を加えます。

```lua
o.rebind("SUPER + CTRL + V", "Omapeta", { ipc = "koeda.omapeta.hold" })
```

オフにすると暗号化を解き、履歴を標準のクリップボードに戻します。

## 更新と削除

更新した後は、新しいコードを読み込むために shell を再起動します。

```bash
omarchy plugin update koeda.omapeta && omarchy restart shell
```

「Omapeta で記録する」をオンにしている場合は、**先にオフにしてください**。そのまま削除すると、標準のクリップボードが止まったままになり、履歴も読めなくなります。

削除するときは、`bindings.lua` に加えた行も消します。ピン留めや定型文は `~/.local/state/omapeta/` に残るので、不要なら手で消してください。

```bash
omarchy plugin remove koeda.omapeta
```

## 画像内の文字検索

`tesseract` に入っている言語データをすべて使います。日本語を読むには次を入れます。

```bash
sudo pacman -S tesseract-data-jpn
```

小さい文字も読めるように、1 枚を 2 通りの方法で読みます。それでも読み落とすことはあります。

使う言語を絞るには、環境変数 `OMARCHY_OCR_LANGS` に `jpn+eng` のように指定します。

## 保存する内容

- ピン留めした内容、定型文、設定、画像から読み取った文字、取得した URL の情報を `~/.local/state/omapeta/` に保存します。自分だけが読める権限です。「Omapeta で記録する」がオフのときは**暗号化しません**
- 履歴から消えた画像の読み取り結果は、自動で消えます。ピン留めと定型文は、外すか消すまで残ります
- 最初の設定では、外部への通信はしません。「URL のタイトルと説明を表示」をオンにしたときだけ、選んだ URL に接続します

「Omapeta で記録する」がオフのとき、履歴の項目を消すには標準のパネル（`Super + Ctrl + V`）を使います。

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

![Moving through the history, editing a color, and searching by a number inside an image](https://koeda-ta.github.io/omapeta/readme/history-en.gif)

Clipboard history panel for Omarchy: search (including text inside images, via Tesseract), filters, pins, multi-paste, snippets with `{{placeholders}}`, recent files, drag and drop, and editing of text, colors and images before pasting. The interface follows your Omarchy language (English and Japanese).

See more of it in action on the [English page](https://koeda-ta.github.io/omapeta/en/).

Install with the command under 導入, add the key binding shown there, then:

- `Super + Shift + V`: open. Keep holding `Super + Shift`, tap `V` to move, and release to paste
- `Shift + ↑ ↓` or `Tab`: select several, `Enter`: paste, `Shift + Enter`: copy only
- `Super + E`: edit, `Super + P`: pin, `Ctrl + S`: save as snippet, `Ctrl + T`: filter, `Esc`: back or close

It reads the history kept by Omarchy's own clipboard. By default pins, snippets and recognized text are stored unencrypted, readable only by you, in `~/.local/state/omapeta/`. Nothing is sent over the network unless you turn on page titles for URLs in settings. 

Turn on "Record with Omapeta" in settings to replace Omarchy's clipboard recorder: history is stored encrypted, chosen apps are not recorded, and temporary history (`Ctrl + L`) leaves nothing behind. The key lives in your desktop keyring, so this does not protect against programs running as you. Turn it off before removing the plugin; that decrypts everything and hands the history back to Omarchy.

## ライセンス

MIT
