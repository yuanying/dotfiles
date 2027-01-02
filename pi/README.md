# pi/

[pi coding agent](https://github.com/earendil-works/pi) の設定。devbox でも Mac でも
`bin/setup.sh` から呼ばれる `bin/setup-pi.sh` が `~/.pi/agent` へ流し込む。

| 置くもの | 置き場所 | 流し込み方 |
|---|---|---|
| 設定 | `settings.json`、ホスト別は `settings.<hostname>.json` | 手元 < 共通 < ホスト別 の順に jq でマージ。pi が書き戻すので symlink にしない |
| キーバインド | `keybindings.json`、ホスト別は `keybindings.<hostname>.json` | 設定と同じ順でマージ |
| Web 検索 (pi-web-access) | `web-search.json`、ホスト別は `web-search.<hostname>.json` | 同上。pi-web-access も書き戻す |
| モデル (自前のプロバイダー) | `models.json`、ホスト別は `models.<hostname>.json` | 同上。値の `__PI_DIR__` はこのチェックアウトの `pi/` に置き換える。詳細は下記 |
| auto mode (pi-automode) | `config/pi-automode.json`、ホスト別は `config/pi-automode.<hostname>.json` | `~/.pi/agent/extensions/pi-automode/config.json` へコピーしてマージ。詳細は下記 |
| サンドボックス | `config/sandbox.json`、ホスト別は `config/sandbox.<hostname>.json` | `~/.pi/agent/extensions/sandbox.json` へコピーしてマージ。詳細は下記 |
| パッケージ (他人の extension) | `settings.json` の `packages` に `npm:<名前>@<版>` で書く | マージの後に `pi install` で入れる。版は Renovate が追う。詳細は下記 |
| 自作の extension | `extensions/` に単体の `.ts` か、`index.ts` を持つディレクトリ | 1 つずつ symlink。`package-lock.json` を持つものには `npm ci` |
| テーマ | `themes/<名前>.json` (`name` はファイル名と同じ) | 1 つずつ symlink。どれを使うかは各ホストの `settings` の `theme` |
| プロンプトテンプレート | `prompts/*.md` | 1 つずつ symlink |
| ユーザー指示 | リポジトリ直下の `agents/AGENTS.md` (Claude Code と共通) | `~/.pi/agent/AGENTS.md` へ symlink (既存の手書きファイルや他所へのリンクは上書きしない) |

- TUI は `regular` モード。会話を端末のスクロールバックに残し、herdr の
  コピーモードや `prefix+e` で読み返せる。
- 選択リストは矢印キーに加えて `Ctrl+p` / `Ctrl+n` で上下移動する。
  競合する既定キーは、モデルの次 / 前を `Alt+n` / `Alt+p`、
  `/resume` のパス表示 / 名前付きフィルタを `Alt+p` / `Alt+n`、
  `/scoped-models` のプロバイダー一括切替を `Alt+p` に変更している。
- 入力欄の履歴は `Ctrl+p` / `Ctrl+n` で前 / 次へ移動する。
  `Ctrl+[` も選択画面のキャンセルと生成中の中断に使える (`Esc` はそのまま)。
- サブスクリプションの利用率は自作の `extensions/usage/` がフッターに出す。
  Claude Code の statusline と同じく、消費率で色を変えたバーで表示する
  (`5h ▰▰▱▱▱▱▱▱▱▱ 23% ↻2h10m · 1w …`)。`usage.json` の `displayMode: "used"` で
  消費した割合を出す。設定は他の JSON と同じ順でマージする。`/usage` で取り直して
  詳細 (Claude の Opus / Sonnet の週間枠、ChatGPT のモデル別の枠など) を表示する。
  どれも非公開 API なので、提供元の変更で取れなくなる可能性がある。
  - Claude (`anthropic` / `claude-bridge`): Claude Code の `/usage` と同じ API を
    `/login anthropic` の認証で読む。応答に付く `anthropic-ratelimit-unified-*`
    ヘッダーでも更新する。`pi-claude-bridge` は Claude Code の報告をこのヘッダーに
    して渡すので、`/login anthropic` の無いホストでも最初の応答の後から出る。
    - `/usage-history` で直近48時間に観測した Claude の5時間枠ごとに、初回と最終の
      消費率、この端末の pi の応答数・API 換算額を表示する。時刻はローカル時刻。
      枠の終端は観測したリセット時刻、始端はその5時間前。消費率はアカウント全体で、
      別端末の利用や記録開始前の分も含み得る。応答は完了時刻で集計する。
    - `~/.pi/agent/usage-claude-YYYY-MM-DD.jsonl` (UTC 日別、追記、自動削除なし) に
      全セッションの観測を保存する。`meter` は API / ヘッダーで実際に取得した
      5h・週間枠などの消費率とリセット時刻、`reply` はモデル、provider、推論レベル、
      入出力・キャッシュ読み書きトークン数と概算額。共通の `session` はセッション ID、
      `at` と `resetsAt` は Unix ミリ秒。会話本文・認証情報は記録しない。
      不要な日付のファイルは削除してよい。過去のセッションからの復元はしない。
    - 金額は `extensions/usage/history.ts` の標準 API 単価での概算で、課金額や
      契約枠ではない。キャッシュ書き込みは bridge が1時間、直接利用が5分と仮定。
      単価が未登録のモデルを含む枠は合計額を出さない。
  - ChatGPT (`openai` / `openai-codex`): ChatGPT の API を `/login openai-codex` の
    認証で読む。`openai` の認証はこの API に拒まれるので、同じアカウント・
    ワークスペースで `/login openai-codex` も一度行う (モデルは `openai` のままでよい)。
    フッターはプラン全体の枠を出す。アプリ別の枠とリセットクレジットは扱わない。
  - API はレート制限が厳しいので、取りに行くのは 5 分おきだけにして、結果は
    `~/.pi/agent/usage-cache-<claude|codex>.json` に置いて全セッションで共有する。
    429 が返ると 2 分から最大 15 分まで待つ時間を倍々に延ばし、その間は前回の値を出す。
    リセット時刻を過ぎた枠は、次に取れるまで 0% として出す。
- `claude-bridge` は `pi-claude-bridge`。Claude Code を子プロセスとして動かし、
  認証は Claude Code 自身のログイン (`claude` の `/login`) を使う。pi の
  `/login anthropic` は使わない。設定 `claude-bridge.json` は他の JSON と同じく
  マージする (拡張がお知らせを出した日付を書き戻すため)。`provider.plan` は
  既定が `pro` なので、Max プランの `max` を入れて Opus の 1M context を有効にしている。
- pi 本体にはコマンドをバックグラウンドで走らせる機能が無いので、自作の
  `extensions/background-bash.ts` が `bg_run` / `bg_list` / `bg_kill` ツールを足す。
  `bg_run` はすぐに戻り、コマンドが終了すると exit code と出力の末尾を会話へ
  差し込んでターンを始める (処理中なら今の処理の後)。`herdr-tasks` の coordinator が
  `backend.sh wait` を置いて worker の完了を待つのに使う。全文のログは
  `$TMPDIR/pi-background-bash-*/` に残る。ジョブはセッションの終了や `/reload` で
  止まり、結果は届かない。`bg_run` の呼び出しも pi-automode の判定を通る。
- 自作の `extensions/copy-part/` は `/copy-part` を足す。最後の応答の全文・コードブロック・
  引用を一覧から選んでクリップボードへコピーする (Claude Code の `/copy` に近い)。コードは
  フェンスを除いた中身、引用は `>` を除いた中身をコピーする。組み込みの `/copy` は拡張から
  上書きできない (同名は衝突の警告になる) ので別名にしている。
- 自作の `extensions/gofmt.ts` は、`write` / `edit` で `.go` を書いた後に `gofmt -w` をかける。
  整形するとモデルが覚えている中身とずれて次の `edit` が合わなくなるので、整形したときは
  ツールの結果に「読み直すこと」と書き足す。構文エラーで整形できなければ gofmt の
  メッセージを書き足す。gofmt が無いホストでは何もしない。Claude Code では
  `claude/hooks/gofmt.sh` が PostToolUse フックとして同じことをする (`claude/settings.json` で登録)。
- 自作の `extensions/sandbox/` はサンドボックス。共通の設定で既定で有効にしている。有効な間は
  `bash` と `bg_run` のコマンドを OS のサンドボックス (Linux は bubblewrap、Mac は
  sandbox-runtime) で包み、`write` / `edit` の書き込み先を検査する。書き込めるのは
  起動ディレクトリ、`/tmp`、`$TMPDIR` と設定の `allowWrite` だけで、その中でも
  `.git/hooks`、`.git/config`、`.pi`、`.claude`、`.envrc` などは書けない。Unix ソケットは
  塞ぐ (herdr や docker に頼んで外で実行させるのを防ぐため)。ネットワークは制限しない。
  Mac では gh など Go 製のコマンドが TLS を検証できるよう、trustd への接続も許している。
  - 切り替えは `/sandbox on` / `/sandbox off`、状態は `/sandbox`。起動時の状態は設定の `enabled`
    で決まり、`--sandbox` / `--no-sandbox` でその起動だけ上書きする。モデルからは切り替えられない。
    1 コマンドだけ外で実行するなら、入力欄で `!` を付けて打つ (ユーザーの `!` は包まない)。
  - 設定はグローバル (`config/sandbox.json` から配る) とプロジェクトの `.pi/sandbox.json`。
    プロジェクトの設定は `/trust` したプロジェクトでだけ読む。リスト (`allowWrite`、
    `denyWrite`、`denyRead`、`excludedCommands`) は両方を合わせ、真偽値 (`enabled`、
    `allowAllUnixSockets`) はプロジェクトが勝つ。
  - `denyRead` は既定で `~/memories` と `~/.config/penelope-grant/ca` を隠す。存在するパスだけが
    対象なので、`bin/setup.sh` で `~/memories` を用意してから pi を再起動する。
    `read`、`edit`、`grep`、`find`、`ls` はリンク先も調べ、禁止した場所の中で起動しても
    問わずに拒む。codemode の `tools.read` も同じ。`grep` と `find` は禁止した場所を含む親からの
    再帰検索も拒む。読ませる場合は本人が `--no-sandbox` で起動するか `/sandbox off` にする。
    本人の `!`、ほかの拡張のツール、`infra-admin` の token を作って Pod から直接読む操作は防げない。
  - `write` / `edit` が許可した場所の外に書こうとすると、「中止」「このセッションだけ許可」
    「このプロジェクトで許可」「すべてのプロジェクトで許可」を問う。10 分答えなければ中止。
    許すのは書き込み先の親ディレクトリ (親が `$HOME` かその上ならそのパスだけ) で、以後は bash からも
    書ける。プロジェクトは `.pi/sandbox.json`、すべては `~/.pi/agent/extensions/sandbox.json` の
    `allowWrite` に足す (プロジェクトの選択肢は trust 済みのときだけ出る)。禁止パスへの書き込み、
    bash の書き込み、UI の無い実行 (`-p` など) は問わずに拒む。setup はリストを手元と合わせるので、
    ここで足したものは消えない (リポジトリから消した項目も手元には残る)。
  - `bash` / `bg_run` は、モデルが `outsideSandbox: true` と `reason` を付けるとサンドボックスの外での
    実行を頼める。実行の前にコマンドと理由を見せて「許可しない」「今回だけサンドボックスの外で実行」を
    問い (10 分答えなければ許可しない)、許されたときだけその 1 回を外で実行する。外では書き込みも
    ソケットも制限しないが、禁止パスが作られた / 置き換えられたことは中と同じく知らせる。拒否された
    後に自動で実行し直すことはしない (途中までの副作用が二重になりうるため)。拒否の注記で、この引数で
    頼み直せることをモデルに伝える。UI の無い実行では外では実行しない。
  - どちらのダイアログも、出している間は `herdr:blocked` を emit する。herdr の pi 連携がそれを受けて、
    エージェントの状態を `working` から `blocked` に変える (`herdr agent wait --until blocked` で拾える)。
  - `herdr-tasks` の `backend.sh` は Rex のソケットに接続するため、`excludedCommands` に入れている。
    除外は単独のコマンドで、実行ファイルが書き込み可能な場所にない場合に限る。
    `herdr` や `rex` 自体は既定では除外しない。ソケットを全部開けるなら `allowAllUnixSockets: true`。
  - setup は除外リストを合併する。旧設定を使っていた場合は
    `~/.pi/agent/extensions/sandbox.json` の `excludedCommands` から `herdr` と
    旧スクリプト (`prompt-agent.sh`、`answer-agent.sh`) の項目を手動で外す。
  - 設計の経緯と限界は `docs/adr/0013`。テストは `test/pi-sandbox.bats`。
- codemode を共通の設定で有効にしている (`settings.json` の `defaultTools: ["+codemode"]`)。
  モデルが JavaScript のスクリプトを書いてツールをまとめて呼び、結果を絞り込んでから受け取る。
  `codemode.mode` は既定の `on` のままで、ほかのツールも今までどおり直接呼べる。
- 自作の `extensions/release-lag/` は、`https://release-lag.fraction.jp` (yuanying/release-lag) から
  リポジトリごとのリリースの遅れを読む `release_lag_repos` と、集計をやり直させる
  `release_lag_refresh` を足す。どちらも codemode のスクリプトからだけ呼べる
  (`exposure: "codemode"`、namespace `release_lag`)。返り値は API の JSON そのもので
  (形は release-lag の ADR 0004)、スクリプトの中で絞り込める。gated は
  fraction-agents スキルと同じ SA (`system:serviceaccount:fraction-agents:claude`) の token で通る。
  token は同じファイル `~/.config/fraction-agents/tokens/claude` から読み、0600 でなければ使わない。
  401 / 403 は token の期限切れなので、そのホストで発行し直す。テストは `test/pi-release-lag.bats`。
- 自作の `extensions/vuln-tracker/` は、`https://vuln-tracker.fraction.jp` (yuanying/vuln-tracker) から
  本番で動くイメージの脆弱性の発見を読む `vuln_tracker_findings` を足す。発見ごとに、ソース側
  (`source.state`) とマニフェスト側 (`manifest.state`) の対応の進み具合、結び付いた PR、VEX の注釈
  (`vex.state`) が入る。codemode のスクリプトからだけ呼べる (`exposure: "codemode"`、
  namespace `vuln_tracker`)。返り値は `GET /api/findings` の JSON そのもので (形は vuln-tracker の ADR)、
  スクリプトの中で絞り込める。起動直後でスキャンが揃っていないと API は 503 を返すので、少し待って呼び直す。
  token の扱いは release-lag と同じ。テストは `test/pi-vuln-tracker.bats`。
- 自作の `extensions/vmapi/` は poissonnerie と simone で VM とスナップショットを操作する
  `vm_create`・`vm_list`・`vm_snapshot_create` などを足す。codemode のスクリプトからだけ呼べる
  (`exposure: "codemode"`、namespace `vm`)。返り値は vmapi の JSON そのもので、API のエラーは
  `code` と `status` を持つ例外になる。[ホストの選び方と token の設定](#vmapi) を参照。
  テストは `test/pi-vmapi.bats`。
- 自作の `extensions/imagegen/` は `pi_imagegen` を足す。Claude など会話モデルを
  変えずに、画像生成だけ Pi の ChatGPT 認証 (`openai-codex`) で実行する。
  新規生成・参照画像付き編集・透過指定に対応し、PNG を作業ディレクトリの
  `output/imagegen/` (または指定先) に保存して画像を会話へ返す。既存ファイルは上書きしない。
  各ホストで `/login openai-codex` が必要。認証の保存先と更新は Pi に任せ、
  API キーや Codex CLI、追加パッケージは不要。プロンプト作成は
  `skills/pi-imagegen/` にある。ChatGPT の画像生成枠を使い、参照画像は OpenAI に送信する。
  Codex のバックエンド API を使うため、将来の変更時はスキルの `references/api.md` を確認する。
  初回は Pi 外で `bin/setup-pi.sh` と `bin/setup-skills.sh` を実行し、Pi を再起動する
  (通常の `bin/setup.sh` でも両方反映される)。既存リンクの更新は `/reload`。
  テストは `test/pi-imagegen.bats`。
- スキルはここに置かない。pi は `~/.agents/skills` も読むので、リポジトリ直下の
  `skills/` が `bin/setup-skills.sh` 経由で届く。
- ユーザー指示は Claude Code と共通の `agents/AGENTS.md` で管理する。
  Claude Code の `~/.claude/CLAUDE.md` へは `bin/setup.sh` が同じファイルを張る。
  以前の setup が張った `pi/AGENTS.md` へのリンクは張り直し、
  `~/.pi/agent/CLAUDE.md` から `~/.claude/CLAUDE.md` へのリンクは削除するが、
  手書きのファイルや他所へのリンクは残す。
- `PI_CODING_AGENT_DIR` があれば設定・リンク先を変更する。ただし pi-automode は
  現在この変数を参照しないため、その設定だけは固定の `~/.pi/agent` 配下へ置く。
- マージは配列を丸ごと置き換えるので、手元で `pi install` しただけのパッケージ宣言は
  次の setup で消える。ホスト固有のパッケージは `settings.<hostname>.json` の
  `packages` に共通の分も含めて全部書く (Renovate はこちらの版も追う)。
  setup が `pi install` するのは共通の `settings.json` の分だけなので、
  ホスト固有のものは初回だけ手で `pi install` する。
- `extensions/` を丸ごと symlink にしないのは、`herdr integration install pi` と
  `moshi-hook install` が同じディレクトリに自分のファイルを置くため。
- `auth.json` とセッションはホストごとのまま。ログインは各ホストで `/login` を 1 回。

## vmapi

すべての `vm_*` ツールで `host` を指定できる。省略時は `poissonnerie`。
`tools.vm_list({})` と `tools.vm_list({ host: "simone" })` は別々の一覧を返す。
ホストをまたいで VM 名の重複を検査しない。作成後の操作でも同じ `host` を指定する。
作成時に IP が返ってもゲストが起動し終わるとは限らないので、SSH などで確かめる。

大きい VM は simone を使う。1 利用者の合計でメモリ 48 GiB・ディスク 400 GiB・24 vCPU が目安。
超えるときは本人に確認する。使い終わった VM は削除する。

| `host` | API | token を発行する devbox | pi が読むファイル |
|---|---|---|---|
| `poissonnerie` | `https://vm.poissonnerie.dev` | boucherie | `~/.config/vmapi/tokens/pi` |
| `simone` | `https://vm.oeilvert.dev` | anietta | `~/.config/vmapi/tokens/pi-simone` |

各 devbox で `devbox-proxy token --service vm --user pi` を使って発行する。VM の持ち主は `pi` になる。
署名鍵が異なるので token は共有しない。simone を使わなければ `pi-simone` は不要。
401 が返ったら、該当する devbox で発行し直す。

simone 用は、anietta に SSH できる pi の端末で次を実行する。値を画面に出さず、発行が成功したら
0600 のファイルで置き換える。

```bash
(
  set -e
  umask 077
  dir="$HOME/.config/vmapi/tokens"
  mkdir -p "$dir"
  tmp=$(mktemp "$dir/pi-simone.XXXXXX")
  trap 'rm -f "$tmp"' EXIT
  ssh -T anietta '~/dotfiles/devbox/proxy/bin/devbox-proxy token --service vm --user pi' > "$tmp"
  test -s "$tmp"
  chmod 0600 "$tmp"
  mv "$tmp" "$dir/pi-simone"
)
```

## qwen38

`models.json` の `qwen38` は anietta の Strata (`devbox/apps/README.md`) を
`https://qwen38.oeilvert.dev/v1` 越しに使う。そこへ通るためのトークンは
`secrets.enc.yaml` に sops で暗号化して置き、`apiKey` の `!sops -d ...` で pi が
読む。コマンドが走るのはキーが初めて要るときに 1 回で、出力はプロセスが
終わるまで使い回される。平文はディスクに残らない。

受信者はリポジトリ直下の `.sops.yaml` にある各ホストの `~/.ssh/id_ed25519.pub` で、
sops はその秘密鍵で復号する。鍵はホストごとに別にして、手放すホストを
そのホストだけ外せるようにしてある。pi は対話できないので、
パスフレーズの無い鍵にする。復号できないホストでは `qwen38` を選んでも認証に
失敗するだけで、他のプロバイダーには響かない。

- ホストを足す: そのホストの公開鍵を `.sops.yaml` の `age:` にカンマ区切りで足し、
  復号できるホストで `sops updatekeys pi/secrets.enc.yaml`。鍵が無ければ先に
  `ssh-keygen -t ed25519 -N '' -f ~/.ssh/id_ed25519`。
- ホストを外す: `age:` から消して `updatekeys` と
  `sops rotate -i pi/secrets.enc.yaml`。外したホストはそれまでの版を git の履歴から
  開けるので、トークンも替える。
- トークンを替える: `sops pi/secrets.enc.yaml` で `qwen38_token` を書き換え、各ホストで
  pull して pi を起動し直す。

`.sops.yaml` と暗号文の受信者が揃っていることは `test/setup-pi.bats` が確かめる。

## glimmer

boucherie で [`devbox-llm switch glimmer`](../devbox/apps/README.md#switching-llms)
を実行してから `pi --model glimmer/glimmer_1_5` で使う。無検閲版の Muse Glimmer
1.5 30B NVFP4 Vision。テキストと画像に対応し、コンテキストは 262144 トークン。
`/thinking` の low / medium / high / xhigh は同名の `reasoning_effort` を送る。

`https://glimmer.poissonnerie.dev/v1` は GitHub ログインでは yuanying のみ許可し、
Pi は glimmer 専用の無期限 Bearer を使う。運用チェックアウトの宣言を
`devbox/proxy/bin/devbox-proxy check` で確認し、同じチェックアウトを読む
プロキシに `devbox/proxy/bin/devbox-proxy reload` で反映する。各端末では
`bash bin/setup-pi.sh` でモデルを追加する。トークンの更新は boucherie で行う。
失効時の注意点は下の gemma-ara と同じ。

```bash
set +x
set -eo pipefail
devbox/proxy/bin/devbox-proxy token --service glimmer --user yuanying --ttl 0 |
  jq -Rse 'rtrimstr("\n") | select(length > 0)' |
  sops set --value-stdin pi/secrets.enc.yaml '["glimmer_token"]'
```

## gemma-ara

boucherie で [`devbox-llm switch gemma-ara`](../devbox/apps/README.md#gemma-ara)
を実行し、`pi --model gemma-ara/gemma-4-31b-it-ara-heretic` で使う。
ID は従来どおりだが、実体は ARA ではなく、暫定で Basalt 上の Gemma 4 31B IT
Heretic v2。テキストと画像に対応し、コンテキストは 262144 トークン。
`https://gemma-ara.poissonnerie.dev/v1` と認証は変わらない。
各端末で `bash bin/setup-pi.sh` を実行し、`/model` を開くと表示名が更新される。

Pi の `/thinking` は `chat_template_kwargs.enable_thinking` でオン・オフを切り替える。
`minimal` / `low` / `medium` / `high` は `reasoning_effort` ではなく、
思考トークンの上限 `thinking_budget_tokens` を送る。上限は Pi の `thinkingBudgets`
で調整できる。Basalt は回答用のトークンを確保するため、指定した上限より早く思考を終えることがある。

資格情報は `qwen38` と同様に `secrets.enc.yaml` に暗号化して置く。
`gemma_ara_token` はこのサービスだけの無期限 Bearer で、発行は boucherie の
運用者が行う。値を端末や引数に出さずに入れ替えるには、運用チェックアウトで
次を実行する (`bash`、トレース無効):

```bash
set +x
set -eo pipefail
devbox/proxy/bin/devbox-proxy token --service gemma-ara --user yuanying --ttl 0 |
  jq -Rse 'rtrimstr("\n") | select(length > 0)' |
  sops set --value-stdin pi/secrets.enc.yaml '["gemma_ara_token"]'
```

**新規発行は旧トークンを失効させない。** 漏えい時の失効は
[プロキシの鍵ローテーション](../devbox/proxy/README.md#reaching-a-service-from-something-that-is-not-a-browser) が必要で、
同じプロキシの全サービスの Bearer に影響する。GitHub のブラウザセッションは
別の鍵を使う。

## sakura-ai

`models.json` の `sakura-ai` は [さくらのAI Engine](https://manual.sakura.ad.jp/cloud/ai-engine/02-howto.html) の
OpenAI 互換 API (`https://api.ai.sakura.ad.jp/v1`) を使う。モデルの仕様は
[チャット生成モデルの仕様](https://manual.sakura.ad.jp/cloud/ai-engine/chat-models.html) を写している。
`preview/` のモデルは予告なく変わる・無くなることがあるので、そのときは合わせて直す。

- アカウントトークン (`<UUID>:<シークレット>`) は qwen38 と同じく `secrets.enc.yaml` の
  `sakura_ai_token` に置く。入れる・替えるときは、平文をコマンドラインに出さないよう
  `sops set --value-stdin pi/secrets.enc.yaml '["sakura_ai_token"]'` に JSON 文字列
  (`"<UUID>:<シークレット>"`) を標準入力から渡す。
- さくらのAI Engine は `max_completion_tokens` を無視するので、`compat.maxTokensField` で
  `max_tokens` を送らせている。プロンプトキャッシュには対応していない。
- DeepSeek V4.1 は effort を `chat_template_kwargs.reasoning_effort` で受け取り、値は
  `low` / `high` / `xhigh` / `max` か 1〜100 の整数に限られる (`medium` は 400 になる)。
  そのため `thinkingFormat: "chat-template"` で送り、`thinkingLevelMap` で pi の level を
  この値に寄せている (`minimal` は `low`、`medium` は `high`)。
- 本体の版は `devbox/Dockerfile` の `ARG PI_VERSION`。Mac では
  `bin/mac/setup-packages.sh` がそれを読んで同じ版を npm で入れる。

## orcarouter

`models.json` の `orcarouter` は [OrcaRouter](https://www.orcarouter.ai/) の
OpenAI 互換 API (`https://api.orcarouter.ai/v1`) を使う。モデルの仕様は
[モデルカード](https://www.orcarouter.ai/api/public/models/orca/orcacyber-glm-5.3-flash) を写している。

- `orca/orcacyber-glm-5.3-flash` は Security Research ティア (`sec-uncensored`) に
  限られる。そのティアの無いキーでは選んでも拒まれる。
- API キーは qwen38 と同じく `secrets.enc.yaml` の `orcarouter_token` に置く。
  入れる・替えるときは `sops set --value-stdin pi/secrets.enc.yaml '["orcarouter_token"]'` に
  JSON 文字列 (`"<キー>"`) を標準入力から渡す。
- 推論は常に有効で、effort は `reasoning_effort` の `low` / `high` / `max` だけを受け取る。
  そのため `thinkingLevelMap` で `off` を使えなくし、`minimal` は `low`、`medium` は `high`、
  `xhigh` は `max` に寄せている。

## aimlapi

`models.json` の `aimlapi` は [AI/ML API](https://aimlapi.com/) の OpenAI 互換 API
(`https://api.aimlapi.com/v1`) を使う。モデルの仕様は
[Hugging Face のモデルカード](https://huggingface.co/aimlapi/DeepSeek-V4.1-Flash-1214-Uncensored) と
[モデルページ](https://aimlapi.com/models/aimlapi-deepseek-v4-1-flash-uncensored) を写している
(料金は割引前の定価)。

- `aimlapi/deepseek-v4.1-flash-1214-uncensored` は DeepSeek V4.1 Flash 1214 から拒否を取り除いたもの。
  カードや販売ページは `aimlapi/deepseek-v4.1-flash-uncensored` を案内しているが、
  `GET /models` ではそちらは 12/01 公開の別のモデルで、1214 と割引はこちらの ID に付いている。
  出力はモデレーションされない。
- API キーは qwen38 と同じく `secrets.enc.yaml` の `aimlapi_token` に置く。
  入れる・替えるときは `sops set --value-stdin pi/secrets.enc.yaml '["aimlapi_token"]'` に
  JSON 文字列 (`"<キー>"`) を標準入力から渡す。
- effort は `reasoning_effort` の `none` / `low` / `medium` / `high` / `max` を受け取る。
  `thinkingLevelMap` で `off` を `none`、`minimal` を `low`、`xhigh` を `max` に寄せている。

## auto mode

`@czottmann/pi-automode` を使う。既定では無効 (`autoMode.enabled: false`) で、書き込みの
封じ込めはサンドボックスに任せる。使うときは `/automode on` で有効にする (そのセッションだけ)。読み取りツールは原則モデル判定なし、書き込みと
シェル操作は標準ポリシーによる判定に任せる。`allowInsideWorkingDirectory` は
`false` のままにし、作業ディレクトリ内の編集も判定を省略しない。
分類器のモデルは `classifierModel` で `openai-codex/gpt-6-luna` に固定する。
各ホストで `/login openai-codex` が必要。`/automode model` で選び直した値は、
次の setup でリポジトリの値に上書きされる。
`/automode status`、`/automode config`、`/automode denials` で状態を確認する。

`permissions.allow` で分類器を通さずに許可するのは次のもの。

- `web_enable`。設定済み Web ツールの有効化だけで、検索・取得は通常の判定に残す。
- herdr-tasks のタスクディレクトリ (`~/.local/state/herdr-tasks/`) 配下への
  `write` / `edit`。coordinator が `TASK.md` / `STATE.md` / `PROGRESS.md` / `notes/` を
  書くたびに止まらないようにする。パターンの `*` は `/` をまたぐので、
  配下の `worktrees/` (worker のリポジトリ) も含む。protected paths
  (`.git` や `.pi` など) への書き込みは、この許可があっても分類器に回る。
- worktree ラッパー `~/bin/herdr-task-worktree` と、herdr-tasks スキルの
  `scripts/write-task-agents.sh` / `scripts/backend.sh`。この 3 つは
  サンドボックスの `excludedCommands` にも入れている。

Bash のパターンは文字どおりに照合され (`~` も `$HOME` も展開されない)、ホームは
ホストごとに違う。そのためスクリプトの絶対パスは `__HOME__` で書き、setup がコピーする
ときに置き換える。変数展開・コマンド置換・リダイレクトを含むものや、許可していない
コマンドを `;` や `|` でつないだものは、パターンに合っても分類器に回る。
引数は展開済みの値を単独コマンドで渡し、拒否された操作を別表記や複合コマンドで
回避しない。

分類器の `autoMode.allow` には、組み込み (`$defaults`) に加えて
「git 管理下の既存ファイルの編集・上書きは、都度の許可なしに許す」例外を置く。
組み込みの既定では、既存ファイルの変更にタスク・リポジトリ・パス・操作を
名指しした許可を求めるので、実装のたびに止まる。git が復元できる範囲だけを
緩め、削除、未追跡・無視対象のファイル、protected paths は対象にしない。
分類器はツールの結果を見ないため追跡の有無を確かめられず、パスから推し量る。
自然言語のルールなので、効くかどうかも分類器の判断次第である。
auto mode の設定そのものの編集は組み込みの hard_deny に当たるため、この例外が
あってもブロックされる。

ポリシーのマージ順は手元 < 共通 < ホスト別。`permissions.allow` と `autoMode.allow` は管理値で置換する。
`permissions.deny` / `permissions.ask` / `autoMode.deniedPaths` と、
`soft_deny` / `hard_deny` / `protectedPaths` は和集合にして手元の制限も残す。
組み込みの禁止・保護ルールは `$defaults` を保持する。分類器のモデルやログ設定は、
共通・ホスト別で指定しない限り手元の値を残す。設定は symlink にしない。

### pi-verdict からの移行

**pi を終了し、pi 外のシェルで反映する。agent から setup を実行しない。**

```bash
~/dotfiles/bin/setup-pi.sh
```

setup はパッケージ宣言を pi-automode に切り替えてインストールする。旧パッケージの
インストール済みファイルは残っても、宣言がないためロードされない。
旧 `~/.pi/agent/config/pi-verdict.json` は変更・削除しない。
その `denyPaths` はパス本体と配下を表す glob に変換して引き継ぐ。
旧設定では確認だった対象が、新しい `deniedPaths` では **file tools の拒否**になる。
このリストは bash を対象とせず、シェルは組み込み検査と分類器で判定する。

旧 `deny` の正規表現は自動変換できない。初回移行時に非空なら、パッケージ設定を
変更する前に setup を停止する。手動で制限を新設定の `permissions.deny` または
`autoMode.hard_deny` に移して新設定ファイルを作成してから再実行する。
旧 `allow` / `ignoreTools` / 分類器・監査設定は自動移行しない。
`config/pi-verdict.json` と `test/pi-herdr-rules.mjs` は旧形式の参照用で、setup は使わない。

再起動して `/automode status` で pi-automode が読み込まれていることを確認する。

## herdr-tasks の worktree

worktree は `bin/setup-pi.sh` が `~/bin` にリンクするラッパーを使う。

```bash
~/bin/herdr-task-worktree --repo /absolute/repo \
  --path /absolute/home/.local/state/herdr-tasks/task/worktrees/branch \
  --branch feature-branch --base <base-sha>
```

作成先は `~/.local/state/herdr-tasks/<task>/worktrees/` 下に限定し、
パストラバーサル・外へ向かう symlink・既存の作成先を拒否する。新規ブランチの
作成だけを行い、worker は別途 `backend.sh spawn` で Rex の新しい window に起動する。
ラッパーは OS サンドボックスではない。

```bash
~/bin/herdr-task-worktree remove \
  --path /absolute/home/.local/state/herdr-tasks/task/worktrees/branch [--delete-branch]
```

消すときも同じ範囲に限る。そのパスが worktree の先頭で、git が linked worktree と
して挙げるものだけを `git worktree remove` (`--force` なし) で消す。未コミットの変更や
未追跡のファイルがあれば git が拒む。元リポジトリは引数ではなく git から得る。
`--delete-branch` は `git branch -d` なので、未マージのブランチは残してそう告げる
(GitHub で squash マージしたものも未マージ扱いになる)。

```bash
~/bin/herdr-task-worktree fetch --repo /absolute/repo
```

coordinator はタスクディレクトリで動くので、サンドボックスの中からは元リポジトリの
`.git` に書けず `git fetch` が失敗する。`fetch` は `git -C <repo> fetch --prune origin`
だけを、他の引数を受け付けずに実行する。

どれもサンドボックスの `excludedCommands` に入っているので、単独のコマンドとして
呼ぶと外で実行される。外で git を動かすので、サンドボックスから書ける場所
(拡張が `PI_SANDBOX_WRITABLE` で渡す) にあるリポジトリには、git を呼ぶ前に
拒否する。そこにある hooks や設定は、サンドボックスの中から仕込めるため。ただし実体はこのチェックアウトにあるので、dotfiles で起動した pi
からは外に出せない (書き換えられるファイルを外で実行しないため)。

自作の extension を足したら各ホストで `bin/setup-pi.sh` を流す (devbox は起動時)。
既に張ってあるものの変更だけなら pi で `/reload` する。
