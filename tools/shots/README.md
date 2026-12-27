# 画面の撮り直し

紹介ページと README の映像・静止画・GIF・OGP 画像を、まとめて撮り直します。

```bash
git worktree add ../omapeta-pages gh-pages   # 紹介ページがまだ手元にないときだけ
tools/shots/all.sh
```

- 撮るのは、コミット済みの内容です。画面を変えたら、先にコミットします。
- 見本データだけを入れた画面外の sway で撮ります。本物の履歴は使いません。LocalSend の送り先も見本です。
- 紹介ページは `../omapeta-pages` を書き換えます（`OMAPETA_PAGES` で変更）。作業ファイルは `~/.cache/omapeta-shots` に置きます（`OMAPETA_SHOTS` で変更）。
- `preview.png` も書き換えます。
- 撮り終えたら `ja.png` と `en.png` でコマを確かめます。失敗した場面があっても、エラーで止まらないことがあります。
- 公開するときは、`gh-pages` を `main` より先に push します（README の GIF がページ側にあるため）。

画面の配置を変えると、`scenes.sh` のマウスの座標と `build.py` の切り抜き位置がずれます。

全部で 5 分ほどかかります。PC の負荷が高いと操作のタイミングがずれ、場面が失敗することがあります。
