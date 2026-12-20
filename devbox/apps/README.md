# Apps running next to the devbox

Web apps a host runs permanently, each in a container of its own beside the
devbox rather than in a terminal pane inside it. `compose.<hostname>.yaml`
declares what a host runs; a host without that file runs nothing here. Why it
is done this way is `docs/adr/0012`.

On boucherie:

| Container | Port | Source | After editing the source |
|---|---|---|---|
| `sd-webui` | 7860 | `~/src/github.com/yuanying/sd-webui-forge-neo` | `docker restart sd-webui` |
| `sd-viewer` | 8189 | `~/src/github.com/yuanying/sd-viewer` | `docker restart sd-viewer` — it is built again at every start |
| `tageditor` | 5173 | `~/src/github.com/iwaco/tageditor`, opening `~/src/github.com/yuanying/lora_datasets` | nothing — uvicorn and vite reload on their own |
| `lora-compare` | 8080 | `~/src/github.com/kohya-ss/sd-scripts/outputs/images` | nothing — nginx serves the files as they are |
| `natsumi-live2d` | 8080 | `~/src/github.com/yuanying/natsumi-live2d/web` (lora-compare's image) | nothing — nginx serves the files as they are |
| `lora-datasets` | 8765 | `~/src/github.com/yuanying/lora_datasets` | `docker restart lora-datasets` |
| `vmapi` | 8080 | the released image `ghcr.io/yuanying/vmapi` | — see [vmapi](#vmapi) |
| `glimmer` | 8000 | muse-inference with Glimmer 1.5 Vision | — see [switching LLMs](#switching-llms) |
| `gemma-ara` | 8080 | upstream llama.cpp CUDA server | — see [gemma-ara](#gemma-ara) |
| `kindle-win` | 8006 | the released image `dockurr/windows` | — see [kindle-win](#kindle-win) |

On anietta:

| Container | Port | Source | After editing the source |
|---|---|---|---|
| `llama-server` | 8082 | `~/src/github.com/Niko1221/Strata-v0.2.26` (Strata 0.2.26: `build-halo/strata`, `build-vision`, `.venv`, and `~/opt/strata-rocm`) | `docker restart llama-server` after a rebuild |

It serves Qwen3.8-Flash-Next as `qwen3.8-flash-next` with Strata 0.2.26
(`github.com/Niko1221/Strata`, `119f81f2e`), its default (`flash_next`)
engine built in the devbox for gfx1151 against AMD's TheRock ROCm 7.14.1 in
`~/opt/strata-rocm/install`, which the entrypoint puts ahead of the image's.
The checkout is a worktree of `~/src/github.com/Niko1221/Strata` detached at
that tag; the 0.2.4 checkout is still beside it. The model is the
abliterated IQ4_XS GGUF llama.cpp served
(`~/models/qwen3.8-flash-next/Qwen3.8-Flash-Next-Uncensored.i1-IQ4_XS.gguf`,
mradermacher's i1 quant of `orcarouter/Qwen3.8-Flash-Next-Uncensored`),
through the pack 0.2.4 made of it in
`~/models/strata-packs/orca-mradermacher-i1-iq4_xs` (0.2.26's `iq_pack.py`
writes it byte for byte the same), with the original model's MTP head in
`~/models/strata-mtp/rt`. How it was built, packed and measured is in
[llama-server/STRATA.md](llama-server/STRATA.md). Where it is published is
not in this repository: the `qwen38` entry in
`~/.config/devbox-proxy/services.local.yaml` (`docs/adr/0009`) forwards,
through `qwen38-proxy`, to `llama-server:8082`.

The settings are the ones measured in STRATA.md: 256K of context with an int8
KV cache, every expert (61 GiB) in the GPU's cache and read from the GGUF
through the file cache, 16,384-token prompt chunks, MTP and lookup drafting,
and docs/STRIX_HALO.md's fast switches, several of which round differently
from the engine's default path. Thinking is on unless a request turns it off
with `chat_template_kwargs.enable_thinking: false` or `reasoning_effort:
"none"`. Pictures go through the CPU reader.

**The CPU is capped.** It was measured, and runs, with every CPU's maximum
frequency lowered to 3 GHz (a sysfs write, not persisted: a reboot lifts it,
and `restart: always` then starts Strata uncapped). With a partial expert
cache and no cap its CPU pool drove the CPU to 98 °C within minutes. The cap
and its snapshot are kept outside this repository; restoring it is
`evox2-cpu-limit.py restore --snapshot <snapshot> --confirm-host-change`.

It is not llama.cpp's server. `/health` answers `ok` before the model is up;
`loaded: true` says it is.

What it does have: `/v1/models`, `/v1/chat/completions` (streaming with
usage, `logprobs` with `top_logprobs`, tools with `tool_choice` auto,
`required`, named or `none`, images), `/v1/messages`, `/v1/responses`,
`/props` and `/slots`. `logprobs` is new in 0.2.26 here: 0.2.4 ignored it.

### Going back

Each of these ran here before, and its files are still in place:

| Commit | What it serves |
|---|---|
| `9cfd058` | Qwen4-35B-A3B, soyaakinohara's Japanese fine-tune of the abliterated OpenUncensored, on Strata 0.2.26's Qwen4 engine ([llama-server/QWEN4.md](llama-server/QWEN4.md)) |
| `5a5591d` | Qwen4-35B-A3B, OpenUncensored's Q4_K_M, on halo-box's llama.cpp (the `llama-server/` image) |
| `a025f97` | Qwen3.8-Flash-Next, the same pack as now, on Strata 0.2.4 |
| `ef00aa7` | Qwen3.8-Flash-Next, the `yamz-labs/Qwen3.8-Flash-Next-EXL3-Yamz` pack, on Kyojin (`kyojin/`, [llama-server/KYOJIN-INFER.md](llama-server/KYOJIN-INFER.md)) |
| `4562c2f` | Qwen3.8-Flash-Next, the same IQ4_XS GGUF, on halo-box's llama.cpp (`~/src/github.com/halo-box/strix-prefill-opt`) |

To run one without touching the checkout:

```bash
git -C ~/dotfiles show a025f97:devbox/apps/compose.anietta.yaml |
    docker compose -f - --project-directory ~/dotfiles/devbox/apps up -d --build llama-server
```

with the commit wanted. To keep it, revert this change through a pull
request.

Except for Glimmer, the apps built from local Dockerfiles use the source, venvs and languages
under `$HOME`, mounted at the same path as in the devbox. All containers run
as the devbox user (UID 501, group `staff`). What the apps write belongs to the
same user as everything else, and when an app runs from a checkout, that is
the same checkout you edit in the devbox.

Each container is on `v6net` only, with IPv4 alone: `v6net` is the host's
regied bridge, which `net-fraction-private` declares and creates, and nothing
in the compose file keeps IPv6 on for the apps (`docs/adr/0012`). The host's
regied firewall keeps their ports closed to the LAN. The devbox is on `v6net`
too, so from the devbox the apps are `http://sd-webui:7860`,
`http://sd-viewer:8189` and `http://tageditor:5173`. That is also how proxyd,
which runs in the devbox, forwards to them, and `SDCTL_URL` in
`~/.zshrc.boucherie` points `sdctl` at the first one.

## Before the first start

- `v6net` exists and the devbox is on it — `net-fraction-private` makes the
  network, and `devbox/start-cuda` puts the devbox on it.
- The checkouts are ready to run as they would be in the devbox: the webui has
  its `venv/` (made by running `./webui-user.sh` from the devbox once and
  stopping it when it is up; `./webui.sh` alone misses the `COMMANDLINE_ARGS`
  that `webui-user.sh` exports, `--uv` among them), and
  tageditor has `backend/.venv` (`uv sync`) and `frontend/node_modules`
  (`npm install`), and lora_datasets has its `.venv` (`uv sync`). The
  containers only run what is there; they do not set it up.
- The NVIDIA container toolkit is installed on the host, as it already is for
  the devbox's `--gpus all`.
- On anietta, Kyojin is in `~/opt/kyojin` (the checkout with its extension
  built, and the venv) and the pack in
  `~/models/qwen3.8-flash-next-exl3-heretic2-4bpw-207cd22c`, and
  `~/.cache/kyojin/slots` exists for `--slot-save-path`, which does not make
  it.

## Operating

Run these from the devbox, which drives the host's Docker through the mounted
socket, or on the host itself. The compose file is found by host name:

```bash
docker compose -f ~/dotfiles/devbox/apps/compose.$(hostname -s).yaml up -d --build
```

That skips the two profiled LLMs. For the rest it builds the images and starts whatever is not running, and it is also how
a change to a `Dockerfile` or to the compose file takes effect. The project
name is fixed in the file, so it does not matter which checkout the command is
run from: a worktree used to try a change and `~/dotfiles` manage the same
containers. The checkout is read only while building; nothing a container runs
comes from it afterwards.

The builds run on the default bridge, with nothing special in the compose
file. On a regied host that bridge is `br-build`, which the declaration puts in
a firewall zone and jumelle routes back, so a build reaches the network and can
resolve names (`net-fraction-private`'s ADR 0004). Before that it was `docker0`,
which reached nothing outside, and the builds here carried `network: host`.

| To | Run |
|---|---|
| see what is running | `docker compose -f … ps` |
| follow a log | `docker logs -f sd-webui` |
| restart one | `docker restart sd-viewer` |
| stop and remove unprofiled containers | `docker compose -f … down` |

`restart: always` brings every container back after it exits, after a Docker
restart and after a reboot except for [kindle-win](#kindle-win) and the
[LLMs](#switching-llms). Only `down` (or `docker stop`) keeps one down.
The sd-webui "Restart" button exits the process, and the container restart
policy is what starts it again.

tageditor runs two processes, the API and the vite dev server. If either one
exits, the container exits with it and is restarted whole. A change to its
dependencies is installed from the devbox as usual (`uv add` / `npm install`)
and followed by `docker restart tageditor`.

## What is not in the checkouts any more

The arguments sd-webui starts with are in the compose file, not in the
checkout's `webui-user.sh`, which the container does not read. It listens on
every interface of its container with `--listen`; the `--server-name` that
made it reachable from outside the devbox has no purpose in a container.

sd-viewer reads the same `~/.config/sd-viewer/config.toml` as before. The
compose file overrides only the WebUI address, which inside the container is
the `sd-webui` container rather than `localhost`.

tageditor is given `TAGEDITOR_ALLOWED_HOSTS` so that vite accepts requests
addressed to its public name, which proxyd passes through unchanged.

tageditor opens the one directory its settings name (`dataset_root`), and
without them its page does not open. The settings are not in the checkout nor
under `~/.config`: they are written out in the compose file's `configs`, which
compose copies to `/etc/tageditor/config.toml` in the container when it
creates it, and `TAGEDITOR_CONFIG` points there. To open another directory,
change `dataset_root` there and make the container again with
`up -d --force-recreate tageditor`. A plain `up -d` does not see a change to
`configs` and leaves the container as it is, and `docker restart` keeps the
old copy too.

## lora-datasets

Build the frontend in the devbox with `npm install` and `npm run build` from
`lora_datasets/web`. The container serves `web/dist/` from that checkout
and does not include Node.js.

To enable tagging, set `[tagger].dir` in the checkout's `config.toml` to
`/home/yuanying/src/github.com/corkborg/wd14-tagger-standalone`. The
container uses that checkout's existing `.venv/bin/python`. The shared
home mount also includes `~/.cache/huggingface`. The image supplies
`/usr/bin/python3.12`, the tagger venv's interpreter. For GPU tagging,
Compose requests one NVIDIA GPU and the tagger venv supplies CUDA 12 and
cuDNN 9. Keep those libraries in the venv for `onnxruntime-gpu`.
Without a working NVIDIA runtime, the container cannot start, even if
tagging is disabled.

The UI makes local Git commits as the checkout owner (UID 501, GID 50).
Git reads `user.name` and `user.email` from the mounted `~/.gitconfig`.
The public route still requires GitHub login as `yuanying`. proxyd flushes
tagging progress events as it receives them.

## Switching LLMs

Run these **inside boucherie's devbox**, where both Docker and the servers'
internal DNS names are available. `bin/setup.sh` links `devbox-llm` into
`~/bin`; before setup use the checkout's `bin/devbox-llm` directly.

```bash
# From devbox/apps. Build each image once; never run up with both profiles.
docker compose -f compose.boucherie.yaml build glimmer
docker compose -f compose.boucherie.yaml build gemma-ara
# One-time migration if the old gemma-ara container still uses restart: always:
docker update --restart unless-stopped gemma-ara

devbox-llm switch glimmer
devbox-llm status
# Exercise model loading after a base image update: CLI --help alone does
# not load the exported AOTI libraries and misses glibc incompatibilities.
curl -fsS http://glimmer:8000/v1/models | jq -e 'any(.data[]; .id == "glimmer_1_5")'
docker port glimmer  # no host mappings
devbox-llm switch gemma-ara
devbox-llm stop  # release the GPU, keep both containers and images
```

Each has its own profile and `restart: unless-stopped`: a normal Compose
`up` starts neither, and a Docker restart brings back only the one left
running. Use the switcher, not `docker start` or a wildcard profile. Stop
any standalone copy before the first switch. Both routes stay registered;
the inactive one has no backend.

The switcher locks across checkouts, checks the target image and model files,
stops the previous server, waits for its GPU processes to disappear, and
starts only the target. Other GPU users are not stopped. It waits up to
180 seconds (`DEVBOX_LLM_TIMEOUT`) for the expected ID at `/v1/models`.
A failed switch stops the target and starts the previous container again.
Check `docker logs glimmer`, `docker logs gemma-ara` and `nvidia-smi` on
failure. Switching to the running server only checks readiness; to apply
a rebuild, stop it first and then switch back.

### Glimmer

The image contains the CUDA worker and tokenizer, not weights. Put the
SM120 NVFP4 Vision export of `Bzzimmy/Muse-Glimmer-1.5-30B-NVFP4-Uncensored`
(with the official assistant and vision projector) in
`~/model/muse-glimmer-uncensored/exports/cuda-nvfp4-text-vision/`:
`model.pte` with the vision encoder, `aoti_cuda_blob.ptd` and `pos_embed.bin`
from the same export. Only this directory is mounted, read-only.
The server detects vision from the encoder and position embeddings.
The OpenAI-compatible API is at `http://glimmer:8000/v1` inside the devbox
and [behind the proxy for Pi](../../pi/README.md#glimmer) elsewhere.

## gemma-ara

The server runs the Q4_K_M GGUF of
[`mradermacher/gemma-4-31B-it-ARA-heretic-GGUF`](https://huggingface.co/mradermacher/gemma-4-31B-it-ARA-heretic-GGUF/tree/1b49bbdcb3dfaa67cc4daced7da7d16552959f97).
The server also loads the Q8_0 multimodal projector
(`gemma-4-31B-it-ARA-heretic.mmproj-Q8_0.gguf`) from the same revision, so it
accepts image input. The Docker host must already have both readable GGUFs at
the `volumes.source` paths in Compose. Docker mounts only those files,
read-only, and fails if either is missing. It does not fetch or bake the model
into the image.

Compose builds upstream llama.cpp's CUDA `server` target from the Git commit
and base image digests in `compose.boucherie.yaml`. The build needs GitHub,
container registries and the upstream package repositories; the image pins
do not freeze upstream apt packages. It targets boucherie's RTX PRO 5000
Blackwell only. The server puts all layers on the GPU, with one 262144-token
slot and a Q8 KV cache. Allow about 33 GiB of free VRAM before starting it
(the projector adds about 1 GiB). A short smoke test verifies slot allocation,
not throughput with a full prompt.

From `devbox/apps`, build and start only this service; do not bring up or
recreate the other apps to test it:

```bash
compose=(docker compose -f compose.boucherie.yaml)
"${compose[@]}" --profile gemma-ara config --quiet
"${compose[@]}" build gemma-ara
devbox-llm switch gemma-ara
```

Check the server internally and from the devbox container that runs proxyd:

```bash
docker exec gemma-ara curl -fsS http://127.0.0.1:8080/health
docker exec gemma-ara curl -fsS --max-time 60 \
  -H 'Content-Type: application/json' \
  -d '{"model":"gemma-4-31b-it-ara-heretic","messages":[{"role":"user","content":"Reply with OK."}],"chat_template_kwargs":{"enable_thinking":false},"max_tokens":32}' \
  http://127.0.0.1:8080/v1/chat/completions |
  jq -e '.choices[0].message.content | strings | length > 0'
docker logs gemma-ara 2>&1 | grep 'n_slots = 1, n_ctx_slot = 262144'
docker exec devbox curl -fsS --max-time 5 http://gemma-ara:8080/health
docker port gemma-ara  # expect no host port mappings
```

Both health checks should return `{"status":"ok"}`. CUDA device and
layer-offload details are hidden at the default verbosity. To capture them
before publishing, temporarily recreate just this container with trace
logging, check for `using device CUDA0` and `offloaded 61/61 layers to GPU`,
then recreate it with the normal settings:

```bash
printf 'services:\n  gemma-ara:\n    environment:\n      LLAMA_ARG_LOG_VERBOSITY: "4"\n' |
  "${compose[@]}" -f - up -d --no-deps --no-build --wait --wait-timeout 180 gemma-ara
docker logs gemma-ara 2>&1 | grep -E 'using device CUDA|offloaded .* layers|n_slots = 1, n_ctx_slot = 262144'
"${compose[@]}" up -d --no-deps --no-build --wait --wait-timeout 180 gemma-ara
```

To remove just this container and free its VRAM, run
`"${compose[@]}" rm -sf gemma-ara` (not `down`). The GGUF and built image remain.

## vmapi

`vmapi` (`github.com/yuanying/vmapi`) is the VM API on boucherie's
`qemu:///system`, published as `https://vm.poissonnerie.dev` behind a login.
It differs from the other apps in two ways, both on purpose.

- **It is not built here.** It runs the image vmapi releases,
  `ghcr.io/yuanying/vmapi:<tag>`, pinned in the compose file. Renovate's
  compose manager proposes new tags as pull requests.
- **It does not see `$HOME` or `/mnt`.** Whatever can write to libvirt's socket
  can do anything root can on the host (vmapi's `docs/adr/0008`), so the
  container gets only libvirt's socket directory (`/var/run/libvirt`), the
  disk directory `/mnt/data/vmapi` at the same path (the paths in the domain
  definitions are the host's, and the host's libvirt opens them), and
  `~/.config/vmapi`, read only. It runs as `501:50` with boucherie's `libvirt`
  group (GID 112) added, which is what lets it write to the socket.

None of the three is made for it: they are mounted with `create_host_path:
false`, so when one is missing the container fails to start instead of Docker
making a root-owned directory in its place.

### Before the first start

- The disk directory exists and belongs to the devbox user. `/mnt/data` is
  root's, so this is done once on the host:

  ```bash
  sudo install -d -o 501 -g 50 -m 0755 /mnt/data/vmapi
  ```

  vmapi keeps the cloud images in `images/` and each VM's disk and seed ISO in
  `vms/<name>/` under it. libvirt hands a disk to its QEMU user while the VM
  runs, so the directory only has to be the devbox user's for vmapi to make
  and remove the files.
- The settings are in `~/.config/vmapi/config.yaml`. They are not in this
  repository, nor in vmapi's: the address range and the network are the
  LAN's. The keys, how they are checked and boucherie's values are in vmapi's
  `docs/config.md`. vmapi reads the file only when it starts, so a change is
  followed by `docker restart vmapi`.
- The devbox user is in the host's `libvirt` group — the GID in the compose
  file is that group's on boucherie (`getent group libvirt`). If libvirt is
  ever reinstalled with another GID, change `group_add` to match.

### Who can use it

The proxy lets in what its `vm` entry in `devbox/proxy/services.boucherie.yaml`
allows and passes the user on as `X-Devbox-User`. Everyone it lets in sees
every VM; vmapi records that name as the owner of the VMs it creates, and only
the owner and the names in `admins` in its settings can operate a VM — anyone
else gets `permission_denied` (vmapi's `docs/adr/0002`).

- People log in with GitHub, so they are added to the entry's `viewers`.
- Agents and scripts use a bearer token, which is not a viewer (`docs/adr/0010`):

  ```bash
  devbox-proxy token --service vm --user <name>
  ```

  The name owns the VMs that token makes, and only those it can operate.
  `vmctl` reads it from `~/.config/vmctl/token` (vmapi's `README.md`); keep
  the file at `chmod 600`.

### Upgrading

Merge Renovate's pull request for the image tag (or change the tag by hand in
one), then from the merged checkout:

```bash
docker compose -f ~/dotfiles/devbox/apps/compose.boucherie.yaml up -d vmapi
```

`up` pulls the new tag and replaces the container. The VMs keep running:
their state is in libvirt, not in the container. vmapi's release notes say
when a release needs something new in the settings.

## kindle-win

Windows 11 (4 cores, 8 GiB, a 64 GiB disk, with a TPM) for the Kindle app,
run by [`dockurr/windows`](https://github.com/dockur/windows) in QEMU/KVM. It
is used only from the browser: proxyd publishes the image's web viewer
(port 8006) as `https://kindle-win.poissonnerie.dev`, behind the login. RDP
is not used, and no port is published on the host.

It runs as root, with `NET_ADMIN`, `/dev/kvm` and `/dev/net/tun`, because it
makes the VM's network itself. For that reason it sees only two directories,
and not `$HOME` or `/mnt`:

| On the host | In the container | What is in it |
|---|---|---|
| `~/kindle-win` | `/storage` | Windows itself: the disk image, the TPM and UEFI state |
| `~/kindle-win-shared` | `/shared` | the folder Windows sees as `\\host.lan\Data` |

What Windows writes to the shared folder belongs to root on the host.

### Before the first start

Make both directories on the host. They are mounted with
`create_host_path: false`, so if one is missing the container does not start:

```bash
mkdir ~/kindle-win ~/kindle-win-shared
```

The first start downloads the Windows ISO and installs Windows unattended,
which takes a while. Watch the progress in the viewer or with
`docker logs -f kindle-win`.

### Operating

```bash
docker compose -f ~/dotfiles/devbox/apps/compose.boucherie.yaml up -d kindle-win
```

`docker stop kindle-win` asks Windows to shut down and waits two minutes
(`stop_grace_period`). Unlike the other apps it restarts `unless-stopped`:
once stopped it stays down, across a reboot too, until `docker start
kindle-win` (or the `up` above), so it holds its 8 GiB only while wanted. Windows itself lives in `~/kindle-win` and the shared folder in
`~/kindle-win-shared`, so removing or recreating the container, or moving the
image tag, keeps both. Deleting `~/kindle-win` deletes Windows.
