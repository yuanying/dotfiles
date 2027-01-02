# CLAUDE.md

## Branch Strategy

**このリポジトリのデフォルトブランチは `lua`。**

`pr-create` などのスキルは `main` を前提にしているが、このリポジトリではそれを
`lua` に読み替えること。

- 新しくブランチを切るときは `origin/lua` を起点にする
- Pull Request のベースブランチは `lua`
- `master` は移行前の旧デフォルトブランチ。現在の開発はすべて `lua` で進んで
  いるので、指示が無い限り `master` に対して作業やマージを行わないこと

## skills/

エージェントが読むスキル。`bin/setup-skills.sh` が `~/.agents/skills` と
`~/.claude/skills` の両方へ symlink を張る (`bin/setup.sh` から呼んでいる)。
作法は `yuanying/skills` の `scripts/install-skills.sh` に揃えてあり、衝突を
見つけたら 1 つも張らずに中止する。

引数なしのセットアップでは `skills/external.txt` の外部スキルも対象にする。
空行と `#` で始まるコメントを除き、1 行に `ホスト/所有者/リポジトリ スキルの相対ディレクトリ [ref]`
を書く。リポジトリのルートがスキルなら `.` を指定する。リンクするのは一覧にある
ディレクトリだけ。引数で `skills/` 内のパスを
指定した場合は、従来どおり指定したローカルスキルだけを扱う。

外部リポジトリは普段の ghq の root（`ghq root --all`）にあれば再利用し、なければ
`ghq get -u` で取得する。`GHQ_ROOT` は上書きしない。リンクの参照先はこの作業ツリーなので、
手動でブランチを切り替えたりファイルを編集したりした結果もリンク先に反映される。

**ref がなければセットアップのたびに既定ブランチを fast-forward し、上流の変更がそのまま入る。**
固定したい場合はタグまたはコミットを ref に書く。既存の clone は pull せず fetch し、
指定した ref を detached HEAD で checkout する。同じリポジトリから複数のスキルを登録するときは
すべて同じ ref（またはすべて無指定）にする。手元に変更がある、既定でないローカルブランチにいる、
fast-forward できない、ネットや `ghq` が利用できないなどの場合は、警告して既存の作業ツリーを
そのまま使う。取得済みのスキルがなければそのスキルだけを飛ばす。

- **Important** スキルは symlink 越しに読み込まれる。スキルからこのリポジトリ内の
  他のファイルを参照するときは、**自分の実体の位置から解決すること**。
  `~/dotfiles` を決め打ちしてはいけない (チェックアウトはそこにあるとは限らず、
  worktree では中身も違う)。
- テストは `test/`。リポジトリ全体のテストは root で `bats -r .` を実行する
  (`test/` と `devbox/proxy/test/` の両方が走る)。

## Rex

`bin/setup.sh` が `herdr-tasks` と `herdr-supervisor` を外部スキルとして配備する。
Mac / devbox 共通のキー設定は `rex/init.lua`。配備と接続先の指定は [Rex の利用手順](docs/rex.md)。

## pi/

pi coding agent の設定。`bin/setup-pi.sh` (`bin/setup.sh` から呼んでいる) が
`~/.pi/agent` へマージ・symlink する。置き方は `pi/README.md`。

- pi 本体の版の正は `devbox/Dockerfile` の `ARG PI_VERSION`。
- パッケージは `pi/settings.json` の `packages` に版付きで書く
  (`renovate.json` の regex マネージャが追う)。

[住人の記憶を Git で同期する手順](docs/penelope-memory.md)

## penelope-grant

署名用 CLI の版は `bin/penelope-grant.sha` の 40 桁のコミット SHA に固定し、自動では上げない。
更新するときは差分を確認して SHA を変更する PR をマージし、各ホストで `bin/setup.sh` を流す。
その版を detached HEAD でビルドし、CLI が版を照合できるよう `~/bin/penelope-grant` からリンクする。
Mac では ghq の checkout を使う。boucherie では ghq を作業用に残し、署名用の
`~/.local/lib/penelope-grant/penelope-grant` を使う。非公開の設定リポジトリは手動で管理し、
boucherie では隣の `penelope-grant-config` に clone する（`zshrc.boucherie` で指定）。

boucherie では鍵を作る前にセットアップで `~/.config/penelope-grant/ca`（0700）を用意し、
pi を再起動してサンドボックスの読み取り禁止を反映する。署名用の checkout は
エージェントの作業場や worktree の元にしない。

## Antigravity CLI

devbox では `devbox/Dockerfile` の `main` ステージが版を固定し、Google 公式の `agy` を
`/usr/local/bin` に入れる。Renovate が公式マニフェストから版・ビルド ID・SHA-512 をまとめて更新する。
Mac では `bin/mac/setup-packages.sh` が `bin/mac/setup-antigravity.sh` を呼んで `~/.local/bin` に入れ、
更新は公式 CLI の自動更新に任せる。Linux では devbox イメージから導入する。
`bin/setup.sh` や devbox の起動時にはインストールしない。
Google アカウントへの初回ログインは `agy` で手動で行う。

導入済みのホストでは、`bin/setup.sh`（または単体で `bash bin/setup-antigravity-settings.sh`）が
`antigravity/settings.json` を `~/.gemini/antigravity-cli/settings.json` にマージする。
ホスト別の上書きは `antigravity/settings.<hostname>.json`（`hostname -s`）に置く。
共通設定は Google One AI クレジットの自動消費を無効にし、`~/.agents` 以下の読み取りを許可する。
許可リストは既存のルールに追記し、`__HOME__` は適用時にホームの絶対パスへ置き換える。
ログイン情報やワークスペースの信頼状態は追跡しない。フックは settings.json とは別で、
Herdr があれば `herdr integration install antigravity-cli` に登録を任せる。

## devbox/

開発環境の Docker イメージ。旧 `yuanying/devbox` リポジトリを取り込んだもので、
詳細は `devbox/CLAUDE.md` にある。以下はこのディレクトリを越えて効く取り決め。

- ピン留めしたバージョンの正は `devbox/Dockerfile` の `ARG <NAME>_VERSION`。
  Renovate が追わない場所には書き写さない。
  `bin/mac/setup-packages.sh` は必要な ARG をあのファイルから読み出している。
- 例外は `devbox/apps/<name>/Dockerfile`。devbox の横で動かすアプリの別イメージで、
  自分のベースイメージのタグを自分で持つ (Renovate の dockerfile マネージャが追う)。
  Go や Node は devbox と同じものを使うが、タグはそれぞれのファイルに書く。
  ツールを `ARG <NAME>_VERSION` でピンするときは devbox と同じ注釈の書式にする
  (`renovate.json` のパターンに入れてある)。
- Renovate の設定 `renovate.json` はリポジトリのルートに置く (Renovate が
  ルートしか読まないため)。`devbox/` 配下のファイルはパス付きで指定してある。
- `devbox/LICENSE` は MIT。リポジトリ全体の Apache-2.0 とは別なので消さない。
