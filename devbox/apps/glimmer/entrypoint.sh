#!/bin/sh
set -eu
# Keep the management UI and model controls on container loopback only.
exec /opt/basalt/bin/basalt serve /model/agent.basalt --alias glimmer_1_5 \
    --host 0.0.0.0 --port 8000 --web-host 127.0.0.1 --web-port 8001 \
    --allowed-host glimmer --allowed-host glimmer.poissonnerie.dev \
    --max-context 262144 --max-running 3 --spec 16 --kv int8 \
    --repetition-penalty 1.10 --penalty-last-n 512 \
    --vram-reserve-mib 12288 --vision dynamic "$@"
