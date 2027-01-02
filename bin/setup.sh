#!/bin/bash

ROOT=$(dirname "${BASH_SOURCE}")
cd ${ROOT}
ROOT=$(pwd)

ln -s ${ROOT}/../gitconfig ~/.gitconfig
ln -s ${ROOT}/../tmux.conf ~/.tmux.conf
ln -s ${ROOT}/../tmuxline.conf ~/.tmuxline.conf
ln -s ${ROOT}/../bash_aliases ~/.bash_aliases
ln -s ${ROOT}/../spaceshiprc.zsh ~/.spaceshiprc.zsh

# herdr は設定ファイルを 1 本しか読まず include も無いので、ホストごとに
# 完全な設定を置いて symlink を張り分ける。該当ファイルが無いホストは
# 共通の config.toml へ落とす。
mkdir -p ~/.config/herdr
HERDR_CONFIG=${ROOT}/../herdr/config.$(hostname -s).toml
if [[ ! -f ${HERDR_CONFIG} ]]; then
    HERDR_CONFIG=${ROOT}/../herdr/config.toml
fi
ln -sfn ${HERDR_CONFIG} ~/.config/herdr/config.toml

# herdr-navigator を Agent 一覧で開くカスタムキーから呼ぶラッパー。
# herdr はログインシェルを経由せず起動されることがあり、その場合 ~/bin が
# PATH に無いので、設定側はこのリンクを $HOME から絶対指定する。
mkdir -p ~/bin
ln -sfn ${ROOT}/herdr-navigator-agents ~/bin/herdr-navigator-agents

# タブ名を今いるディレクトリ名に変える。タブ名は cd に追従させていないので、
# 合わせたいときに手で呼ぶ。
ln -sfn ${ROOT}/herdr-tab-here ~/bin/herdr-tab-here
ln -sfn ${ROOT}/nemesis-console ~/bin/nemesis-console
ln -sfn "${ROOT}/penelope-memory" ~/bin/penelope-memory
if [[ $(hostname -s) == boucherie ]]; then
    ln -sfn "${ROOT}/devbox-llm" ~/bin/devbox-llm
fi

# herdr-tasks スキルの役割ごとのモデルの上書き。スキルの既定より優先され、
# タスクの TASK.md の実行環境欄に書いたモデルがさらに優先される。
# スキルはこのファイルを読むだけなので symlink でよい。
mkdir -p ~/.config/herdr-tasks
ln -sfn ${ROOT}/../herdr-tasks/models ~/.config/herdr-tasks/models

# herdr プラグインの設定。置き場所は herdr が決めるので config-dir に聞く
# (README に「他の場所のファイルは無視される」と明記されている)。
# プラグインは設定を読むだけで書き戻さないので、hunk 本体のような merge では
# なく symlink でよい。
# config-dir はプラグインが link される前でもパスを返す。devbox の
# entrypoint.sh はこのスクリプトの後で `herdr plugin link` するので、
# その性質に頼っている。
if ! command -v herdr > /dev/null; then
    echo "herdr が無いのでプラグイン設定のリンクをスキップした" >&2
else
    for plugin_config in ${ROOT}/../herdr/plugins/*/config.toml; do
        [[ -f ${plugin_config} ]] || continue
        plugin_id=$(basename "$(dirname "${plugin_config}")")
        config_dir=$(herdr plugin config-dir "${plugin_id}") || continue
        mkdir -p "${config_dir}"
        ln -sfn "${plugin_config}" "${config_dir}/config.toml"
    done
fi

# herdr のエージェント連携 (サイドバーに実行状態を出すためのフック)。
# フック本体と各エージェントの設定ファイルへの登録を herdr 自身が行う。
# 冪等なので毎回流してよい。対象が全部入っているホストは無いので
# (opencode が無ければ install は失敗する)、1 つずつ実行して警告だけ出す。
# `herdr integration status` で現状を確認できる。
# 対応エージェントは他にもあるが、常用するものだけ入れる。pi の分は
# ~/.pi/agent/extensions/ にファイルを 1 つ置く (moshi-hook も同じ場所に置く)
# ので、あのディレクトリは symlink にしない。
if ! command -v herdr > /dev/null; then
    echo "herdr が無いので integration のセットアップをスキップした" >&2
else
    for target in claude codex opencode pi; do
        herdr integration install ${target} || \
            echo "herdr integration install ${target} に失敗した (${target} が未インストール?)" >&2
    done
fi

# Codex のカスタムテーマ。組み込みに無いもの (Tokyo Night と Lab Fox) を張る。
# ディレクトリごと張らず、/theme などで追加した手元のテーマは残す。
mkdir -p ~/.codex/themes
for theme in ${ROOT}/../codex/themes/*.tmTheme; do
    ln -sfn ${theme} ~/.codex/themes/$(basename ${theme})
done

# merge-toml-config.py は tomllib (Python 3.11 以降) を使う。macOS 同梱の
# python3 は 3.9 で tomllib が無いので、そのときは更新をスキップして先へ進む。
has_tomllib() {
    command -v python3 > /dev/null && python3 -c 'import tomllib' 2> /dev/null
}

# config.toml は Codex 自身も書き戻すため、symlink ではなくテーマだけを
# 更新する。model や MCP、権限など、追跡していない手元の設定とコメントは
# そのまま残す。優先順は共通 < ホスト別。
CODEX_SETTINGS=~/.codex/config.toml
CODEX_HOST_SETTINGS=${ROOT}/../codex/config.$(hostname -s).toml
if [[ ! -f ${CODEX_HOST_SETTINGS} ]]; then
    CODEX_HOST_SETTINGS=${ROOT}/../codex/config.toml
fi
if ! has_tomllib; then
    echo "python3 で tomllib が使えないので ${CODEX_SETTINGS} の更新をスキップした" >&2
else
    python3 ${ROOT}/merge-toml-config.py \
        ${CODEX_SETTINGS} \
        ${ROOT}/../codex/config.toml \
        ${CODEX_HOST_SETTINGS}
fi

# pi の denyRead は存在するパスだけに効く。
if [[ -L ~/memories ]]; then
    echo '~/memories がシンボリックリンクなのでセットアップを中止した' >&2
    exit 1
fi
mkdir -p -m 700 ~/memories || exit 1
chmod 700 ~/memories || exit 1

# pi coding agent の設定とパッケージ。中身は setup-pi.sh を参照。
bash ${ROOT}/setup-pi.sh

# 導入済みの Antigravity CLI に設定を適用し、Herdr のフックを登録する。
bash "${ROOT}/setup-antigravity-settings.sh" || \
    echo "Antigravity CLI の設定に失敗した" >&2

# Moshi (端末アプリ) のエージェント連携。登録先は herdr と同じく各エージェント
# の設定ファイル (~/.claude/settings.json など) で、両方のフックが並んで入る。
# どのエージェントに入れるかは moshi-hook が自分で見て決めるので、こちらは
# 対象を並べない。冪等なので毎回流してよい。
# ペアリングしていないホストには何も入れないよう ~/.config/moshi の有無で
# 判断する。ペアリング自体は手作業で 1 回だけ (devbox/entrypoint.sh に手順)。
# Codex の config.toml のマージより後に置く。daemon_auto_start を先に切って
# おかないと、install が切るかどうかを対話で聞いてくる。
if command -v moshi-hook > /dev/null && [[ -d ~/.config/moshi ]]; then
    moshi-hook install || echo "moshi-hook install に失敗した" >&2
fi

# hunk の設定。config.toml は hunk 自身も表示設定 (レイアウトや行番号) を
# 書き戻すため、Codex と同じくリポジトリで持っているキーだけを更新する。
# テーマはどれも組み込みなので、張るファイルは無い。優先順は共通 < ホスト別。
HUNK_SETTINGS=~/.config/hunk/config.toml
HUNK_HOST_SETTINGS=${ROOT}/../hunk/config.$(hostname -s).toml
if [[ ! -f ${HUNK_HOST_SETTINGS} ]]; then
    HUNK_HOST_SETTINGS=${ROOT}/../hunk/config.toml
fi
if ! has_tomllib; then
    echo "python3 で tomllib が使えないので ${HUNK_SETTINGS} の更新をスキップした" >&2
else
    python3 ${ROOT}/merge-toml-config.py \
        ${HUNK_SETTINGS} \
        ${ROOT}/../hunk/config.toml \
        ${HUNK_HOST_SETTINGS}
fi

# Ghostty (端末アプリ) の設定。Ghostty は設定ファイルを書き戻さないので
# symlink でよい。GUI アプリなので macOS だけ。読み込み先は
# ~/Library/Application Support/com.mitchellh.ghostty/config
# (XDG 側の ~/.config/ghostty/config も読むが、既存の設定がこちらにある)。
if [[ "$(uname)" == "Darwin" ]]; then
    GHOSTTY_DIR="${HOME}/Library/Application Support/com.mitchellh.ghostty"
    GHOSTTY_CONFIG=${ROOT}/../ghostty/config.$(hostname -s)
    if [[ ! -f ${GHOSTTY_CONFIG} ]]; then
        GHOSTTY_CONFIG=${ROOT}/../ghostty/config
    fi
    mkdir -p "${GHOSTTY_DIR}"
    ln -sfn "${GHOSTTY_CONFIG}" "${GHOSTTY_DIR}/config"
fi

# Rex のキー設定はクライアントではなく接続先のサーバーが読む。
rex_dir="${XDG_CONFIG_HOME:-$HOME/.config}/rex"
mkdir -p "$rex_dir"
if [[ ! -e "$rex_dir/init.lua" && ! -L "$rex_dir/init.lua" ]]; then
    ln -s "$ROOT/../rex/init.lua" "$rex_dir/init.lua"
elif [[ ! "$rex_dir/init.lua" -ef "$ROOT/../rex/init.lua" ]]; then
    echo "Rex: 既存の設定を残しました: $rex_dir/init.lua" >&2
fi

# Claude Code のカスタムテーマ。どのホストでも両方選べるように全部張る。
# 実際にどれを使うかは各ホストの ~/.claude/settings.json の theme で決める
# (このファイルは machine local で dotfiles 管理外)。
# ディレクトリごとではなくファイル単位で張るのは、/theme で作ったテーマが
# リポジトリに混ざらないようにするため。
mkdir -p ~/.claude/themes
for theme in ${ROOT}/../claude/themes/*.json; do
    ln -sfn ${theme} ~/.claude/themes/$(basename ${theme})
done

# statusline はテーマトークンの対象外なので、スクリプトが自前で色を出す。
# パレットは $CLAUDE_STATUSLINE_THEME で切り替える (themes/host.zsh で設定)。
# settings.json がこのパスを直接指しているため、名前は変えない。
ln -sfn ${ROOT}/../claude/statusline-command.sh ~/.claude/statusline-command.sh

# ユーザー指示。pi と共通の agents/AGENTS.md を張る (pi 側は bin/setup-pi.sh)。
# 手書きのファイルや他所へのリンクは上書きしない。
if [[ ! -e ~/.claude/CLAUDE.md && ! -L ~/.claude/CLAUDE.md ]] || \
        [[ -L ~/.claude/CLAUDE.md && $(readlink ~/.claude/CLAUDE.md) == "${ROOT}/../agents/AGENTS.md" ]]; then
    ln -sfn ${ROOT}/../agents/AGENTS.md ~/.claude/CLAUDE.md
else
    echo "~/.claude/CLAUDE.md は既存のユーザー指示なのでリンクをスキップした" >&2
fi

# settings.json の hooks が呼ぶスクリプト。statusline と同じく、settings.json が
# ~/.claude/hooks/ のパスを直接指しているので、名前は変えない。
mkdir -p ~/.claude/hooks
for hook in ${ROOT}/../claude/hooks/*.sh; do
    ln -sfn ${hook} ~/.claude/hooks/$(basename ${hook})
done

# settings.json は Claude Code 自身が /model や /theme や auto モードの初回
# ダイアログで書き戻すので、symlink にするとリポジトリが常に汚れる。かわりに
# リポジトリ側の値をマージして流し込む。jq の * は再帰的に重ねるので、
# 追跡していないキー (認証まわりや、上の herdr integration が書き込む
# hooks など) は手元の値がそのまま残る。
# 引数の順に後ろが勝つ: 手元 < 共通 < ホスト別。model は追跡しないので
# /model での切り替えがここで巻き戻ることはない。
# hooks だけは配列を置き換えずに足し合わせる (merge-claude-settings.jq を参照)。
CLAUDE_SETTINGS=~/.claude/settings.json
CLAUDE_HOST_SETTINGS=${ROOT}/../claude/settings.$(hostname -s).json
if [[ ! -f ${CLAUDE_HOST_SETTINGS} ]]; then
    # 該当ホストが無ければ共通ファイルをもう一度重ねる。同じ値なので結果は
    # 変わらず、jq に渡す引数の数を揃えられる (herdr と同じ落とし方)。
    CLAUDE_HOST_SETTINGS=${ROOT}/../claude/settings.json
fi
if ! command -v jq > /dev/null; then
    echo "jq が無いので ${CLAUDE_SETTINGS} のマージをスキップした" >&2
else
    [[ -f ${CLAUDE_SETTINGS} ]] || echo '{}' > ${CLAUDE_SETTINGS}
    jq -s -f ${ROOT}/merge-claude-settings.jq \
        ${CLAUDE_SETTINGS} \
        ${ROOT}/../claude/settings.json \
        ${CLAUDE_HOST_SETTINGS} \
        > ${CLAUDE_SETTINGS}.tmp && mv -f ${CLAUDE_SETTINGS}.tmp ${CLAUDE_SETTINGS}
fi

if ! grep github.com ~/.ssh/known_hosts > /dev/null; then
cat <<EOF > ~/.ssh/known_hosts
# github.com:22 SSH-2.0-babeld-439edbdb
github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl
# github.com:22 SSH-2.0-babeld-439edbdb
github.com ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQCj7ndNxQowgcQnjshcLrqPEiiphnt+VTTvDP6mHBL9j1aNUkY4Ue1gvwnGLVlOhGeYrnZaMgRK6+PKCUXaDbC7qtbW8gIkhL7aGCsOr/C56SJMy/BCZfxd1nWzAOxSDPgVsmerOBYfNqltV9/hWCqBywINIR+5dIg6JTJ72pcEpEjcYgXkE2YEFXV1JHnsKgbLWNlhScqb2UmyRkQyytRLtL+38TGxkxCflmO+5Z8CSSNY7GidjMIZ7Q4zMjA2n1nGrlTDkzwDCsw+wqFPGQA179cnfGWOWRVruj16z6XyvxvjJwbz0wQZ75XK5tKSb7FNyeIEs4TT4jk+S4dhPeAUC5y+bDYirYgM4GC7uEnztnZyaVWQ7B381AK4Qdrwt51ZqExKbQpTUNn+EjqoTwvqNj4kqx5QUCI0ThS/YkOxJCXmPUWZbhjpCg56i+2aB6CmK2JGhn57K5mj0MNdBXA4/WnwH6XoPWJzK5Nyu2zB3nAZp+S5hpQs+p1vN1/wsjk=
# github.com:22 SSH-2.0-babeld-439edbdb
github.com ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg=
# github.com:22 SSH-2.0-babeld-439edbdb
# github.com:22 SSH-2.0-babeld-439edbdb
EOF
fi

ln -s ${ROOT}/../sshconfig ~/.ssh/config

if [[ -f /usr/bin/batcat ]];then
    mkdir -p ~/bin
    ln -s /usr/bin/batcat ~/bin/bat
fi

# macOS には本物の pbcopy があるので Linux だけ。OSC 52 でホスト端末の
# クリップボードへ送る実装で、mosh / ssh 越しのコンテナから使う。
if [[ "$(uname)" == "Linux" ]]; then
    mkdir -p ~/bin
    ln -sfn ${ROOT}/pbcopy ~/bin/pbcopy
fi

bash ${ROOT}/setup-vim.sh
bash ${ROOT}/setup-zsh.sh

bash "${ROOT}/setup-penelope-grant.sh" || \
    echo "warning: penelope-grant の導入に失敗した" >&2

# エージェントのスキル。~/.agents/skills と ~/.claude/skills の両方へ張る。
# 衝突を見つけると 1 つも張らずに中止する作りなので、別のスキルツリー
# (yuanying/skills など) と名前がぶつかっているとここで止まる。setup.sh 全体は
# 続行させ、理由だけ出す。
bash ${ROOT}/setup-skills.sh || \
    echo "スキルのリンクをスキップした (bash ${ROOT}/setup-skills.sh で理由が出る)" >&2
