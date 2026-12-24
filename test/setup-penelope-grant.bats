#!/usr/bin/env bats

load helpers

setup() {
    export HOME="${BATS_TEST_TMPDIR}/home"
    export GHQ_ROOT="${HOME}/src"
    export PATH="${BATS_TEST_TMPDIR}/bin:/usr/bin:/bin"
    export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid
    export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid
    export UPSTREAM="${BATS_TEST_TMPDIR}/upstream"
    repo=github.com/yuanying/penelope-grant
    clone="${GHQ_ROOT}/${repo}"
    link="${HOME}/bin/penelope-grant"
    installer="${REPO}/bin/setup-penelope-grant.sh"
    mkdir -p "${HOME}/.ssh" "${BATS_TEST_TMPDIR}/bin"
    git init -q -b main "${UPSTREAM}"
    cat > "${UPSTREAM}/Makefile" <<'EOF'
build:
	test -z "$$FAIL_BUILD"
	mkdir -p bin
	touch bin/penelope-grant
	chmod +x bin/penelope-grant
EOF
    git -C "${UPSTREAM}" add Makefile
    git -C "${UPSTREAM}" commit -qm first
    cat > "${BATS_TEST_TMPDIR}/bin/ghq" <<'EOF'
#!/bin/sh
case "$*" in
    'root --all') printf '%s\n' "$HOME/other" "$GHQ_ROOT" ;;
    'get github.com/yuanying/penelope-grant') exec git clone -q "$UPSTREAM" "$GHQ_ROOT/$2" ;;
    *) exit 2 ;;
esac
EOF
    chmod +x "${BATS_TEST_TMPDIR}/bin/ghq"
}

@test "first install builds the missing checkout and links its executable" {
    bash "${installer}"
    [ "$(readlink "${link}")" = "${clone}/bin/penelope-grant" ]
    [ -x "${link}" ]
}

@test "setup builds an existing checkout without fetching or advancing HEAD" {
    ghq get "${repo}"
    before=$(git -C "${clone}" rev-parse HEAD)
    git -C "${UPSTREAM}" commit -qm second --allow-empty

    bash "${installer}"
    [ -x "${link}" ]
    [ "$(git -C "${clone}" rev-parse HEAD)" = "${before}" ]
    [ "$(git -C "${clone}" rev-parse origin/main)" = "${before}" ]
}

# Run the actual setup driver without running unrelated installers.
run_setup() {
    local dir="${BATS_TEST_TMPDIR}/dotfiles/bin"
    mkdir -p "${dir}"
    cp "${REPO}/bin/setup.sh" "${installer}" "${dir}/"
    printf 'touch "$HOME/finished"\n' > "${dir}/setup-skills.sh"
    run bash "${dir}/setup.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *penelope-grant* ]]
    [ -f "${HOME}/finished" ]
    [ ! -L "${link}" ]
}

@test "setup continues without a dangling link when acquisition fails" {
    mv "${UPSTREAM}" "${UPSTREAM}.offline"
    run_setup
}

@test "setup continues without a dangling link when the first build fails" {
    export FAIL_BUILD=1
    run_setup
}
