# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

This directory builds a Docker-based personal development environment image. A single `Dockerfile` supports three compute backends (CPU, CUDA, ROCm) via `--build-arg BASE_IMAGE`.

Image registry: `registry.fraction.jp/yuanying/devbox`

It was `yuanying/devbox` until that repository was deprecated in favour of living
here. The move was made because the image and the dotfiles change together — the
container runs `bin/setup.sh` from the parent directory, and the Mac package
script reads the plugin versions pinned below. Paths outside `devbox/` in this
document are relative to the repository root.

## Build Commands

Run from this directory (the build context is `devbox/`, so nothing outside it
reaches the image):

```bash
make image   # CPU variant — $(UBUNTU_IMAGE)
make cuda    # NVIDIA CUDA variant — $(CUDA_IMAGE)
make rocm    # AMD ROCm variant — $(ROCM_IMAGE)
```

Base image tags are defined as `*_IMAGE` variables at the top of the `Makefile`.

## Running Containers

The launchers only run local images (`--pull=never`): a missing build must not
silently give a registry image access to home files and the Docker socket.
To use a registry image, verify its digest independently, pull by digest and tag it locally.

```bash
./start-daemon          # AMD64 CPU container as daemon
./start-cuda            # CUDA GPU container
./start-rocm            # ROCm GPU container
./scripts/run-workspace.sh  # Ephemeral isolated workspace
```

`start-cuda` (boucherie, on poissonnerie) and `start-rocm` (anietta, on simone)
put the devbox on a Docker network called `v6net`, which has to exist first.
On both hosts it is a regied bridge that `net-fraction-private` declares and
creates, IPv4 only, and there is no `sdnet` (`docs/adr/0012` and its revision).
No Docker network is defined in this repository. The start line keeps IPv6 on
with the endpoint sysctl driver option and passes `DEVBOX_IP6_TOKEN` (`::151`
and `::153`); `entrypoint.sh` sets that token on `eth0` on every start, and the
address is the RA's prefix with it. The prefix is not written in this
repository.

## Apps Next to the Devbox

`apps/` runs web apps as containers of their own beside the devbox, declared per
host in `apps/compose.<hostname>.yaml`; `apps/README.md` covers operating them
and `docs/adr/0012` covers why. Two things constrain edits there. The images are
runtimes only — source, venvs and languages come from the `$HOME` mount — and
nothing a container runs may point back into this checkout, which is why each
entrypoint is copied into its image rather than mounted.

## Dockerfile Architecture

Multi-stage build with these named targets:

| Stage | Role |
|---|---|
| `base` | A toolchain and headers, for what compiles at runtime rather than during this build |
| `user_base` | Everything the user gets from apt, plus locale, sshd and the non-root user `yuanying` (UID 501); can be pushed independently |
| `golang_builder` | Compiles Go toolchain and tools |
| `docker_builder` | Extracts Docker CLI binaries |
| `node_builder` | Supplies the Node.js runtime |
| `herdr_navigator_builder` | Builds the Rust herdr-navigator plugin |
| `herdr_plugin_builder` | Builds herdr plugins into `/opt/herdr/plugins` |
| `main` | Final image combining all stages |

The `make` targets build both `user_base` and `main` in a single `docker build` invocation using multiple `--target` flags.

Where a package goes follows from that table: `base` gets it only if something has to compile
against it, `user_base` gets anything else installable with apt, and `main` is for tools apt does
not carry — toolchains, prebuilt binaries, plugin trees. Note that `user_base` builds on `base`, so
the compiler and headers `base` installs are still there for asdf-built languages and Nvim's
tree-sitter parsers; they are not listed twice. That is the only reason `base` still exists as a
separate stage — no build stage in this file starts from it any more, since the remaining ones
start from their own language images.

`user_base` installs in two apt calls with `etc/apt/apt.conf.d/01norecommend` copied between them.
The first list predates the file and depends on recommends — `less`, `xauth`, `gnupg`, `manpages`
and `ncurses-term` come in that way and nothing names them — while the applications in the second
list never wanted the recommends of podman and virtinst. Moving the copy changes the installed set.

## Key Included Tools

- **Editor**: Neovim (default `vi`/`vim`)
- **Shell**: Zsh with spaceship-prompt, syntax-highlighting, autosuggestions
- **Go**: gopls, goimports, ghq (installed with `@latest`)
- **Terminal**: herdr and Rex Server (prebuilt binaries). Rex starts on the first Rex SSH connection; no systemd service is needed.
- **Diff viewer**: hunk (prebuilt binary, extracted to `/opt/hunk`)
- **Phone integration**: moshi-hook (prebuilt binary; see below)
- **Node.js**: system-wide `node` / `npm` / `npx` / `corepack`, from `node_builder`
- **herdr plugins**: herdr-hunk-diff, herdr-navigator (see below)
- **Search**: ripgrep, ag, fd, fzf
- **Navigation**: zoxide (`z`; also feeds herdr-navigator's zoxide source)
- **K8s**: kubectx, kubens
- **Secrets**: sops, age (the tarball's `age-keygen` comes along, for making keys)
- **Version manager**: asdf

Pinned versions live in `ARG <NAME>_VERSION` declarations in the `Dockerfile`; do not hardcode
them anywhere else. That holds across the whole repository, not just this directory —
`bin/mac/setup-packages.sh` reads the ARGs it needs out of this file rather than repeating them.

## Herdr Plugins

Plugins are built in `herdr_plugin_builder`, one block per plugin, into
`/opt/herdr/plugins/<plugin id>` — the id being the `id` field of the plugin's `herdr-plugin.toml`.
The main stage copies that directory as a whole, and `entrypoint.sh` links every plugin it finds
there. herdr registers plugins under `~/.config/herdr`, which the host `$HOME` mount hides, which is
why linking happens at runtime rather than at build time.

To add a plugin, pin its version with a Renovate-annotated `ARG <NAME>_VERSION`, clone it at that
tag into `/opt/herdr/plugins/<plugin id>`, and run the build commands its manifest declares.
Nothing outside that block needs to change.

Three things to keep in mind:

- `herdr plugin link` does not run a plugin's build commands, so the tree in the image has to be
  built already. Plugin config and state live under `$HOME`, so the tree itself stays read-only.
- Plugins may vendor large binaries that this image already ships. herdr-hunk-diff, for instance,
  depends on the `hunkdiff` npm package (~500 MB, it bundles Bun) purely to obtain a hunk binary;
  it is dropped after the build except for its launcher (`node_modules/hunkdiff/bin/hunk.cjs`,
  which the plugin runs with node), and `HUNK_BIN_PATH` points that launcher at `/usr/local/bin/hunk`.
  herdr runs under an ssh session, and sshd gives a session only what `entrypoint.sh` passes to
  `SetEnv`, so `HUNK_BIN_PATH` is listed there as well as in the Dockerfile's `ENV`.
  The main stage then launches hunk through the plugin's own resolver and fails the build unless
  it reports `HUNK_VERSION`, so a plugin release that resolves hunk differently shows up there.
- `herdr_plugin_builder` is a Node stage because plugin manifests usually declare npm builds. A
  plugin on another toolchain gets its own stage and is copied in at the end of
  `herdr_plugin_builder`, so the main stage keeps copying `/opt/herdr/plugins` as one directory.
  herdr-navigator works this way: `herdr_navigator_builder` runs `cargo build --release`, then
  strips everything from `target/` except the binary the manifest invokes.

Keybindings are not part of the image. They live in `herdr/config*.toml`, which is per host and
has no include mechanism, so a binding has to be added to every one of those files.
herdr-navigator is bound to `prefix+t`; `prefix+a` opens it filtered to Agents.

Macs have no image to link from, so `bin/mac/setup-packages.sh` installs the same plugins from
GitHub. It does not repeat the versions: it seds the `ARG <NAME>_VERSION` it wants out of this
`Dockerfile` and passes it as `--ref v<version>`, so a Renovate bump here reaches the Mac on the
next run. Adding a plugin that a Mac should get too means adding a call there naming the new ARG.

herdr-hunk-diff is the one plugin not taken from its original author. It comes from
`yuanying/herdr-hunk-diff`, a fork adding `review.branch_scope` so a branch review can include
uncommitted and untracked files. Two things differ from the rule above: its tags are
`v<upstream>-fork.<N>` and therefore carry a `versioning=regex` in the annotation, and its install
directory keeps the upstream vendor prefix because that string is the plugin id — `entrypoint.sh`
links by it and the dotfiles keybindings name it. The fork releases itself when upstream does; this
repository is where that lands as a Renovate PR. To go back to upstream, restore the plain
annotation and clone URL and set the ARG to an upstream version — Renovate cannot make that hop
because the versioning scheme changes. The fork's FORK.md has the details.

## Moshi

`moshi-hook` is what the Moshi terminal app on the phone talks to: it registers hooks with the
agents installed here, serves a gateway on `127.0.0.1:24543`, and holds a WebSocket back to Moshi
for approvals, notifications and the in-app diff view. Three places share the work, split the way
the proxy and the herdr plugins are — the image carries the binary, `$HOME` carries the state.

- The `Dockerfile` installs the binary into `/usr/local/bin`, with the `moshi` symlink the upstream
  installer also makes. It is root-owned, so `moshi-hook update` cannot rewrite it; the pinned
  `ARG` is the only version there is, and it comes from a `custom` Renovate datasource because the
  binary ships from a CDN rather than GitHub releases.
- `entrypoint.sh` starts `moshi-hook serve` in the background before sshd. This container has no
  systemd, so `moshi-hook service install` is not an option and the daemon has to be started here.
- `bin/setup.sh` runs `moshi-hook install`, which writes the hook entries — for Claude Code into
  `~/.claude/settings.json`, next to the ones `herdr integration install` puts there. The Claude
  settings merge further down that script only overwrites keys the repository tracks, so neither
  installer's hooks are lost.
  `entrypoint.sh` runs that script under `setsid -w ... < /dev/null`: `moshi-hook install` asks
  questions when it has a terminal (whether to turn off Codex's `daemon_auto_start`), and under
  `docker run -t` nobody answers, so the start never reached sshd. Answer such questions by hand
  (`moshi-hook doctor --yes`, or `moshi-hook install` in a shell).

Pairing is the one step nothing here automates: it needs a token from the app
(Settings → Hooks) and is done once per box.

```bash
moshi-hook pair --token <token> --store file
moshi-hook install
```

`--store file` because the container has no keyring. What that writes lands in `~/.config/moshi`,
which is the host's `$HOME` and outlives the container. That directory is also the switch the two
runtime steps read: without it the daemon is not started and no hooks are installed, so a box that
never paired stays untouched — the same "no configuration, nothing happens" rule the proxy follows.
`moshi-hook status` reports whether the daemon is up and paired.

Two things follow from where the binaries sit. herdr is on the default `PATH` at
`/usr/local/bin/herdr`, so the daemon finds it and the `MOSHI_HERDR_PATH` override in Moshi's docs
is not needed here. And the gateway stays on the loopback interface: the app reaches it through the
SSH connection it already has, so it is not a service in `services.<hostname>.yaml`.

## Public HTTP Proxy

`proxy/` publishes HTTP servers running in the container on
`https://<name>.<zone>`, behind a GitHub login. `proxy/README.md` covers
operating it and `docs/adr/0004`–`0008` cover why; four things constrain edits
elsewhere in this directory.

`entrypoint.sh` calls `~/dotfiles/devbox/proxy/bin/devbox-proxy start` before
sshd takes the process over. It runs the copy under `$HOME`, not one baked into
the image, because the declaration file changes far more often than the image —
the same reasoning as the herdr plugin linking above. That call must stay before
the final `sshd` line, and its failure must stay non-fatal: with no certificate
or no declaration file for the host, the proxy starts nothing and the container
comes up regardless.

The proxy itself is Go, in `proxy/proxyd`, and is compiled on first start into
`~/.config/devbox-proxy/bin` rather than baked into the image — so that fixing
it stays a `git pull`, which it was for free when this was shell
(`docs/adr/0005`). The Go toolchain in this image is therefore load-bearing for
running the proxy, not only for editing Go.

yq and bats are pinned in the `Dockerfile` like everything else. The yq is the
Go one from `mikefarah/yq`; Ubuntu's `yq` package is a different program with a
different expression language and is not a substitute.

Nothing generated is checked in, and nothing secret is either: the GitHub
client secret and the two token-signing keys live in `~/.config/devbox-proxy` at
mode 600, and no Cloudflare credential exists anywhere on the box. The
declaration file is meant to be committed.

It is also no longer the whole configuration.
`~/.config/devbox-proxy/services.local.yaml` is merged over it and is not
committed anywhere: it adds viewers, overrides a port or an auth mode, and
publishes services the repository never mentions (`docs/adr/0009`). The
repository is public, and neither the people listed in it nor everything the box
runs needs to be.

So **`devbox-proxy check` is what answers "what is published and who can reach
it"**, not the declaration file. Anything reasoning about this configuration —
including the `devbox-publish` skill — has to go through it rather than reading
the YAML in this repository and concluding.

The keys are two because they are revoked separately (`docs/adr/0010`).
`session.key` signs browser sessions; `api.key` signs the bearer tokens a client
without a browser presents, and deleting it plus `devbox-proxy reload` retires
every one of those without signing anybody out of a browser. Tokens themselves
are never recorded — there is nothing to list and nothing to revoke
individually, which is the trade that record documents.

## Dependency Updates (Renovate)

Renovate keeps the pinned versions up to date. Configuration is in `renovate.json` at the
repository root, because that is the only place Renovate reads it from:

- Base images in `FROM` / `ARG BASE_IMAGE` are picked up by the built-in `dockerfile` manager.
- `ARG <NAME>_VERSION=` in the `Dockerfile` and `<NAME>_IMAGE :=` in the `Makefile` are picked up by
  custom regex managers, driven by a preceding `# renovate: datasource=... depName=...` comment.
  Their `managerFilePatterns` name these two files by their `devbox/` paths, so a file moved out of
  this directory stops being tracked. The `ARG` manager also reads `apps/*/Dockerfile`, whose base
  images the `dockerfile` manager picks up like the ones here.
- Ubuntu is intentionally held at 24.04 (disabled by a package rule).
- A tool with no release feed Renovate knows about gets a `customDatasources` entry in
  `renovate.json` and is named as `datasource=custom.<key>` in the annotation. moshi-hook ships from its own CDN, whose
  `hook/latest/version.txt` is read with `format: plain`. Antigravity CLI uses Google's Linux amd64 JSON
  manifest to update the version, build ID and SHA-512 together. The image build downloads the pinned
  artifact directly; it does not look up the latest manifest.

When adding a new pinned tool, follow the same annotation + `ARG` naming convention so Renovate
picks it up automatically. Validate changes from the repository root with:

```bash
npx --package renovate renovate-config-validator
npx --package renovate renovate --platform=local --dry-run=extract
```

The second command should report dependencies from both `devbox/Dockerfile` and
`devbox/Makefile`; use it to check that a new annotation matches.

## Container Runtime Notes

- Runs privileged with `SYS_PTRACE` capability
- Mounts host `$HOME` for persistence
- Mounts Docker socket for nested container access
- SSH daemon on port 3222; also exposes 8080, 9090, 60000–60010 UDP (mosh)
- `entrypoint.sh` hands a small set of variables to sshd via `SetEnv`, because `sudo` strips the
  image `ENV` and OpenSSH rebuilds the session environment. Processes that never go through a
  login shell — herdr, exec'd straight from mosh, and the hunk binary and Nvim it spawns — read
  these directly, so the dotfiles `zshrc` cannot supply them. Values live in exactly one place:
  `EDITOR` / `VISUAL` in the `Dockerfile`, and everything host-specific in the dotfiles' own
  `~/.zshrc.<hostname>`. Whatever that file exports is forwarded automatically — it is diffed
  against a pristine zsh, so adding a variable needs no image rebuild. Two things follow from
  that: sshd's arguments show up in `ps`, so anything that file exports becomes world-readable
  and secrets belong in `~/.zsh_private` instead; and a value containing whitespace is skipped,
  since `SetEnv` cannot represent it. `-o SetEnv` also honours only its first occurrence, which
  is why every variable goes into a single `-o`.
- sshd's host keys are not in the image (the `Dockerfile` deletes the ones `openssh-server`
  makes). Every script that starts a container mounts `/var/lib/devbox/ssh/<container name>` at
  `/etc/ssh/host-keys`, and `entrypoint.sh` makes the missing keys there and hands each to sshd
  with its own `-o HostKey=` (unlike `SetEnv`, repeated `HostKey` options add up). A new start
  script needs that mount, under a name no other container on the host uses.
- On first start, `entrypoint.sh` fetches SSH keys from GitHub, installs zsh plugins, and clones
  the dotfiles into `~/dotfiles`. That is this same repository, cloned from GitHub rather than
  copied out of the build context on purpose: the container's `$HOME` is the host's, so the working
  copy has to be the host's too, not a snapshot frozen at image build time.
