#!/usr/bin/env bats

bats_require_minimum_version 1.5.0
load helpers

setup() {
    require jq
    export PATH="${BATS_TEST_TMPDIR}:${PATH}"
    cat > "${BATS_TEST_TMPDIR}/ssh" <<'EOF'
#!/bin/sh
case "$*" in
    *'yuanying@ithaca.fraction.lan sudo -n k3s kubectl --context=default -n kube-system create token infra-auditor --duration=1h -o json') ;;
    *) exit 64 ;;
esac
printf '%s\n' "$RESPONSE"
exit "${SSH_STATUS:-0}"
EOF
    chmod +x "${BATS_TEST_TMPDIR}/ssh"
    export RESPONSE='{"status":{"token":"fixture","expirationTimestamp":"2099-01-01T00:00:00Z"}}'
}

@test "ithaca returns a v1 ExecCredential with the lifetime granted by the server" {
    run "${REPO}/bin/ithaca-credential"
    [ "$status" -eq 0 ]
    jq -e '.apiVersion == "client.authentication.k8s.io/v1" and .kind == "ExecCredential"
        and .status.token == "fixture" and .status.expirationTimestamp == "2099-01-01T00:00:00Z"' <<< "$output"
}

@test "a failed ssh session never prints a token even if it received a complete response" {
    export SSH_STATUS=255
    run --separate-stderr "${REPO}/bin/ithaca-credential"
    [ "$status" -ne 0 ]
    [ -z "$output" ]
    [[ "$stderr" != *fixture* ]]
}

@test "ithaca rejects a token with no expiration without disclosing it" {
    export RESPONSE='{"status":{"token":"fixture"}}'
    run --separate-stderr "${REPO}/bin/ithaca-credential"
    [ "$status" -ne 0 ]
    [ -z "$output" ]
    [[ "$stderr" != *fixture* ]]
}
