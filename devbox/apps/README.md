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
| `glimmer` | 8000 | Basalt with Glimmer 1.5 Vision | — see [switching LLMs](#switching-llms) |
| `gemma-ara` | 8080 | Basalt with Heretic v2 (temporary) | — see [gemma-ara](#gemma-ara) |
| `kindle-win` | 8006 | the released image `dockurr/windows` | — see [kindle-win](#kindle-win) |

On anietta:

| Container | Port | Source | After editing the source |
|---|---|---|---|
| `vmapi` | 8080 | the released image `ghcr.io/yuanying/vmapi` | see [vmapi](#vmapi) |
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
frequency lowered to 3 GHz through sysfs. A reboot clears the cap. If
`llama-server` was running, Docker starts Strata again without the cap.
With a partial expert cache and no cap its CPU pool drove the CPU to
98 °C within minutes. The cap and its snapshot live outside this repository.
To restore the previous settings, run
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

Except for boucherie's LLMs, the apps built from local Dockerfiles use the
source, venvs and languages under `$HOME`, mounted at the same path as in
the devbox. All containers run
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

That skips the two profiled LLMs on boucherie. On anietta, `up -d` without
a service name starts `llama-server` even after a manual stop. To run only
[vmapi](#start-or-upgrade-vmapi) on simone, name that service explicitly.

For the selected services, `up` builds the images and applies changes to
the Dockerfiles and Compose file. The project name is fixed in the file, so
it does not matter which checkout the command is run from: a worktree used
to try a change and `~/dotfiles` manage the same containers.
The checkout is read only while building; nothing a container runs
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

Most apps, including vmapi, use `restart: always`. Docker brings them back
after a reboot even if you stopped them. [kindle-win](#kindle-win),
[boucherie's LLMs](#switching-llms) and anietta's `llama-server` use
`restart: unless-stopped` instead.

Run `docker stop llama-server` to free memory for VMs. The server stays
stopped across reboots of simone. Run `docker start llama-server` when
you need it again. Compose does not manage `qwen38-proxy`. On simone,
we already ran `docker update --restart=unless-stopped qwen38-proxy`.
If the proxy is stopped, run `docker start qwen38-proxy` too.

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
# From devbox/apps. Build the shared image once; never run up with both profiles.
docker compose -f compose.boucherie.yaml build glimmer
# One-time migration if the old gemma-ara container still uses restart: always:
docker update --restart unless-stopped gemma-ara

devbox-llm switch glimmer
devbox-llm status
# Verify the configured model alias after a build.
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

Basalt serves `Bzzimmy/Muse-Glimmer-1.5-30B-NVFP4-Uncensored` as
`glimmer_1_5` with DFlash 16, INT8 KV, a 262144-token context and up to
three concurrent requests. To discourage repeated `reply` calls, sampling
uses a repetition penalty of 1.10 over the last 512 tokens by default.
Requests can override these defaults. A 12 GiB VRAM reserve limits the startup memory
budget to leave room for Stable Diffusion; it does not enforce GPU isolation. The management port stays on container loopback.
Only `~/model/muse-glimmer-uncensored/exports/agent.basalt` is mounted,
read-only. Keep the previous muse-inference export separately for rollback.

To build the pack from the local checkpoints, run the following from the
[Basalt source](https://github.com/jesdga95/basalt) matching the release in
`glimmer/Dockerfile`, with its Python dependencies installed. The model
shards already include the edits; omit the separate inspection tensors.

```bash
(
  set -e
  root=$HOME/model/muse-glimmer-uncensored
  stage=$(mktemp -d)
  trap 'rm -rf "$stage"' EXIT
  for file in "$root"/assets/Muse-Glimmer-1.5-30B-NVFP4-Uncensored/*; do
    [[ ${file##*/} == abliteration_edit_nvfp4.safetensors ]] || ln -s "$file" "$stage/"
  done
  mkdir -p "$root/exports"
  python tools/convert/convert.py --checkpoint "$stage" \
    --drafter "$root/assets/Muse-Glimmer-1.5-30B-NVFP4-assistant" \
    --out "$root/exports/agent.basalt"
)
```

The OpenAI-compatible API is at `http://glimmer:8000/v1` inside the devbox
and [behind the proxy for Pi](../../pi/README.md#glimmer) elsewhere.

## gemma-ara

The name and API ID still say ARA, but Basalt temporarily serves
[Gemma 4 31B IT Heretic v2](https://huggingface.co/evry43/Gemma-4-31B-it-Heretic-v2-Basalt/tree/353f8c7feac2a4f3d7d5ae370a1b01f170c5e0ea),
not the ARA weights. The endpoint stays at `http://gemma-ara:8080/v1`
inside the devbox and [behind the same proxy for Pi](../../pi/README.md#gemma-ara).
Management listens only on `127.0.0.1:8081` inside the container.

Both LLMs use the local `devbox-apps-glimmer` image. Gemma starts Basalt
directly with FP8 KV and dynamic vision. It uses Basalt's default speculation
settings, not Glimmer's DFlash or VRAM reserve.

Basalt runs up to three requests at once. Each conversation can use up to
262144 tokens, but the default dynamic KV pool does not reserve that much
for all three at once. Long requests may queue until memory becomes available.
On boucherie, `--kv-pool full` fits two full contexts, not three. Leave it
unset and check free VRAM with `nvidia-smi` when sharing the GPU with sd-webui.

### Install and switch

Download the pack on boucherie and verify it before switching. Compose
mounts only this file, read-only. Keep the old GGUFs and image for rollback.

```bash
(
  set -e
  pack=Gemma-4-31B-it-Heretic-v2-NVFP4-F8.basalt
  hf download evry43/Gemma-4-31B-it-Heretic-v2-Basalt "$pack" \
    --revision 353f8c7feac2a4f3d7d5ae370a1b01f170c5e0ea --local-dir "$HOME/model"
  printf '%s  %s\n' e676e0fb6c39b8fe5c044d8e7af56157ac9f089c701fe3baf5caaeb8968df81e \
    "$HOME/model/$pack" | sha256sum -c -
)
```

After the checksum passes, run these from `devbox/apps` in the devbox.
Build `glimmer` first if the shared image is missing. Stop a running
`gemma-ara` before switching to replace llama.cpp even though the ID is unchanged.

```bash
docker compose -f compose.boucherie.yaml --profile gemma-ara config --quiet
if [ "$(devbox-llm status)" = gemma-ara ]; then devbox-llm stop; fi
devbox-llm switch gemma-ara
docker inspect -f '{{.Config.Image}}' gemma-ara  # devbox-apps-glimmer
docker port gemma-ara  # no host mappings
curl -fsS --max-time 60 http://gemma-ara:8080/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"gemma-4-31b-it-ara-heretic","messages":[{"role":"user","content":"Reply with OK."}],"chat_template_kwargs":{"enable_thinking":false},"max_completion_tokens":32}' |
  jq -e '.choices[0].message.content | strings | length > 0'
```

### Restore llama.cpp

The old `devbox-apps-gemma-ara` image needs the original
[ARA weights and projector](https://huggingface.co/mradermacher/gemma-4-31B-it-ARA-heretic-GGUF/tree/1b49bbdcb3dfaa67cc4daced7da7d16552959f97)
in `~/model` as `gemma-4-31B-it-ARA-heretic.Q4_K_M.gguf` and
`gemma-4-31B-it-ARA-heretic.mmproj-Q8_0.gguf`. From the repository root,
extract the previous switcher and Compose file without changing the checkout:

```bash
rollback=$(mktemp -d)
git archive 483fba2 bin/devbox-llm devbox/apps | tar -x -C "$rollback"
# Only if the old image is gone:
# docker compose -f "$rollback/devbox/apps/compose.boucherie.yaml" build gemma-ara
if [ "$(devbox-llm status)" = gemma-ara ]; then devbox-llm stop; fi
"$rollback/bin/devbox-llm" switch gemma-ara
docker inspect -f '{{.Config.Image}}' gemma-ara  # devbox-apps-gemma-ara
```

Use the extracted switcher for subsequent switches until the change is
reverted. The current checkout will start Basalt again on the next switch
back to Gemma.

## vmapi

Each host runs one [vmapi](https://github.com/yuanying/vmapi) against its
own `qemu:///system`. The VM lists, address pools and proxy signing keys
are separate.

| Host | Devbox | Endpoint | Guest addresses |
|---|---|---|---|
| poissonnerie | boucherie | `https://vm.poissonnerie.dev` | `192.168.40.10` to `192.168.40.250` |
| simone | anietta | `https://vm.oeilvert.dev` | `192.168.42.10` to `192.168.42.250` |

On simone, keep **each user's total** at or below 48 GiB of RAM, 400 GiB
of disk and 24 vCPUs. Ask yuanying before exceeding any of these. Delete
VMs when done. These are guidelines, not quotas enforced by vmapi.

Write access to the libvirt socket amounts to root on the host. Both
containers run as `501:50` with the host's `libvirt` group. They mount
only the socket directory (the socket itself can be replaced), the disk
directory at its host path and a read-only settings directory. Docker
will not create missing directories. Neither container publishes a port.
Only trusted containers belong on `v6net`: a peer could send
`X-Devbox-User` directly to vmapi without going through the proxy.

### Prepare simone

Run on the **host**, not inside anietta. Wait for the `net-fraction-private`
bridge change first. Check that `br0` has the LAN address, `eno1` belongs
to it and the regied firewall allows LAN-to-LAN forwarding. Check SSH
access after the change before installing anything.

```bash
ip -br address show br0
bridge link show master br0
ip route get 192.168.42.10
sudo nft -s list ruleset
sudo apt update
sudo apt install libvirt-daemon-system libvirt-daemon-driver-qemu libvirt-clients qemu-system-x86 qemu-utils
sudo virsh -c qemu:///system net-list --all
```

The packaged `default` network uses NAT and a subnet inside our LAN's
`/16`. If it exists, disable autostart. If active, stop it immediately
on this fresh install. Do not stop a network with guests attached.

```bash
if sudo virsh -c qemu:///system net-list --all --name | grep -qx default; then
  sudo virsh -c qemu:///system net-autostart default --disable
fi
if sudo virsh -c qemu:///system net-list --name | grep -qx default; then
  sudo virsh -c qemu:///system net-destroy default
fi
sudo virsh -c qemu:///system net-list --all
ip -br link
sudo nft -s list ruleset
```

Expect no active `default` or `virbr0`. Docker's `iptables: false` does not
stop libvirt from adding iptables rules through the nft backend. Compare
with the first listing. Empty `LIBVIRT_*` chains may remain. Stop if
`virbr0` NAT or rejects remain, forwarding to `br0` or `br-v6net` is
blocked, or regied's rules changed. Do not flush the ruleset. vmapi
attaches taps directly to `br0`, not to a libvirt virtual network.

```bash
sudo usermod -aG libvirt yuanying
sudo install -d -m 0755 /mnt/data
sudo install -d -o 501 -g 50 -m 0755 /mnt/data/vmapi
df -h /mnt/data/vmapi
```

On simone this creates `/mnt/data` on the root filesystem, not on another
disk. Watch free space there. libvirt changes disk ownership for QEMU
while guests run. Keep the parent directories traversable. After logging
in again as yuanying, check `id`, `getent group libvirt`,
`stat -c '%U:%G %a %g' /var/run/libvirt/libvirt-sock` and
`virsh -c qemu:///system list --all` without sudo. Expect a writable
`root:libvirt` socket.

### Configure vmapi

As yuanying, run `mkdir -p ~/.config/vmapi` and put this in
`~/.config/vmapi/config.yaml` **on simone**. The image URLs and checksums
come from [vmapi's configuration guide](https://github.com/yuanying/vmapi/blob/v0.2.0/docs/config.md).

```yaml
storage:
  dir: /mnt/data/vmapi
network:
  bridge: br0
  range:
    start: 192.168.42.10
    end: 192.168.42.250
  prefix: 16
  gateway: 192.168.0.1
  dns:
    - 192.168.0.1
admins:
  - yuanying
images:
  - name: noble
    description: Ubuntu 24.04 LTS
    url: https://cloud-images.ubuntu.com/releases/noble/release-20261017/ubuntu-24.04-server-cloudimg-amd64.img
    sha256: 04e8f2461a16a44e78a370284471f29616cdd9baf1893df25807b71f985b6c94
  - name: jammy
    description: Ubuntu 22.04 LTS
    url: https://cloud-images.ubuntu.com/releases/jammy/release-20261020/ubuntu-22.04-server-cloudimg-amd64.img
    sha256: 2099e63da0b822ef8e05e3d596c1b402eaaae658fc08ab919cb8495bfcdc488b
```

For boucherie, keep its existing file with the `192.168.40.*` pool. On a
fresh install there, create only `/mnt/data/vmapi` on the mounted disk
with the same owner and mode. Check that the socket GID still matches
`group_add` in `compose.boucherie.yaml` (112).

### Check the proxy in anietta

Use the merged checkout inside **anietta**. The proxy reads its own
`~/.config/devbox-proxy`. Never copy boucherie's keys. On first start
[proxyd](../proxy/proxyd/main.go) generates separate random
`session.key` and `api.key` files for browser sessions and bearer tokens.

```bash
proxy=~/dotfiles/devbox/proxy/bin/devbox-proxy
"$proxy" check
"$proxy" status
stat -c '%a %n' ~/.config/devbox-proxy/{github.yaml,session.key,api.key}
```

1. Check the merged route, including `services.local.yaml`. Expect
   `vm.oeilvert.dev -> vmapi:8080 (auth: required) -- 1 viewer(s)`.
   The declaration allows only `yuanying`. Resolve any override before
   starting vmapi.
2. For missing credentials, follow [One-time setup](../proxy/README.md#one-time-setup).
   Use a GitHub OAuth App with homepage `https://auth.oeilvert.dev`
   and callback `https://auth.oeilvert.dev/callback`. Set `client_id`
   and `client_secret` in `github.yaml` privately. All three files must
   have mode 600. Check the DNS-only wildcard AAAA against anietta's
   global IPv6 address and allow inbound TCP 80 and 443.
3. Run `"$proxy" start` if stopped, `"$proxy" restart` after changing
   OAuth credentials, or `"$proxy" reload` for just the route. Recheck
   file modes and status. Missing keys on an existing installation mean
   old sessions or tokens may no longer work. Do not delete keys.

### Start or upgrade vmapi

On **simone**, use the host group, not anietta's group database.
Run this from the merged checkout after the checks above. Repeat after
a GID change. A restart alone preserves the old supplementary group.

```bash
(
  set -eu
  cd ~/dotfiles/devbox/apps
  test -d /sys/class/net/br0/bridge
  sock=/var/run/libvirt/libvirt-sock
  gid=$(getent group libvirt | cut -d: -f3)
  test -S "$sock" && test -w "$sock" && test "$gid" = "$(stat -c %g "$sock")" ||
    { echo 'Check the libvirt socket and group' >&2; exit 1; }
  VMAPI_LIBVIRT_GID="$gid" docker compose -f compose.anietta.yaml up -d vmapi
  docker inspect -f '{{json .HostConfig.GroupAdd}}' vmapi
  docker port vmapi
)
```

Expect the socket GID and no published ports. Naming the service activates
its profile without starting `llama-server`. Without the GID, Docker
cannot resolve the group `set-VMAPI_LIBVIRT_GID` in the image. A required
Compose variable would also break unrelated commands before profile
selection.

On **boucherie** the command remains
`docker compose -f ~/dotfiles/devbox/apps/compose.boucherie.yaml up -d vmapi`.
Both use the released image. After a Renovate tag update, check the release
notes and repeat the matching start command. For settings changes alone,
run `docker restart vmapi`. Guest state stays in libvirt.

### Verify from anietta

`devbox/start-rocm` puts anietta on the same external `v6net` as vmapi.
Check Docker DNS and the HTTP response without a proxy identity (401).
From an IPv6 client, expect HTTPS to redirect to `auth.oeilvert.dev` (302).
The first request triggers certificate issuance. Check `"$proxy" status`
again after logging in as yuanying in the browser. Both names should have
valid certificates instead of `pending`.

```bash
getent ahostsv4 vmapi
curl -sS -o /dev/null -w '%{http_code}\n' http://vmapi:8080/api/v1/whoami
curl -sS -o /dev/null -w '%{http_code} %{redirect_url}\n' https://vm.oeilvert.dev/
```

Run in Bash inside anietta. This uses short-lived pi tokens and deletes
only the VM just created. The first image download can take minutes.
Expect owner `pi`, state `running`, an IP in the simone pool and no smoke
VM in the final list.

```bash
(
  set -euo pipefail
  api() {
    local path=$1
    shift
    ~/dotfiles/devbox/proxy/bin/devbox-proxy token --service vm --user pi --ttl 5m |
      sed 's/^/Authorization: Bearer /' |
      curl -q -fsS -H @- "https://vm.oeilvert.dev/api/v1/$path" "$@"
  }
  api whoami | jq -e '.user == "pi" and .admin == false'
  api vms
  name="smoke-$(date +%s)-$RANDOM"
  echo "$name"
  api vms -H 'Content-Type: application/json' -d "{\"name\":\"$name\",\"image\":\"noble\"}" |
    jq -e --arg name "$name" 'select(.name == $name and .owner == "pi" and .state == "running")'
  api "vms/$name" -X DELETE
  api vms | jq -e --arg name "$name" 'all(.vms[]; .name != $name)'
)
```

On failure, check the list for the printed name before retrying. On simone
check `docker logs vmapi`, `sudo journalctl -u libvirtd` and
`sudo journalctl -k -b | grep 'apparmor="DENIED"'`. A running guest
proves QEMU could open the disk. For a denial, check the exact path
under `/mnt/data/vmapi/{images,vms}` and the profile. Follow
[Ubuntu's libvirt guide](https://documentation.ubuntu.com/server/how-to/virtualisation/libvirt/)
for a narrow local rule if `virt-aa-helper` cannot read a backing file.
Do not disable AppArmor or grant all guests access to all VM disks.

### Issue tokens

Everyone the proxy admits can list all VMs. Only the owner and the
configured admin `yuanying` can operate a VM. A token's `--user` becomes
the owner via `X-Devbox-User`, independent of browser viewers. For simone,
run `devbox-proxy token --service vm --user <name>` **on anietta**
only for `nemesis`, `penelope` and `pi`. The default lifetime is 90 days.

Pipe the token directly to the recipient's secret store. Do not use a TTY,
shell tracing, a command argument or a plaintext file. For example, from
the operator's machine with an SSH alias for the devbox, set `file` and
`index` to the recipient's encrypted SOPS file and JSON key path first:

```bash
set -o pipefail
ssh -T anietta '~/dotfiles/devbox/proxy/bin/devbox-proxy token --service vm --user nemesis' |
  jq -Rse 'rtrimstr("\n") | select(length > 0)' |
  sops set --value-stdin "$file" "$index"
```

### Roll back on simone

To withdraw the service, run `docker compose -f compose.anietta.yaml
--profile vmapi rm -sf vmapi` from `devbox/apps` on simone. Remove only
the `vm` route in anietta's declaration via a revert PR. Check the merged
configuration and reload the proxy. Do not run `down` or rotate anietta's
API key. That key signs tokens for all its services. Existing guests keep
running, and the disks and config remain.

To undo an upgrade, restore the previous image tag and repeat the start
step. Neither rollback changes `br0` or boucherie.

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
