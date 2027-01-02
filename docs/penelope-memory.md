# 住人の記憶を Git で同期する

clone すると、私的な記憶が履歴ごと `~/memories` に平文で残る。本人の端末だけで使う。
最初に `bin/setup.sh` を実行し、pi を再起動する。`/sandbox` で `~/memories` が読み取り禁止になっていることを確認する。

初回は住人の名前を指定する。既に同じ名前のディレクトリがあれば上書きしない。

```sh
penelope-memory clone penelope
```

以後は作業の前に pull し、編集したファイルを commit してから push する。

```sh
cd ~/memories/penelope
git pull
# 編集後
git add -p
git commit
git push
```

push は住人の `/memory` の作業ツリーも更新する。夜の記憶の整理中は避ける。
常時記憶の変更が効くのは、住人の次のセッションから。

- 住人に書きかけの変更があれば、ターンが終わってからやり直す。
- 住人のコミットが先に入っていれば、`git pull` で手元の変更を載せ直してから `git push` する。
