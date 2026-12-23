# Shared by the launchers and update-digest.sh.
image_paths() {
    case $1 in
        cuda|rocm|amd64) ;;
        *) echo 'Expected cuda, rocm or amd64' >&2; return 1 ;;
    esac
    repository="registry.fraction.jp/yuanying/devbox-$1"
    pin="$(dirname "${BASH_SOURCE[0]}")/../digests/$1"
}

select_image() {
    local digest
    image_paths "$1"
    pull_args=()
    if [[ $# == 2 && $2 == --local ]]; then
        pull_args=(--pull=never)
        image="devbox-local:$1"
        return
    elif [[ $# != 1 ]]; then
        echo 'Only --local is supported' >&2
        return 1
    fi

    if [[ -f $pin ]]; then
        digest=$(<"$pin")
    fi
    if [[ ! $digest =~ ^sha256:[0-9a-f]{64}$ ]]; then
        echo "No valid $1 digest. See devbox/README.md before updating the pin." >&2
        return 1
    fi
    image="$repository@$digest"
}
