ZSH=$HOME/.zsh.d

if [[ -z "$KUBECONFIG" && -f "$HOME/.kube/config" ]]; then
    export KUBECONFIG="$HOME/.kube/config:${${(%):-%x}:A:h}/kube/ithaca.yaml"
fi

if [[ -f "$HOME/.cargo/env" ]]; then
    # export CARGO_HOME="$HOME/.cargo"
    # export RUSTUP_HOME="$HOME/.rustup"
    . "$HOME/.cargo/env"
fi
