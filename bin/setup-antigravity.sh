#!/bin/bash
set -euo pipefail

bin_dir="$HOME/.local/bin"
agy="$bin_dir/agy"

# 導入済みならネットワークに触らない。更新は公式 CLI の自動更新に任せる。
if [[ -f "$agy" && -x "$agy" ]]; then
    exit 0
fi
if [[ -e "$agy" || -L "$agy" ]]; then
    echo "$agy が存在しますが、実行可能なファイルではありません" >&2
    exit 1
fi

# 公式インストーラーはシェル設定にも PATH を追記する。zshrc は dotfiles
# への symlink で、既に ~/.local/bin を PATH に入れるため、一時 HOME で
# インストーラーを実行し、検証済みのバイナリだけを持ち帰る。
staging=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-agy.XXXXXXXX")
trap 'rm -rf -- "$staging"' EXIT
curl -fsSL --max-time 30 https://antigravity.google/cli/install.sh -o "$staging/install.sh"
HOME="$staging" ZDOTDIR="$staging" bash "$staging/install.sh"

mkdir -p "$bin_dir"
install -m 755 "$staging/.local/bin/agy" "$agy"
echo "Antigravity CLI を $agy にインストールしました"
