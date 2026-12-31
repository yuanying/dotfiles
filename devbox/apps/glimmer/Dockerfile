FROM nvidia/cuda:13.5.1-runtime-ubuntu24.04
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl python3 python3-venv \
    && rm -rf /var/lib/apt/lists/* \
    && python3 -m venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH
# renovate: datasource=github-releases depName=jesdga95/basalt extractVersion=^v(?<version>.+)$
ARG BASALT_VERSION=0.12.0
WORKDIR /opt/basalt
# The release checks its Python environment against its own lock at startup.
RUN curl -fsSL --retry 3 "https://github.com/jesdga95/basalt/releases/download/v${BASALT_VERSION}/basalt-v${BASALT_VERSION}-linux-x64.tar.gz" -o /tmp/basalt.tgz \
    && tar xzf /tmp/basalt.tgz --strip-components=1 \
    && rm /tmp/basalt.tgz \
    && python -c 'import tomllib; print(*tomllib.load(open("pyproject.toml", "rb"))["project"]["dependencies"], sep="\n")' > /tmp/requirements.txt \
    && pip install --no-cache-dir -r /tmp/requirements.txt \
    && bin/basalt serve --help > /dev/null
ENV HOME=/tmp PYTHONDONTWRITEBYTECODE=1 NVIDIA_DRIVER_CAPABILITIES=compute,utility
COPY entrypoint.sh /usr/local/bin/
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
