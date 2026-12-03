#!/bin/bash
set -euo pipefail

# 本体がないホストでは設定もフックも作らない。
command -v agy >/dev/null || exit 0

# Herdr は ~/.gemini/config/hooks.json を管理する。CLI の settings.json とは別。
if command -v herdr >/dev/null; then
    herdr integration install antigravity-cli || \
        echo "herdr integration install antigravity-cli に失敗した" >&2
fi

if ! command -v jq >/dev/null; then
    echo 'jq が無いので Antigravity CLI の設定をスキップした' >&2
    exit 0
fi

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
settings_dir="$HOME/.gemini/antigravity-cli"
settings="$settings_dir/settings.json"
host_settings="$ROOT/antigravity/settings.$(hostname -s).json"

# /config やワークスペースの信頼確認でも設定が書き戻されるので、symlink にしない。
# リポジトリが持つキーだけを更新する。優先順は手元 < 共通 < ホスト別。
inputs=()
if [[ -f "$settings" ]]; then inputs+=("$settings"); fi
inputs+=("$ROOT/antigravity/settings.json")
if [[ -f "$host_settings" ]]; then inputs+=("$host_settings"); fi

mkdir -p "$settings_dir"
tmp=$(mktemp "$settings_dir/.settings.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
# 読み取り許可には絶対パスを使う。既存の許可リストは置き換えず、追加する。
jq -s --arg home "$HOME" '
    ([.[].permissions.allow[]?] | map(sub("__HOME__"; $home)) | unique) as $allow
    | reduce .[] as $settings ({};
        if ($settings | type) == "object" then . * $settings
        else error("Antigravity CLI settings must be a JSON object") end)
    | .permissions.allow = $allow' "${inputs[@]}" > "$tmp"
mv -f "$tmp" "$settings"
