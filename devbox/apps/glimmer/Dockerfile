# Match the export host's glibc 2.39. The AOTI libraries need GLIBC_2.38,
# but glibc 2.41 rejects their executable-stack request at dlopen. Do not
# relax the loader policy with GLIBC_TUNABLES.
FROM ubuntu:24.04
RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 python3-venv ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && python3 -m venv /opt/muse
ENV PATH=/opt/muse/bin:$PATH
# The wheel carries the CUDA worker, libcudart and Glimmer 1.5 tokenizer.
# renovate: datasource=pypi depName=muse-inference
ARG MUSE_INFERENCE_VERSION=0.1.0rc6
RUN pip install --no-cache-dir "muse-inference==${MUSE_INFERENCE_VERSION}" \
    && muse-inference serve --help > /dev/null
ENV HOME=/tmp HF_HUB_OFFLINE=1 NVIDIA_DRIVER_CAPABILITIES=compute,utility
COPY entrypoint.sh /usr/local/bin/
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
