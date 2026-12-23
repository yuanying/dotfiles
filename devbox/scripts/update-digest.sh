#!/usr/bin/env bash
set -eo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/image.sh"
image_paths "$1"
# Only the top-level digest, not a platform entry in a multi-platform index.
digest=$(docker buildx imagetools inspect "$repository:latest" | awk '$1 == "Digest:" {print $2}')
if [[ ! $digest =~ ^sha256:[0-9a-f]{64}$ ]]; then
    echo "No valid manifest digest for $repository:latest" >&2
    exit 1
fi
mkdir -p "$(dirname "$pin")"
printf '%s\n' "$digest" > "$pin"
echo "$repository@$digest"
