#!/usr/bin/env bats

load helpers

setup() {
    require zsh
    unset KUBECONFIG
    export ZDOTDIR="$BATS_TEST_TMPDIR"
    ln -s "${REPO}/zshenv" "$ZDOTDIR/.zshenv"
    mkdir "$ZDOTDIR/.kube"
}

@test "a new shell adds ithaca without changing the current context" {
    require kubectl
    cat > "$ZDOTDIR/.kube/config" <<'EOF'
apiVersion: v1
kind: Config
current-context: local
contexts:
- name: local
  context: {cluster: local}
EOF
    local configs
    configs=$(HOME="$ZDOTDIR" zsh -c 'print -r -- "$KUBECONFIG"')
    [ -n "$configs" ]
    run env KUBECONFIG="$configs" kubectl config get-contexts -o name
    [ "$status" -eq 0 ]
    [ "$output" = $'ithaca\nlocal' ]
    run env KUBECONFIG="$configs" kubectl config current-context
    [ "$output" = local ]
}

@test "a shell with no personal config does not make the public checkout kubectl's write target" {
    run env HOME="$ZDOTDIR" zsh -c 'print -r -- "$KUBECONFIG"'
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "a shell with an explicit kubeconfig keeps it isolated" {
    touch "$ZDOTDIR/.kube/config"
    run env HOME="$ZDOTDIR" KUBECONFIG=/custom zsh -c 'print -r -- "$KUBECONFIG"'
    [ "$status" -eq 0 ]
    [ "$output" = /custom ]
}
