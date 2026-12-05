#!/usr/bin/env bats

# The entrypoints baked into the app images. Each one runs in the container's
# working directory, which compose sets to the app's source checkout; here that
# is a scratch directory and the toolchains are stand-ins that record how they
# were called.

bats_require_minimum_version 1.5.0

load helpers

setup() {
    APPS="${REPO}/devbox/apps"
    STUB_DIR="${BATS_TEST_TMPDIR}/stub"
    WORK="${BATS_TEST_TMPDIR}/work"
    mkdir -p "${STUB_DIR}/bin" "${WORK}"
    export STUB_DIR
    PATH="${STUB_DIR}/bin:${PATH}"
    cd "${WORK}"
}

stub() {
    cat > "${STUB_DIR}/bin/$1"
    chmod +x "${STUB_DIR}/bin/$1"
}

alive() {
    kill -0 "$1" 2> /dev/null
}

# --- sd-webui --------------------------------------------------------------

@test "sd-webui runs launch.py with the venv's python and the given arguments" {
    mkdir -p venv/bin
    cat > venv/bin/python <<'EOF'
#!/bin/bash
printf '%s\n' "$@" > "${STUB_DIR}/python.args"
echo "${VIRTUAL_ENV}" > "${STUB_DIR}/python.venv"
command -v python > "${STUB_DIR}/python.which"
EOF
    chmod +x venv/bin/python
    run "${APPS}/sd-webui/entrypoint.sh" --listen --api
    [ "${status}" -eq 0 ]
    [ "$(cat "${STUB_DIR}/python.args")" = "launch.py
--listen
--api" ]
    [ "$(cat "${STUB_DIR}/python.venv")" = "${WORK}/venv" ]
    [ "$(cat "${STUB_DIR}/python.which")" = "${WORK}/venv/bin/python" ]
}

@test "sd-webui without a venv fails instead of making one" {
    run "${APPS}/sd-webui/entrypoint.sh" --listen
    [ "${status}" -ne 0 ]
    [[ ${output} == *venv* ]]
    [ ! -e venv ]
}

# --- sd-viewer -------------------------------------------------------------

@test "sd-viewer builds the checkout and runs the result with the given arguments" {
    stub go <<'EOF'
#!/bin/bash
echo "$*" > "${STUB_DIR}/go.args"
out=
while (( $# )); do
    [[ $1 == -o ]] && out=$2
    shift
done
printf '#!/bin/bash\nprintf "%%s\\n" "$@" > "%s/viewer.args"\n' "${STUB_DIR}" > "${out}"
chmod +x "${out}"
EOF
    TMPDIR="${BATS_TEST_TMPDIR}" run "${APPS}/sd-viewer/entrypoint.sh" --webui-url http://sd-webui:7860
    [ "${status}" -eq 0 ]
    [ "$(cat "${STUB_DIR}/go.args")" = "build -o ${BATS_TEST_TMPDIR}/sd-viewer ./cmd/sd-viewer" ]
    [ "$(cat "${STUB_DIR}/viewer.args")" = "--webui-url
http://sd-webui:7860" ]
}

@test "sd-viewer that does not build does not start" {
    stub go <<'EOF'
#!/bin/bash
echo "compile error" >&2
exit 1
EOF
    TMPDIR="${BATS_TEST_TMPDIR}" run "${APPS}/sd-viewer/entrypoint.sh"
    [ "${status}" -ne 0 ]
    [ ! -e "${STUB_DIR}/viewer.args" ]
}

# --- llama-server ----------------------------------------------------------

@test "llama-server runs the build named by LLAMA_SERVER with the given arguments" {
    mkdir -p build/bin
    cat > build/bin/llama-server <<'EOF'
#!/bin/bash
printf '%s\n' "$@" > "${STUB_DIR}/llama.args"
EOF
    chmod +x build/bin/llama-server
    LLAMA_SERVER=build/bin/llama-server run "${APPS}/llama-server/entrypoint.sh" -m model.gguf --port 8082
    [ "${status}" -eq 0 ]
    [ "$(cat "${STUB_DIR}/llama.args")" = "-m
model.gguf
--port
8082" ]
}

@test "llama-server without a build fails and says where it looked" {
    LLAMA_SERVER=build/bin/llama-server run "${APPS}/llama-server/entrypoint.sh" --port 8082
    [ "${status}" -ne 0 ]
    [[ ${output} == *build/bin/llama-server* ]]
}

@test "llama-server without LLAMA_SERVER fails" {
    run env -u LLAMA_SERVER "${APPS}/llama-server/entrypoint.sh" --port 8082
    [ "${status}" -ne 0 ]
    [[ ${output} == *LLAMA_SERVER* ]]
}

# --- strata ----------------------------------------------------------------

# A Strata checkout as the entrypoint expects to find it: the engine, and a venv
# whose python runs the inline config writer for real and records how the server
# was started.
strata_checkout() {
    mkdir -p build-halo .venv/bin sdk
    touch build-halo/strata
    chmod +x build-halo/strata
    cat > .venv/bin/python <<'SH'
#!/bin/bash
if [[ $1 == - ]]; then exec python3 "$@"; fi
printf '%s\n' "$@" > "${STUB_DIR}/python.args"
echo "${PWD} ${LD_LIBRARY_PATH} ${STRATA_PF_FUSED:-}" > "${STUB_DIR}/python.env"
config=$(sed -n '/^--config$/{n;p}' "${STUB_DIR}/python.args")
cp "${config}" "${STUB_DIR}/config.json"
SH
    chmod +x .venv/bin/python
    export STRATA_ROOT="${WORK}" STRATA_SDK="${WORK}/sdk" STRATA_TOKENIZER=/packs/p/tokenizer \
        STRATA_MODEL_NAME=qwen3.8-flash-next STRATA_LOG="${WORK}/log/engine.log" \
        STRATA_VISION_MMPROJ=/m/mmproj.gguf STRATA_VISION_MODEL=/m/model.gguf STRATA_PF_FUSED=1
}

@test "strata starts the server on 8082 with a run config holding the engine's arguments" {
    require jq
    strata_checkout
    run "${APPS}/strata/entrypoint.sh" --pack /packs/p --expert-cache 24576
    [ "${status}" -eq 0 ]
    [ "$(sed -n '1,4p' "${STUB_DIR}/python.args")" = "-m
serve.server
--engine
strata" ]
    [[ $(tr '\n' ' ' < "${STUB_DIR}/python.args") == *"--host 0.0.0.0 --port 8082 --no-api-key "* ]]
    local c="${STUB_DIR}/config.json"
    [ "$(jq -r '.args | join(" ")' "${c}")" = "--pack /packs/p --expert-cache 24576" ]
    [ "$(jq -r .exe "${c}")" = "${WORK}/build-halo/strata" ]
    [ "$(jq -r '[.tokenizer, .model_name, .host, .port] | join(" ")' "${c}")" = "/packs/p/tokenizer qwen3.8-flash-next 0.0.0.0 8082" ]
    [ "$(jq -r '[.vision.mmproj, .vision.model, .vision.gpu] | join(" ")' "${c}")" = "/m/mmproj.gguf /m/model.gguf false" ]
    [ -d "${WORK}/log" ]
}

# Strata 0.2.26 keeps its Qwen4 engine in build-q4lite-halo/ and serve.server in terminal/.
@test "strata runs the engine and the server that STRATA_EXE and STRATA_SERVE_DIR name" {
    require jq
    strata_checkout
    mkdir -p build-q4lite-halo terminal
    touch build-q4lite-halo/strata
    chmod +x build-q4lite-halo/strata
    run env STRATA_EXE="${WORK}/build-q4lite-halo/strata" STRATA_SERVE_DIR="${WORK}/terminal" \
        "${APPS}/strata/entrypoint.sh" --pack /packs/p
    [ "${status}" -eq 0 ]
    [ "$(jq -r '[.exe, .cwd] | join(" ")' "${STUB_DIR}/config.json")" = "${WORK}/build-q4lite-halo/strata ${WORK}/terminal" ]
    [ "$(cut -d' ' -f1 "${STUB_DIR}/python.env")" = "${WORK}/terminal" ]
}

@test "strata puts its own ROCm first and passes the engine switches through" {
    strata_checkout
    run "${APPS}/strata/entrypoint.sh" --pack /packs/p
    [ "${status}" -eq 0 ]
    [ "$(cat "${STUB_DIR}/python.env")" = "${WORK} ${WORK}/sdk/lib:${WORK}/sdk/lib/rocm_sysdeps/lib:${WORK}/sdk/lib/llvm/lib 1" ]
}

@test "strata without vision writes no vision section" {
    require jq
    strata_checkout
    run env -u STRATA_VISION_MMPROJ "${APPS}/strata/entrypoint.sh" --pack /packs/p
    [ "${status}" -eq 0 ]
    [ "$(jq 'has("vision")' "${STUB_DIR}/config.json")" = "false" ]
}

@test "strata without its settings or its engine fails" {
    strata_checkout
    run env -u STRATA_SDK "${APPS}/strata/entrypoint.sh" --pack /packs/p
    [ "${status}" -ne 0 ]
    [[ ${output} == *STRATA_SDK* ]]
    rm build-halo/strata
    run "${APPS}/strata/entrypoint.sh" --pack /packs/p
    [ "${status}" -ne 0 ]
    [[ ${output} == *"${WORK}/build-halo/strata"* ]]
    [ ! -e "${STUB_DIR}/python.args" ]
}

# --- kyojin ----------------------------------------------------------------

# A Kyojin checkout as the entrypoint expects to find it: the strix_halo env.sh,
# which records what it was sourced with, the built extension, and a venv whose
# python records how it was started.
kyojin_checkout() {
    mkdir -p tools/strix_halo venv/bin sdk
    cat > tools/strix_halo/env.sh <<'SH'
printf '%s\n' "$@" > "${STUB_DIR}/env.args"
export LD_PRELOAD=from-env-sh
SH
    touch exllamav3_ext.cpython-312-x86_64-linux-gnu.so
    cat > venv/bin/python <<'SH'
#!/bin/bash
printf '%s\n' "$@" > "${STUB_DIR}/python.args"
echo "${PWD} ${LD_PRELOAD} ${EXL3_ROCM_SDK}" > "${STUB_DIR}/python.env"
SH
    chmod +x venv/bin/python
    export EXL3_VENV="${WORK}/venv" EXL3_ROCM_SDK="${WORK}/sdk"
}

@test "kyojin runs serve.py with the venv's python, the strix_halo environment and the given arguments" {
    kyojin_checkout
    run "${APPS}/kyojin/entrypoint.sh" --model /models/pack --port 8082
    [ "${status}" -eq 0 ]
    [ "$(cat "${STUB_DIR}/python.args")" = "tools/qwen/serve.py
--model
/models/pack
--port
8082" ]
    [ "$(cat "${STUB_DIR}/python.env")" = "${WORK} from-env-sh ${WORK}/sdk" ]
}

@test "kyojin sources env.sh for inference, never with the server's arguments" {
    kyojin_checkout
    run "${APPS}/kyojin/entrypoint.sh" build --check
    [ "${status}" -eq 0 ]
    [ "$(cat "${STUB_DIR}/env.args")" = "" ]
}

@test "kyojin without EXL3_VENV or EXL3_ROCM_SDK fails" {
    kyojin_checkout
    run env -u EXL3_VENV "${APPS}/kyojin/entrypoint.sh" --port 8082
    [ "${status}" -ne 0 ]
    [[ ${output} == *EXL3_VENV* ]]
    run env -u EXL3_ROCM_SDK "${APPS}/kyojin/entrypoint.sh" --port 8082
    [ "${status}" -ne 0 ]
    [[ ${output} == *EXL3_ROCM_SDK* ]]
    [ ! -e "${STUB_DIR}/python.args" ]
}

@test "kyojin without the venv's python fails and says where it looked" {
    kyojin_checkout
    rm venv/bin/python
    run "${APPS}/kyojin/entrypoint.sh" --port 8082
    [ "${status}" -ne 0 ]
    [[ ${output} == *"${WORK}/venv/bin/python"* ]]
}

@test "kyojin without the built extension fails instead of letting torch build it" {
    kyojin_checkout
    rm exllamav3_ext.cpython-312-x86_64-linux-gnu.so
    run "${APPS}/kyojin/entrypoint.sh" --port 8082
    [ "${status}" -ne 0 ]
    [[ ${output} == *exllamav3_ext* ]]
    [ ! -e "${STUB_DIR}/python.args" ]
}

# --- tageditor -------------------------------------------------------------

# A process that stays up: records where and how it was started, then sleeps
# with its pid written down so the test can see whether it was stopped.
long_running() {
    stub "$1" <<EOF
#!/bin/bash
echo "\${PWD} \$*" > "\${STUB_DIR}/$1.args"
echo \$\$ > "\${STUB_DIR}/$1.pid"
exec sleep 30 > /dev/null 2>&1
EOF
}

exits_with() {
    stub "$1" <<EOF
#!/bin/bash
echo "\${PWD} \$*" > "\${STUB_DIR}/$1.args"
exit $2
EOF
}

@test "tageditor starts the backend and the dev server in their directories" {
    mkdir backend frontend
    long_running uv
    exits_with npm 3
    run timeout 10 "${APPS}/tageditor/entrypoint.sh"
    [ "$(cat "${STUB_DIR}/uv.args")" = "${WORK}/backend run uvicorn app.main:app --reload --host 127.0.0.1 --port 8000" ]
    [ "$(cat "${STUB_DIR}/npm.args")" = "${WORK}/frontend run dev -- --host 0.0.0.0 --port 5173" ]
}

@test "tageditor goes down when the dev server does" {
    mkdir backend frontend
    long_running uv
    exits_with npm 3
    run timeout 10 "${APPS}/tageditor/entrypoint.sh"
    [ "${status}" -eq 3 ]
    ! alive "$(cat "${STUB_DIR}/uv.pid")"
}

@test "tageditor goes down when the backend does" {
    mkdir backend frontend
    exits_with uv 4
    long_running npm
    run timeout 10 "${APPS}/tageditor/entrypoint.sh"
    [ "${status}" -eq 4 ]
    ! alive "$(cat "${STUB_DIR}/npm.pid")"
}

@test "tageditor goes down even when a process exits cleanly" {
    mkdir backend frontend
    long_running uv
    exits_with npm 0
    run timeout 10 "${APPS}/tageditor/entrypoint.sh"
    [ "${status}" -ne 0 ]
    [ "${status}" -ne 124 ]
    ! alive "$(cat "${STUB_DIR}/uv.pid")"
}

# --- lora-compare ----------------------------------------------------------

@test "lora-compare serves the working directory with nginx in the foreground on 8080" {
    stub nginx <<'EOF2'
#!/bin/bash
printf '%s\n' "$@" > "${STUB_DIR}/nginx.args"
while (( $# )); do
    [[ $1 == -c ]] && cp "$2" "${STUB_DIR}/nginx.conf"
    shift
done
EOF2
    TMPDIR="${BATS_TEST_TMPDIR}" run "${APPS}/lora-compare/entrypoint.sh"
    [ "${status}" -eq 0 ]
    [ "$(sed -n 1p "${STUB_DIR}/nginx.args")" = "-c" ]
    [ "$(sed -n 3,4p "${STUB_DIR}/nginx.args")" = "-g
daemon off;" ]
    grep -qE "^ *root +${WORK};" "${STUB_DIR}/nginx.conf"
    grep -qE '^ *listen +8080;' "${STUB_DIR}/nginx.conf"
}

@test "lora-compare keeps everything nginx writes under TMPDIR, since it runs as the devbox user" {
    stub nginx <<'EOF2'
#!/bin/bash
while (( $# )); do
    [[ $1 == -c ]] && cp "$2" "${STUB_DIR}/nginx.conf"
    shift
done
EOF2
    TMPDIR="${BATS_TEST_TMPDIR}" run "${APPS}/lora-compare/entrypoint.sh"
    [ "${status}" -eq 0 ]
    local d
    for d in pid client_body_temp_path proxy_temp_path fastcgi_temp_path uwsgi_temp_path scgi_temp_path; do
        grep -qE "^ *${d} +${BATS_TEST_TMPDIR}/" "${STUB_DIR}/nginx.conf" || { echo "${d}"; return 1; }
    done
}

# --- lora-datasets ---------------------------------------------------------

@test "lora-datasets runs the UI from the checkout on every interface on 8765" {
    stub uv <<'EOF2'
#!/bin/bash
echo "${PWD} $*" > "${STUB_DIR}/uv.args"
EOF2
    run "${APPS}/lora-datasets/entrypoint.sh"
    [ "${status}" -eq 0 ]
    [ "$(cat "${STUB_DIR}/uv.args")" = "${WORK} run --frozen lora-datasets ui --host 0.0.0.0 --port 8765" ]
}
