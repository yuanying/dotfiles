# Rex で herdr-tasks を使う

## 配備

Rex の導入は Mac では `bin/mac/setup-packages.sh`、devbox ではイメージが担当する。
`bash bin/setup.sh` は既存のスキル配備を使い、ghq の作業ツリーから `herdr-tasks` と
`herdr-supervisor` を `~/.agents/skills` と `~/.claude/skills` にリンクする。Mac で
`ghq` がまだ無ければ `brew install ghq`、または先にパッケージセットアップを実行する。
既存の正しいリンクは再実行してもそのまま使う。別のリンクや実ファイルが同名なら、
スキル配備を中止して衝突箇所を報告する。既存の clone に手元の変更がある場合や、
別のローカルブランチを使っている場合は checkout を更新しない。

Rex 対応は [herdr-tasks PR #10](https://github.com/yuanying/herdr-tasks/pull/10) が
上流の既定ブランチに取り込まれた後に使える。dotfiles は未マージのブランチを取得・
切り替えせず、通常の既定ブランチ更新で取り込む。

## 共通のキー設定

[Rex の設定](https://www.superlogical.com/rex/docs/customize/config.md) は接続先の
サーバーが読む。Mac と devbox の各ホストで `bash bin/setup.sh` を実行すると、
`$XDG_CONFIG_HOME/rex/init.lua`（未設定なら `~/.config/rex/init.lua`）から
[rex/init.lua](../rex/init.lua) にリンクする。別の設定があれば上書きしない。
サーバーが `REX_CONFIG` を指定している場合はそちらが優先される。

同じセッションの次のタブは ⌘⇧]、前のタブは ⌘⇧[。文字と US 配列の物理キーを
両方登録している。変更後は各ホストで `rex config reload` を実行し、
`rex keymap` で確認する。herdr-tasks 自体はキー設定を必要としない。

## 実行するホストで接続先を確認する

Mac でローカルの Rex を使う場合は Mac 上の Rex terminal で、Mac/iPhone から devbox
に接続して使う場合は **devbox 上で開いた Rex terminal** で操作する。どちらも
`rex`、`pi`、`bash`、`jq`、`uuidgen` は terminal が動くホストの `PATH` に必要。

`REX_SERVER` がその terminal のサーバーのローカル Unix ソケットを示していれば、
herdr-tasks はその値を使う。Rex 1.0.1 では完全な `REX_BLOCK` があっても
`REX_SERVER` が空の場合がある。block ID はソケットのパスを含まないため、
`setup.sh` やシェル起動時に接続先を推測・設定しない。

空の場合は運用者がホストごとに確認する。Mac ではその Mac 上の Rex サーバー、
devbox では接続先の devbox 上の Rex サーバーについて、起動時の `--listen` や
対象プロセスのリスナー（例: そのホストで `lsof -a -p <サーバーのPID> -U`）から、
実際に使われているローカルソケットの絶対パスを調べる。クライアントの SSH 接続先や
同名の別サーバーは使わない。対象が確定できなければ進めない。

`REX_SERVER` が空の Rex terminal で、確認した絶対パスを指定する。下の例が成功して
から同じシェルで pi を起動する。既存の明示設定があるなら変更せず、その接続先を
同じ手順で照合する。

```bash
export HERDR_TASKS_REX_ENDPOINT='unix:///確認した絶対パス/rex.sock'
rex --autostart=false -S "$HERDR_TASKS_REX_ENDPOINT" block ls -A -q --short=false |
    grep -Fx -- "${REX_BLOCK:?Rex terminal 内で実行}"
```

herdr-tasks 自体も完全な block ID の所属を検証し、`REX_SERVER` と明示値が異なる
場合は拒否する。既定サーバーへのフォールバックやサーバーの自動起動は行わない。
詳しい起動・監督・復旧手順は上流の
[herdr / Rex の運用](https://github.com/yuanying/herdr-tasks/blob/main/docs/backends.md) を参照。
