#!/bin/bash

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

brew install ripgrep
brew install fd
brew install mosh
# nvim の tree-sitter パーサーのビルドに CLI が要る。tree-sitter formula は
# ライブラリ (libtree-sitter) だけになったので CLI は別 formula で入れる。
brew install tree-sitter-cli
brew install gojq
# statusline-command.sh が jq を呼ぶ。gojq とは別物なので両方入れる。
brew install jq
# setup.sh が外部スキルの checkout を取得・再利用するのに使う。
brew install ghq
brew install herdr
# Rex.app と同梱の rex CLI。更新はアプリに任せる。
brew install --cask rex-app
# hunk 本体。hunkdiff プラグインは npm 側の hunk を同梱するので herdr 越しの
# 利用には不要だが、シェルから直接 hunk を叩く用途があるので単体でも入れる。
brew install hunk
# brew install は導入済みのフォーミュラを更新しないので、herdr と hunk は
# upgrade で最新に追従させる。バージョンは brew の formula が決めるため、
# devbox/Dockerfile のピンとの厳密な一致は求めない運用。
brew upgrade herdr hunk
# herdr のプラグイン (herdr-navigator など) はインストール時に
# ローカルで cargo build するため Rust ツールチェーンが必要。
brew install rust
# hunk プラグインのビルドが npm を回すので、asdf の node が無いホスト用の
# 保険として入れておく (devbox のイメージが system の node を持っているのと
# 同じ理由。PATH では asdf 側が勝つ)。
brew install node
# setup.sh が呼ぶ merge-toml-config.py は tomllib (Python 3.11 以降) を使うが、
# macOS 同梱の python3 は 3.9。他の formula の依存として入っているだけだと、
# brew uninstall の autoremove で消える (sshfs-mac を消したときに python@3.14
# ごと消えた) ので、明示的に入れておく。
brew install python
# frecency でディレクトリを覚える z コマンド。herdr-navigator の
# zoxide ソースがこの履歴を候補に使う。
brew install zoxide
# nvim (snacks.nvim) で画像を表示するときに identify を使う。
brew install imagemagick

# ルーター設定の秘密を sops + age で暗号化して git に置いている。復号は Mac の
# 手元でも走る。age の formula は age-keygen も持つ。バージョンは brew 任せ
# (ピンの正は devbox/Dockerfile の ARG で、あれは Linux イメージ用)。
brew install sops
brew install age

# sshfs は FUSE-T のものを使う。FUSE-T はカーネル拡張を使わず、手元に立てた
# NFS サーバーを macOS の NFS クライアントでマウントする。以前の gromgit/fuse
# tap の sshfs-mac は upstream で deprecated になり、macFUSE と組み合わせた
# sshfs 3.x はディレクトリを読んだ瞬間に assert で落ちた (cleanup-packages.sh
# が古いものを消す)。fuse-t は homebrew/cask 本体にあるが、fuse-t-sshfs は
# FUSE-T の tap にしか無く、brew は信頼していない tap の cask を読まない。
# どちらも pkg なので途中で sudo のパスワードを聞かれる。
#
# FUSE-T には iconv モジュールが無いので -o modules=iconv は使えない。
# マウント先のファイル名は NFC で、今の macOS はそのまま扱えるので要らない。
brew install --cask fuse-t
brew tap macos-fuse-t/homebrew-cask
brew trust macos-fuse-t/cask
brew install --cask macos-fuse-t/cask/fuse-t-sshfs

# font-hack-nerd-font は homebrew/cask 本体に移行済み。かつて要った
# homebrew/cask-fonts の tap は deprecated になり、叩くとエラーになるだけなの
# で張らない。
brew install --cask font-hack-nerd-font

# herdr のプラグイン本体。Linux 側は devbox イメージがビルド済みのツリーを
# 持っていて entrypoint.sh が link するが、Mac にはそれが無いので GitHub から
# 入れる。install はその場でプラグインのビルドコマンド (cargo / npm) を回すの
# で、上の rust と node が要る。
#
# バージョンは devbox/Dockerfile の ARG <NAME>_VERSION を正として読み出す。
# Renovate が追うのはあの ARG だけなので、ここに書き写すと必ず古くなる。
# Mac でもリポジトリごと clone するため、あのファイルは常に手元にある。
# hunk プラグインが upstream ではなく yuanying のフォークなのは devbox と同じ
# 理由 (branch review に未コミット・未追跡ファイルを含めるため)。
DEVBOX_DOCKERFILE=${ROOT}/../../devbox/Dockerfile

# 読めなければプラグインだけ古いバージョンで入る、では困るので落とす。
devbox_version() { # <ARG 名>
    local version
    version=$(sed -n "s/^ARG $1=\\(.*\\)/\\1/p" "${DEVBOX_DOCKERFILE}")
    if [[ -z ${version} ]]; then
        echo "${DEVBOX_DOCKERFILE} から ARG $1 が読めなかった" >&2
        return 1
    fi
    printf '%s' "${version}"
}

# pi coding agent。devbox と同じ版を npm で入れる (上の brew の node か、
# あれば asdf の node)。設定とパッケージは bin/setup-pi.sh が流す。
# 入れ直しは数十秒かかるので、版が合っていれば飛ばす。
if pi_version=$(devbox_version PI_VERSION); then
    if [[ "$(pi --version 2> /dev/null)" == "${pi_version}" ]]; then
        echo "pi は ${pi_version} 導入済み"
    else
        npm install -g --ignore-scripts @earendil-works/pi-coding-agent@${pi_version} || \
            echo "pi のインストールに失敗した" >&2
    fi
fi

# Antigravity CLI。本体だけを公式インストーラーで入れ、設定とフックは
# bin/setup.sh に任せる。Linux では devbox イメージに含まれる。
bash "${ROOT}/setup-antigravity.sh" || \
    echo "Antigravity CLI のインストールに失敗した" >&2

if ! command -v herdr > /dev/null; then
    echo "herdr が無いのでプラグインのインストールをスキップした" >&2
else
    # plugin list の行にはインストール時の ref が入っている:
    #   - <plugin id> (<名前>) enabled [github:<owner/repo>@v<version>]
    # ここから導入済みバージョンを取り出し、Dockerfile のピンと一致すれば
    # 飛ばす (入れ直すとビルドをやり直すため)。ずれていれば入れ直して追従する。
    herdr_plugins_installed=$(herdr plugin list)
    install_herdr_plugin() { # <owner/repo> <ARG 名> <plugin id>
        local version installed
        version=$(devbox_version "$2") || return
        installed=$(sed -n "s/^- $3 .*@v\\([^]]*\\)\\].*/\\1/p" \
            <<< "${herdr_plugins_installed}")
        if [[ ${installed} == "${version}" ]]; then
            echo "herdr plugin $3 は v${version} 導入済み"
            return
        fi
        if [[ -n ${installed} ]]; then
            # install に upgrade 相当は無いので、一度消してから入れ直す。
            herdr plugin uninstall "$3" || {
                echo "herdr plugin uninstall $3 に失敗した" >&2
                return
            }
        fi
        herdr plugin install "$1" --ref "v${version}" --yes || \
            echo "herdr plugin install $1 に失敗した" >&2
    }

    install_herdr_plugin yuanying/herdr-hunk-diff HERDR_HUNK_DIFF_VERSION jhochenbaum.hunkdiff
    install_herdr_plugin thanhdat77/herdr-navigator HERDR_NAVIGATOR_VERSION herdr-navigator
fi
