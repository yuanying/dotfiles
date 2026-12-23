#!/usr/bin/env bats

load helpers

setup() {
    require script
    script --version 2>/dev/null | grep -q util-linux || skip "requires util-linux script"
    export SHELL=/bin/sh
    export CONSOLE="${REPO}/bin/nemesis-console"
    export PATH="${BATS_TEST_TMPDIR}:${PATH}"
    cat > "${BATS_TEST_TMPDIR}/ssh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" > "${BATS_TEST_TMPDIR}/ssh.args"
exit 42
EOF
    chmod +x "${BATS_TEST_TMPDIR}/ssh"
}

@test "nemesis-console refuses redirected input before connecting" {
    run script -qec '"$CONSOLE" </dev/null' /dev/null </dev/null
    [ "$status" -eq 2 ]
    [[ "$output" == *terminal* ]]
    [ ! -e "${BATS_TEST_TMPDIR}/ssh.args" ]
}

@test "nemesis-console refuses redirected output before connecting" {
    run script -qec '"$CONSOLE" >/dev/null' /dev/null </dev/null
    [ "$status" -eq 2 ]
    [[ "$output" == *terminal* ]]
    [ ! -e "${BATS_TEST_TMPDIR}/ssh.args" ]
}

@test "nemesis-console opens the backend console over interactive SSH and returns its status" {
    run script -qec '"$CONSOLE"' /dev/null </dev/null
    [ "$status" -eq 42 ]
    [ "$(<"${BATS_TEST_TMPDIR}/ssh.args")" = '-t yuanying@ithaca.fraction.lan sudo k3s kubectl --context=default -n natsumi exec -it penelope-nemesis-0 -c backend -- penelope-console' ]
}
