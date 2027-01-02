#!/usr/bin/env bats

load helpers

setup() {
    export HOME="$BATS_TEST_TMPDIR/home"
    export PATH="$BATS_TEST_TMPDIR:$PATH"
    export REMOTE="$BATS_TEST_TMPDIR/pod"
    export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
    export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
    export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
    unset GIT_SSH_COMMAND GIT_SSH_VARIANT
    mkdir "$HOME"
    MEMORY="$REPO/bin/penelope-memory"
    cat > "$BATS_TEST_TMPDIR/kubectl" <<'EOF'
#!/bin/bash
set -eu
touch "$HOME/kubectl"
if [[ $* == '--context=fraction create token -n kube-system infra-admin --duration=10m' ]]; then
    echo fake
    exit 0
fi
[[ ${*:1:11} == '--context=fraction --token=fake -n natsumi exec -i penelope-0 -c backend -- sh' ]]
[[ $# == 13 && ${12} == -c ]]
unset GIT_DIR GIT_WORK_TREE
exec sh -c "${13//\/memory/$REMOTE}"
EOF
    cat > "$BATS_TEST_TMPDIR/ssh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" > "$HOME/ssh.args"
EOF
    chmod +x "$BATS_TEST_TMPDIR/kubectl" "$BATS_TEST_TMPDIR/ssh"
}

commit_change() {
    git init -q "$REMOTE"
    echo original > "$REMOTE/note"
    git -C "$REMOTE" add note
    git -C "$REMOTE" commit -qm initial
    "$MEMORY" clone penelope
    cd "$HOME/memories/penelope"
    echo updated > note
    git commit -qam change
}

@test "a normal push after clone updates the Pod working tree" {
    commit_change
    git push origin HEAD
    [ "$(<"$REMOTE/note")" = updated ]
}

@test "push refuses a dirty Pod and preserves its uncommitted work" {
    commit_change
    echo draft > "$REMOTE/note"
    run git push origin HEAD
    [ "$status" -ne 0 ]
    [ "$(<"$REMOTE/note")" = draft ]
    [ "$(git -C "$REMOTE" show HEAD:note)" = original ]
}

@test "unknown residents and other repositories are rejected before connecting" {
    run "$MEMORY" clone unknown
    [ "$status" -eq 2 ]
    run "$MEMORY" unknown "git-upload-pack '/memory'"
    [ "$status" -eq 2 ]
    run "$MEMORY" penelope "git-receive-pack '/other'"
    [ "$status" -eq 2 ]
    run "$MEMORY" nemesis "git-upload-pack '/memory'; id"
    [ "$status" -eq 2 ]
    [ ! -e "$HOME/kubectl" ]
    [ ! -e "$HOME/ssh.args" ]
}

@test "nemesis sends one fixed shell command through SSH without a fraction token" {
    "$MEMORY" nemesis "git-upload-pack '/memory'"
    [ ! -e "$HOME/kubectl" ]
    args=$(<"$HOME/ssh.args")
    [[ $args == 'yuanying@ithaca.fraction.lan sudo -n k3s kubectl --context=default -n natsumi exec -i penelope-nemesis-0 -c backend -- sh -c '* ]]
    [[ $args == *"'umask 007"*"upload-pack /memory'" ]]
}
