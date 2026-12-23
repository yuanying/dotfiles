# 0014. Keep ithaca credentials out of dotfiles

- Date: 2026-12-22
- Status: Accepted

## Context

This repository is public. We want to share the connection settings for
the ithaca k3s cluster across workstations without granting access to anyone
who clones the repository. Other clusters already have a personal kubeconfig.
They must remain usable on hosts that cannot reach ithaca over SSH.

## Decision

Publish the server address and public CA certificate for ithaca, but no
token or private key, even encrypted. For local reads of ithaca, use the
operator's SSH access to request a short-lived, read-only token on demand.
If the request fails or the response lacks a usable token and expiry, return
no credential. Never fall back to a personal credential.

Keep the personal kubeconfig first. Do not make the public checkout the
default destination for new entries when the personal file is missing.

### Out of scope

The ithaca cluster administrator defines the service account's permissions.
The workstation prerequisites are in the connection guide.

## Consequences

Updating dotfiles does not distribute credentials. Each new kubectl process
that needs an ithaca token depends on SSH access as well as the API server.

## Alternatives considered

An encrypted long-lived token would still require distributing decryption
keys and replacing the token in Git on rotation. On-demand issuance reuses
the operator's SSH access instead.

## Related ADRs

None.

## References

- [yuanying/dotfiles](https://github.com/yuanying/dotfiles), public visibility checked 2026-12-22.
- `kubectl config --help`, loading order and write destination, checked 2026-12-22.
- `k3s kubectl create token --help`, requested and granted duration, checked on ithaca 2026-12-22.
- [Read the ithaca k3s cluster](../../kube/README.md) and [credential helper](../../bin/ithaca-credential), checked 2026-12-22.
- [Penelope console startup](https://github.com/yuanying/penelope/blob/v0.51.0/docs/console.md#起動) and [nemesis-console](../../bin/nemesis-console), checked 2026-12-23.

## Amendment: Nemesis console access

- Date: 2026-12-23

Opening the Nemesis console requires `pods/exec`. Keep the local token
read-only. Run the privileged command on ithaca over SSH with the operator's
sudo access. If SSH or sudo fails, stop rather than try local credentials.
