#!/usr/bin/env bats

setup() {
    export HOME="$BATS_TEST_TMPDIR/home"
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
    settings="$HOME/.gemini/antigravity-cli/settings.json"
    mkdir -p "$(dirname "$settings")" "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/bash\nexit 0\n' > "$BATS_TEST_TMPDIR/bin/agy"
    printf '#!/bin/bash\nexit 0\n' > "$BATS_TEST_TMPDIR/bin/herdr"
    chmod +x "$BATS_TEST_TMPDIR/bin/agy" "$BATS_TEST_TMPDIR/bin/herdr"
    SETUP="$BATS_TEST_DIRNAME/../bin/setup-antigravity-settings.sh"
}

@test "applying dotfiles keeps trusted workspaces while updating managed preferences" {
    printf '%s\n' '{"trustedWorkspaces":["/work/project"],"useG1Credits":true}' > "$settings"

    run bash "$SETUP"
    [ "$status" -eq 0 ]
    jq -e '.trustedWorkspaces == ["/work/project"] and .useG1Credits == false' "$settings"
}

@test "setup adds only a home-relative read grant to existing permissions" {
    printf '%s\n' '{"permissions":{"allow":["command(git status)"],"deny":["write_file(*)"]}}' > "$settings"

    run bash "$SETUP"
    [ "$status" -eq 0 ]
    jq -e --arg rule "read_file($HOME/.agents)" \
        '.permissions == {allow: ["command(git status)", $rule], deny: ["write_file(*)"]}' "$settings"
}

@test "an invalid local settings file is not overwritten" {
    printf '{broken\n' > "$settings"

    run bash "$SETUP"
    [ "$status" -ne 0 ]
    [ "$(< "$settings")" = '{broken' ]
}
