# Read the ithaca k3s cluster

You need `kubectl`, `jq`, and SSH access to `yuanying@ithaca.fraction.lan`
without a prompt. The host must allow `sudo -n k3s kubectl`. The cluster
must have the read-only `kube-system/infra-auditor` service account.

With the dotfiles symlinks in place, open a new zsh or run
`source ~/.zshenv`. Keep your existing `~/.kube/config`. If that file exists
and `KUBECONFIG` is empty or unset, zsh adds ithaca after your personal
config. Your current context stays the same.

```sh
kubectl config get-contexts
kubectl --context=ithaca get nodes
```

If you use a custom `KUBECONFIG` or have no personal config, run this from
the checkout root instead:

```sh
kubectl --kubeconfig=kube/ithaca.yaml --context=ithaca get nodes
```

Only requests to ithaca need SSH. The [credential helper](../bin/ithaca-credential)
requests a one-hour token and passes the expiry set by the server to kubectl.
Do not run the helper directly. It prints the token on success.

This checkout is public. To edit personal credentials, use
`kubectl --kubeconfig="$HOME/.kube/config" config …`. Without that flag,
kubectl edits existing entries in the file that defines them.
See [ADR-0014](../docs/adr/0014-keep-ithaca-credentials-out-of-dotfiles.md).

## Open the Nemesis console

The local `ithaca` context is read-only and cannot run `kubectl exec`.
Run [nemesis-console](../bin/nemesis-console) in a terminal from the checkout
root instead:

```sh
bin/nemesis-console
```

The command connects to `yuanying@ithaca.fraction.lan` over SSH and runs
`sudo k3s kubectl` on ithaca. It does not use your local kubeconfig.

To run `nemesis-console` from any directory, link it into your path once
with `ln -s "$PWD/bin/nemesis-console" ~/bin/` from the checkout root.

- `/wake` wakes Nemesis if asleep.
- `/model` changes the model and reasoning effort for the daytime session only.
- `/quit` closes the console.
