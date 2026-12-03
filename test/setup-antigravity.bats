#!/usr/bin/env bats

setup() {
    export HOME="$BATS_TEST_TMPDIR/home"
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
    mkdir -p "$HOME/.local/bin" "$BATS_TEST_TMPDIR/bin"
    SETUP="$BATS_TEST_DIRNAME/../bin/mac/setup-antigravity.sh"
}

@test "setup installs agy without letting the upstream installer edit the linked zshrc" {
    printf '# dotfiles zshrc\n' > "$BATS_TEST_TMPDIR/zshrc"
    ln -s "$BATS_TEST_TMPDIR/zshrc" "$HOME/.zshrc"

    cat > "$BATS_TEST_TMPDIR/bin/curl" <<'EOF'
#!/bin/bash
for arg; do output=$arg; done
cat > "$output" <<'INSTALLER'
#!/bin/bash
set -e
mkdir -p "$HOME/.local/bin"
printf '#!/bin/bash\necho 1.2.3\n' > "$HOME/.local/bin/agy"
echo '# Added by installer' >> "${ZDOTDIR:-$HOME}/.zshrc"
INSTALLER
EOF
    chmod +x "$BATS_TEST_TMPDIR/bin/curl"

    run bash "$SETUP"
    [ "$status" -eq 0 ]
    run "$HOME/.local/bin/agy" --version
    [ "$status" -eq 0 ]
    [ "$output" = '1.2.3' ]
    [ "$(< "$HOME/.zshrc")" = '# dotfiles zshrc' ]
}

@test "setup succeeds offline when agy is already installed" {
    printf '#!/bin/bash\necho existing\n' > "$HOME/.local/bin/agy"
    printf '#!/bin/bash\nexit 7\n' > "$BATS_TEST_TMPDIR/bin/curl"
    chmod +x "$HOME/.local/bin/agy" "$BATS_TEST_TMPDIR/bin/curl"

    run bash "$SETUP"
    [ "$status" -eq 0 ]
    [ "$("$HOME/.local/bin/agy")" = existing ]
}
