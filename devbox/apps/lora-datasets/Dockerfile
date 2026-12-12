# lora-datasets: the UI for tagging source images, preparing training datasets,
# and making local Git commits. The image ships uv and git. It also supplies
# /usr/bin/python3.12 for the mounted wd14 venv. uv keeps the app venv's
# Python under $HOME.

FROM ghcr.io/astral-sh/uv:0.13.6 AS uv

FROM ubuntu:24.04

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates git libstdc++6 python3.12 \
    && rm -rf /var/lib/apt/lists/*

COPY --from=uv /uv /uvx /usr/local/bin/

# The devbox user, so that paths under $HOME resolve and files stay theirs.
# GID 50 is staff, which Ubuntu already has.
RUN useradd -u 501 -g 50 -M -d /home/yuanying -s /bin/bash yuanying
ENV HOME=/home/yuanying \
    USER=yuanying

COPY entrypoint.sh /usr/local/bin/entrypoint.sh

USER 501:50
EXPOSE 8765
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
