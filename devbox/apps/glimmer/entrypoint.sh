#!/bin/sh
set -eu
exec muse-inference serve --model /model/model.pte --host 0.0.0.0 --port 8000 "$@"
