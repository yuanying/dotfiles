#!/bin/bash
set -eu

# devbox の起動中にも実行するので、認証の問い合わせを待たない。
exec </dev/null
export GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND='ssh -o BatchMode=yes'

repo=github.com/yuanying/penelope-grant
pin=$(cat "$(dirname "$0")/penelope-grant.sha")
if [[ ! "$pin" =~ ^[0-9a-f]{40}$ ]]; then
    echo 'penelope-grant.sha には 40 桁のコミット SHA が必要' >&2
    exit 1
fi

find_checkout() {
    local root
    while IFS= read -r root; do
        [[ -n "$root" && -e "$root/$repo/.git" ]] || continue
        printf '%s\n' "$root/$repo"
        return 0
    done <<< "$roots"
    return 1
}

host=$(hostname -s)
if [[ "$host" == boucherie ]]; then
    # pi は起動時に存在しない denyRead のパスを除く。鍵を作る前に用意する。
    ca="$HOME/.config/penelope-grant/ca"
    [[ ! -L "$ca" ]] || exit 1
    mkdir -p -m 700 "$ca"
    chmod 700 "$ca"

    # ghq はエージェントの作業用。署名用には別の checkout を使う。
    checkout="$HOME/.local/lib/penelope-grant/penelope-grant"
    if [[ ! -d "$checkout/.git" ]]; then
        git clone "https://$repo.git" "$checkout"
    fi
else
    roots=$(ghq root --all)
    if ! checkout=$(find_checkout); then
        ghq get "$repo"
        checkout=$(find_checkout)
    fi
fi
cd "$checkout"

dirty=$(git status --porcelain --untracked-files=all --ignore-submodules=none)
if [[ -n "$dirty" ]]; then
    echo "$checkout に手元の変更があるため切り替えない" >&2
    exit 1
fi
if branch=$(git symbolic-ref -q HEAD); then
    default=$(git symbolic-ref refs/remotes/origin/HEAD)
    if [[ "$branch" != "refs/heads/${default#refs/remotes/origin/}" ]]; then
        echo "$checkout は既定ブランチでないため切り替えない" >&2
        exit 1
    fi
fi

# 署名用 CLI は本人が確認したコミットだけを使い、最新の版には追従しない。
if ! git cat-file -e "$pin" 2>/dev/null; then
    git fetch --no-tags --no-recurse-submodules origin "$pin"
fi
[[ $(git cat-file -t "$pin") == commit ]] || exit 1
git checkout --no-recurse-submodules --detach "$pin"
[[ $(git rev-parse HEAD) == "$pin" ]] || exit 1
make build
binary="$checkout/bin/penelope-grant"
[[ -f "$binary" && -x "$binary" ]] || exit 1
mkdir -p "$HOME/bin"
ln -sfn "$binary" "$HOME/bin/penelope-grant"
