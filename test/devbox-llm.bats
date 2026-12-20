setup() {
    export HOME="$BATS_TEST_TMPDIR" PATH="$BATS_TEST_TMPDIR:$PATH"
    llm="$BATS_TEST_DIRNAME/../bin/devbox-llm"
    echo gemma-ara > "$HOME/active"
    echo model > "$HOME/model.pte"
    echo blob > "$HOME/aoti_cuda_blob.ptd"
    echo vision > "$HOME/pos_embed.bin"
    cat > "$HOME/docker" <<'EOF'
#!/bin/bash
case $1 in
    ps) cat "$HOME/active" ;;
    top) echo 123 ;;
    image) test ! -f "$HOME/no-image" ;;
    compose)
        shift 3
        case $1 in
            config)
                if [[ $2 == --images ]]; then echo devbox-apps-glimmer
                else echo "{\"services\":{\"glimmer\":{\"volumes\":[{\"source\":\"$HOME\"}]}}}"; fi ;;
            stop) echo "stop ${!#}" >> "$HOME/log"; : > "$HOME/active" ;;
            up|start) echo "$1 ${!#}" >> "$HOME/log"; echo "${!#}" > "$HOME/active" ;;
            *) exit 2 ;;
        esac ;;
    *) exit 2 ;;
esac
EOF
    cat > "$HOME/nvidia-smi" <<'EOF'
#!/bin/bash
echo 777 # unrelated GPU user
if [[ -f $HOME/releasing ]]; then
    echo 123
    rm "$HOME/releasing"
fi
EOF
    cat > "$HOME/curl" <<'EOF'
#!/bin/bash
case ${!#} in
    http://glimmer:8000/v1/models)
        [[ ! -f $HOME/fail ]] || exit 7
        echo '{"data":[{"id":"glimmer_1_5"}]}' ;;
    http://gemma-ara:8080/v1/models) echo '{"data":[{"id":"gemma-4-31b-it-ara-heretic"}]}' ;;
    *) exit 1 ;;
esac
EOF
    printf '#!/bin/bash\necho waiting >> "$HOME/log"\n' > "$HOME/sleep"
    chmod +x "$HOME"/{docker,nvidia-smi,curl,sleep}
}

@test "switch waits for the old GPU process but leaves other users alone" {
    touch "$HOME/releasing"
    "$llm" switch glimmer
    [ "$(<"$HOME/log")" = $'stop gemma-ara\nwaiting\nup glimmer' ]
}

@test "switch to the active server leaves it running" {
    echo glimmer > "$HOME/active"
    "$llm" switch glimmer
    [ ! -e "$HOME/log" ]
}

@test "a missing CUDA sidecar leaves the old server running" {
    rm "$HOME/aoti_cuda_blob.ptd"
    run "$llm" switch glimmer
    [ "$status" -ne 0 ]
    [ ! -e "$HOME/log" ]
}

@test "a missing vision sidecar does not silently switch to a text-only server" {
    rm "$HOME/pos_embed.bin"
    run "$llm" switch glimmer
    [ "$status" -eq 1 ]
    [ ! -e "$HOME/log" ]
}

@test "stop leaves both servers down even if repeated" {
    "$llm" stop
    "$llm" stop
    [ "$("$llm" status)" = stopped ]
    [ "$(<"$HOME/log")" = "stop gemma-ara" ]
}

@test "a missing image leaves the old server running" {
    touch "$HOME/no-image"
    run "$llm" switch glimmer
    [ "$status" -ne 0 ]
    [ ! -e "$HOME/log" ]
}

@test "a failed readiness check stops the new server and restores the previous one" {
    touch "$HOME/fail"
    run env DEVBOX_LLM_TIMEOUT=0 "$llm" switch glimmer
    [ "$status" -ne 0 ]
    [ "$(<"$HOME/log")" = $'stop gemma-ara\nup glimmer\nstop glimmer\nstart gemma-ara' ]
}
