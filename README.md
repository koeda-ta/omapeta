# Omapeta

Omarchy 用のクリップボード履歴パネルです。コピーした文章や画像を探して、ペタッと貼れます。

**[紹介ページを見る](https://koeda-ta.github.io/omapeta/)** ・ [English](https://koeda-ta.github.io/omapeta/en/) ・ [詳しい説明](docs/details.md)

[![履歴を移動して色を編集し、画像に写った番号で検索する様子](https://koeda-ta.github.io/omapeta/readme/history.gif)](https://koeda-ta.github.io/omapeta/)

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
<tr>
<td width="50%" valign="top"><b>LocalSend で別の端末へ送る</b><br><img src="https://koeda-ta.github.io/omapeta/readme/localsend.gif" alt="画像を選び、送り先の端末を一覧から選ぶ様子"></td>
<td width="50%" valign="top"></td>
</tr>
</table>

絞り込み、最近のファイル、一時的な履歴など、ほかの機能は[紹介ページ](https://koeda-ta.github.io/omapeta/)で見られます。

## 導入

Omarchy のプラグインは制限なしで動きます。入れる前にコードを確かめてください。

```bash
omarchy plugin add https://github.com/koeda-ta/omapeta.git --enable
```

`~/.config/hypr/bindings.lua` に次の行を加えると、`Super + Shift + V` で開きます。

```lua
o.bind("SUPER + SHIFT + V", "Omapeta", { ipc = "koeda.omapeta.hold" })
```

画像の日本語も検索するには、`sudo pacman -S tesseract-data-jpn` で読み取り用のデータを入れます。

## 使う前に

- 最初の設定では、履歴・ピン留め・定型文を**暗号化しません**。設定で「Omapeta で記録する」をオンにすると暗号化します。守れる範囲は[詳しい説明](docs/details.md#omapeta-で記録する)を見てください
- 最初の設定では、外部への通信はしません。「LocalSend で送る」を押すと、同じネットワークの端末を探します（`localsend-cli` がある場合だけ出ます）
- まだ初期の版です。Omarchy 4.6.1 で確認しています

## 更新と削除

```bash
omarchy plugin update koeda.omapeta && omarchy restart shell
```

削除する前に、**「Omapeta で記録する」をオフにしてください**。オンのまま削除すると、標準のクリップボードが止まったままになり、履歴も読めなくなります。

```bash
omarchy plugin remove koeda.omapeta
```

## English

![Moving through the history, editing a color, and searching by a number inside an image](https://koeda-ta.github.io/omapeta/readme/history-en.gif)

Clipboard history panel for Omarchy. Search your history (including text inside images), edit before pasting, paste several items at once, and send them to another device with LocalSend (needs `localsend-cli`). The interface follows your Omarchy language (English and Japanese).

**[See it in action](https://koeda-ta.github.io/omapeta/en/)**, with install steps and keys. The [detailed notes](docs/details.md#english) cover storage and encryption. Turn off "Record with Omapeta" before removing the plugin, or your history becomes unreadable.

## ライセンス

MIT
