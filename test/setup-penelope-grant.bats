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
    dir="${BATS_TEST_TMPDIR}/dotfiles/bin"
    installer="${dir}/setup-penelope-grant.sh"
    pin="${dir}/penelope-grant.sha"
    mkdir -p "${dir}"
    cp "${REPO}/bin/setup.sh" "${REPO}/bin/setup-penelope-grant.sh" "${dir}/"
    mkdir -p "${HOME}/.ssh" "${BATS_TEST_TMPDIR}/bin"
    git init -q -b main "${UPSTREAM}"
    cat > "${UPSTREAM}/Makefile" <<'EOF'
build:
	test -z "$$FAIL_BUILD"
	mkdir -p bin
	git rev-parse HEAD > bin/penelope-grant
	chmod +x bin/penelope-grant
EOF
    echo /bin/ > "${UPSTREAM}/.gitignore"
    git -C "${UPSTREAM}" add Makefile .gitignore
    git -C "${UPSTREAM}" commit -qm first
    git -C "${UPSTREAM}" rev-parse HEAD > "${pin}"
    cat > "${BATS_TEST_TMPDIR}/bin/ghq" <<'EOF'
#!/bin/sh
case "$*" in
    'root --all') printf '%s\n' "$HOME/other" "$GHQ_ROOT" ;;
    'get github.com/yuanying/penelope-grant') exec git clone -q "$UPSTREAM" "$GHQ_ROOT/$2" ;;
    *) exit 2 ;;
esac
EOF
    printf '#!/bin/sh\necho "${TEST_HOST:-aemilia}"\n' > "${BATS_TEST_TMPDIR}/bin/hostname"
    chmod +x "${BATS_TEST_TMPDIR}/bin/"{ghq,hostname}
    git config --global "url.${UPSTREAM}.insteadOf" "https://${repo}.git"
}

@test "boucherie builds the pin separately without switching the ghq working branch" {
    export TEST_HOST=boucherie
    git -C "${UPSTREAM}" commit -qm second --allow-empty
    ghq get "${repo}"
    git -C "${clone}" checkout -qb topic

    bash "${installer}"
    [ "$(readlink "${link}")" = "${HOME}/.local/lib/penelope-grant/penelope-grant/bin/penelope-grant" ]
    cmp "${pin}" "${link}"
    [ "$(git -C "${clone}" symbolic-ref --short HEAD)" = topic ]
    [ ! -e "${clone}/bin/penelope-grant" ]
}

@test "boucherie prepares a private CA directory even if acquisition fails" {
    export TEST_HOST=boucherie
    mv "${UPSTREAM}" "${UPSTREAM}.offline"
    run_setup
    ca="${HOME}/.config/penelope-grant/ca"
    [ "$(LC_ALL=C ls -ld "${ca}" | cut -c1-10)" = drwx------ ]
}

@test "first install builds the missing checkout and links its executable" {
    bash "${installer}"
    [ "$(readlink "${link}")" = "${clone}/bin/penelope-grant" ]
    [ -x "${link}" ]
}

@test "an older checkout fetches and builds the pinned commit, not the latest" {
    ghq get "${repo}"
    git -C "${UPSTREAM}" commit -qm second --allow-empty
    git -C "${UPSTREAM}" rev-parse HEAD > "${pin}"
    git -C "${UPSTREAM}" commit -qm third --allow-empty

    bash "${installer}"
    cmp "${pin}" "${link}"
    ! git -C "${clone}" symbolic-ref -q HEAD
}

@test "a newer checkout builds the locally available pin offline" {
    git -C "${UPSTREAM}" commit -qm second --allow-empty
    ghq get "${repo}"
    mv "${UPSTREAM}" "${UPSTREAM}.offline"

    bash "${installer}"
    cmp "${pin}" "${link}"
}

@test "untracked work prevents checkout and build" {
    git -C "${UPSTREAM}" commit -qm second --allow-empty
    ghq get "${repo}"
    touch "${clone}/untracked"
    run_setup
    [ "$(git -C "${clone}" symbolic-ref --short HEAD)" = main ]
    [ ! -e "${clone}/bin/penelope-grant" ]
}

@test "setup leaves a topic branch alone even at the pinned commit" {
    ghq get "${repo}"
    git -C "${clone}" checkout -qb topic
    run_setup
    [ "$(git -C "${clone}" symbolic-ref --short HEAD)" = topic ]
    [ ! -e "${clone}/bin/penelope-grant" ]
}

@test "a branch, tag or short SHA cannot substitute for a full commit ID" {
    git -C "${UPSTREAM}" tag release
    ghq get "${repo}"
    for ref in main release "$(git -C "${clone}" rev-parse --short HEAD)"; do
        echo "$ref" > "${pin}"
        run bash "${installer}"
        [ "$status" -ne 0 ]
        [ ! -e "${clone}/bin/penelope-grant" ]
    done
}

@test "an unavailable pin preserves the old link without building another version" {
    ghq get "${repo}"
    git -C "${UPSTREAM}" commit -qm second --allow-empty
    git -C "${UPSTREAM}" rev-parse HEAD > "${pin}"
    mv "${UPSTREAM}" "${UPSTREAM}.offline"
    mkdir -p "${HOME}/bin"
    ln -s previous "${link}"
    run_setup
    [ "$(readlink "${link}")" = previous ]
    [ ! -e "${clone}/bin/penelope-grant" ]
}

# Run the actual setup driver without running unrelated installers.
run_setup() {
    local previous
    previous=$(readlink "${link}" || true)
    printf 'touch "$HOME/finished"\n' > "${dir}/setup-skills.sh"
    run bash "${dir}/setup.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *penelope-grant* ]]
    [ -f "${HOME}/finished" ]
    [ "$(readlink "${link}" || true)" = "${previous}" ]
}

@test "setup continues without a dangling link when acquisition fails" {
    mv "${UPSTREAM}" "${UPSTREAM}.offline"
    run_setup
}

@test "setup does not link a stale executable when the build fails" {
    ghq get "${repo}"
    mkdir -p "${clone}/bin"
    touch "${clone}/bin/penelope-grant"
    chmod +x "${clone}/bin/penelope-grant"
    export FAIL_BUILD=1
    run_setup
}
