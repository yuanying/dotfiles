# The wheel carries the CUDA worker, libcudart and Glimmer 1.5 tokenizer.
# AOTI libraries exported on Ubuntu 24.04 need GLIBC_2.38 at model load;
# Bookworm's glibc 2.36 can run the CLI but cannot load those libraries.
FROM python:3.12-slim-trixie
# renovate: datasource=pypi depName=muse-inference
ARG MUSE_INFERENCE_VERSION=0.1.0rc6
RUN pip install --no-cache-dir "muse-inference==${MUSE_INFERENCE_VERSION}" \
    && muse-inference serve --help > /dev/null
ENV HOME=/tmp HF_HUB_OFFLINE=1 NVIDIA_DRIVER_CAPABILITIES=compute,utility
COPY entrypoint.sh /usr/local/bin/
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
