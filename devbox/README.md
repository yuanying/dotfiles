# A Docker image for my development environment

This used to be `yuanying/devbox`, a repository of its own. It lives here now
because every change to it needed a matching change to the dotfiles anyway —
`entrypoint.sh` clones this same repository into the container and runs
`bin/setup.sh`, and the herdr plugin versions pinned in the `Dockerfile` are
what `bin/mac/setup-packages.sh` installs on a Mac.

```
$ git clone https://github.com/yuanying/dotfiles && cd dotfiles/devbox
$ make image        # CPU; `make cuda` and `make rocm` for the GPU variants
$ ./start-daemon --local
```

The build context is this directory, so nothing outside it goes into the image.

## Choosing a devbox image

`make image`, `make cuda` and `make rocm` build locally; they do not push.
Right after building, use `./start-daemon --local`, `./start-cuda --local`
or `./start-rocm --local` to run the separate `devbox-local` tag without
pulling. For a new workspace use `./scripts/run-workspace.sh 10 --local`
(`DEV_BOX_TAG` selects the variant, default `rocm`).

Without `--local`, new containers require a reviewed manifest digest in
`digests/{amd64,cuda,rocm}`. They get the Docker socket and home files, so
moving a registry tag must not change what runs. Missing pins stop startup.

To set or refresh a pin after publishing, run the first command from here
with registry access. It records the top-level digest of `:latest` via
Buildx. **Before starting or committing**, compare its output with the
second command on a trusted host that already runs the intended image:

```sh
./scripts/update-digest.sh cuda  # or rocm / amd64
docker image inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "$(docker inspect --format '{{.Image}}' devbox)"
```

Require an exact `repository@sha256:…` match. If there is none (e.g. a
local build), verify against the trusted push output instead, or discard
the change. Do not trust the registry alone. Commit the verified pin;
these plain digest files are outside Renovate's update rules.

## Antigravity CLI

The main image includes Google's `agy` at `/usr/local/bin/agy`. Run it once to
sign in; neither image builds nor container startup authenticate or install it
into your home directory. Update the image to get the pinned version in the
Dockerfile. If you previously installed `~/.local/bin/agy` by hand, it can take
precedence on your shell's `PATH`; use `/usr/local/bin/agy` to select the image's
copy explicitly.

## Publishing HTTP servers

`proxy/` puts an HTTP server running in the container on
`https://<name>.<zone>` behind a GitHub login, driven by one declaration file
per host — anietta publishes into `oeilvert.dev`, boucherie into
`poissonnerie.dev`. One process handles TLS, the login and the proxying;
certificates come from Let's Encrypt and renew themselves, and the only thing
outside the devbox is a wildcard DNS record. `entrypoint.sh` starts it on boot
and skips it silently when the host declares nothing, so it is not something
the container depends on. See `proxy/README.md`, and `docs/adr/0004` to `0008`
for why it is built the way it is.

## SSH host keys

The image carries no host keys. Each container keeps its own on the host, in
`/var/lib/devbox/ssh/<container name>` — `devbox` for the start scripts,
`<hostname>-<segment>` for `scripts/run-workspace.sh` — mounted at
`/etc/ssh/host-keys`. `entrypoint.sh` makes whichever key is missing on the
first start and reuses it from then on, so a container recreated from a new
image keeps its keys, and no two containers share them. The directory is
root's and lies outside `$HOME`, so the copies of `~/.ssh` that
`run-workspace.sh` makes never carry it.

To keep the keys a container already has, and with them every client's
`known_hosts`, copy them out before switching to an image without them:

```
$ sudo mkdir -p -m 700 /var/lib/devbox/ssh/devbox
$ docker exec devbox sudo sh -c 'cd /etc/ssh && tar -c ssh_host_*' | sudo tar -C /var/lib/devbox/ssh/devbox -x
```

To give a container new keys, remove its directory and recreate it.

## SSH agent

The container has no systemd, so nothing starts an ssh-agent for you.
`zsh.d/12_ssh_agent.zsh` does: on Linux, a shell that cannot reach an agent
uses the one at `~/.ssh/agent/agent.sock`, starting it if it is not running.
Every shell shares that one agent, and it outlives the shell that started it.
An agent that is already reachable — one forwarded from a Mac with `ssh -A` —
is left in place.

When it starts the agent, it also loads the GitHub key: the first of the
default `~/.ssh/id_*` that exists, which is the one ssh tries first for
`github.com`. So the key is there right after the container restarts. Only
that key is loaded, and it is the only key a host you forward the agent to can
use. A key with a passphrase is skipped rather than asked for. An agent that
was already running, or a forwarded one, is not touched.

`sshconfig` also sets `AddKeysToAgent yes` for `github.com` only, so if the
key is missing, the first `git fetch` puts the key GitHub accepted into the
agent.

- To use GitHub from a host you log in to, such as a Pod: `ssh -A <host>`.
- If the key is not loaded: `ssh -T git@github.com`, which loads only that
  key. `ssh-add` with no arguments works too, but loads every default key.
- To see what the agent holds: `ssh-add -l`.

## License

MIT — the rest of the dotfiles repository is Apache-2.0, so this directory
keeps its own `LICENSE`.
