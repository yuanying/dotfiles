#!/usr/bin/env bats

# The start scripts put the devbox on v6net and nothing else.
#
# start-cuda (boucherie, on poissonnerie) and start-rocm (anietta, on simone)
# are on hosts whose v6net is regied's bridge, made by net-fraction-private with
# IPv4 only. The devbox keeps IPv6 on eth0 with a driver option and takes its
# address from the RA and a token, which the entrypoint sets (docs/adr/0012,
# revision of 2026-09-13). No docker network is defined in this repository.
#
# docker is a stand-in that records one argument per line.

bats_require_minimum_version 1.5.0

load helpers

setup() {
    SOURCE_REPO="$REPO"
    REPO="${BATS_TEST_TMPDIR}"
    mkdir -p "$REPO/devbox/scripts" "$REPO/devbox/digests"
    cp "$SOURCE_REPO"/devbox/start-* "$REPO/devbox/"
    cp "$SOURCE_REPO"/devbox/scripts/*.sh "$REPO/devbox/scripts/"
    digest="sha256:$(printf '%064d' 1)"
    for variant in cuda rocm amd64; do
        echo "$digest" > "$REPO/devbox/digests/$variant"
    done
    STUB_DIR="${BATS_TEST_TMPDIR}/stub"
    mkdir -p "${STUB_DIR}/bin"
    cat > "${STUB_DIR}/bin/docker" <<'EOF'
#!/bin/bash
if [[ $1 == buildx ]]; then
    echo "Digest: $STUB_DIGEST"
    exit 0
fi
printf '%s\n' "$@" > "${STUB_DIR}/docker.args"
EOF
    chmod +x "${STUB_DIR}/bin/docker"
    export STUB_DIR
    PATH="${STUB_DIR}/bin:${PATH}"
}

arg() {
    grep -qxF -- "$1" "${STUB_DIR}/docker.args"
}

# network_args prints the value of every --network, one per line.
network_args() {
    awk 'prev == "--network" { print } { prev = $0 }' "${STUB_DIR}/docker.args"
}

@test "start-cuda puts boucherie on v6net with IPv6 kept on, and nothing else" {
    run "${REPO}/devbox/start-cuda"
    [ "${status}" -eq 0 ]
    arg "--hostname=boucherie"
    run network_args
    [ "${output}" = "name=v6net,driver-opt=com.docker.network.endpoint.sysctls=net.ipv6.conf.IFNAME.disable_ipv6=0" ]
}

@test "start-cuda hands the entrypoint the token, not an address" {
    run "${REPO}/devbox/start-cuda"
    [ "${status}" -eq 0 ]
    arg "DEVBOX_IP6_TOKEN=::151"
    ! arg "--ip6"
    ! grep -q '2405:' "${REPO}/devbox/start-cuda"
    ! grep -q 'ip6=' "${REPO}/devbox/start-cuda"
}

@test "start-cuda keeps the GPU and /mnt" {
    run "${REPO}/devbox/start-cuda"
    [ "${status}" -eq 0 ]
    arg "--gpus"
    arg "all"
    arg "type=bind,source=/mnt,target=/mnt,bind-propagation=slave"
}

@test "launchers use the pinned registry manifest, not latest" {
    for pair in cuda:cuda rocm:rocm daemon:amd64; do
        "$REPO/devbox/start-${pair%:*}"
        arg "registry.fraction.jp/yuanying/devbox-${pair#*:}@$digest"
    done
}

@test "workspace uses the selected variant's pin for a new container" {
    export HOME="$BATS_TEST_TMPDIR/home" DEV_BOX_TAG=cuda
    mkdir -p "$HOME/workspaces/$(hostname)-10"/{.asdf,.tool-versions}
    "$REPO/devbox/scripts/run-workspace.sh" 10
    arg "registry.fraction.jp/yuanying/devbox-cuda@$digest"
}

@test "an invalid pin stops startup before docker run" {
    echo latest > "$REPO/devbox/digests/cuda"
    run "$REPO/devbox/start-cuda"
    [ "$status" -ne 0 ]
    [ ! -e "$STUB_DIR/docker.args" ]
}

@test "local builds never fall back to pulling a tag" {
    rm "$REPO/devbox/digests/amd64"
    "$REPO/devbox/start-daemon" --local
    arg --pull=never
    arg devbox-local:amd64
}

@test "refresh selects the new manifest and preserves it on invalid registry output" {
    export STUB_DIGEST="sha256:$(printf '%064d' 2)"
    "$REPO/devbox/scripts/update-digest.sh" rocm
    run env STUB_DIGEST=bad "$REPO/devbox/scripts/update-digest.sh" rocm
    [ "$status" -ne 0 ]
    "$REPO/devbox/start-rocm"
    arg "registry.fraction.jp/yuanying/devbox-rocm@$STUB_DIGEST"
}

@test "start-cuda does not read devbox/network" {
    ! grep -q 'network/' "${REPO}/devbox/start-cuda"
}

@test "start-rocm puts anietta on v6net with IPv6 kept on, and nothing else" {
    run "${REPO}/devbox/start-rocm"
    [ "${status}" -eq 0 ]
    arg "--hostname=anietta"
    run network_args
    [ "${output}" = "name=v6net,driver-opt=com.docker.network.endpoint.sysctls=net.ipv6.conf.IFNAME.disable_ipv6=0" ]
}

@test "start-rocm hands the entrypoint the token, not an address" {
    run "${REPO}/devbox/start-rocm"
    [ "${status}" -eq 0 ]
    arg "DEVBOX_IP6_TOKEN=::153"
    ! grep -q '2405:' "${REPO}/devbox/start-rocm"
    ! grep -q 'ip6=' "${REPO}/devbox/start-rocm"
}

@test "start-rocm does not read devbox/network" {
    ! grep -q 'network/' "${REPO}/devbox/start-rocm"
}

@test "no docker network is defined in this repository any more" {
    [ ! -e "${SOURCE_REPO}/devbox/network" ]
}
