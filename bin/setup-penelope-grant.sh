#!/bin/bash
set -eu

# devbox の起動中にも実行するので、認証の問い合わせを待たない。
exec </dev/null
export GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND='ssh -o BatchMode=yes'

repo=github.com/yuanying/penelope-grant
roots=$(ghq root --all)
find_checkout() {
    local root
    while IFS= read -r root; do
        [[ -n "$root" && -e "$root/$repo/.git" ]] || continue
        printf '%s\n' "$root/$repo"
        return 0
    done <<< "$roots"
    return 1
}

# 署名に使う道具なので、既存の checkout は本人が差分を確認してから
# 更新する。setup では取得済みのものを pull も fetch もしない。
if ! checkout=$(find_checkout); then
    ghq get "$repo"
    checkout=$(find_checkout)
fi

binary="$checkout/bin/penelope-grant"
if ! make -C "$checkout" build; then
    echo 'warning: penelope-grant のビルドに失敗した' >&2
fi
# 前回の実行ファイルでも、checkout と版が違えば CLI 自身が署名を断る。
[[ -f "$binary" && -x "$binary" ]] || exit 1
mkdir -p "$HOME/bin"
ln -sfn "$binary" "$HOME/bin/penelope-grant"
