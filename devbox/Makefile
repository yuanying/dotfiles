IMAGE := registry.fraction.jp/yuanying/devbox

# Held at 24.04 on purpose (updates are disabled in renovate.json)
# renovate: datasource=docker depName=ubuntu versioning=ubuntu
UBUNTU_IMAGE := ubuntu:24.04
# renovate: datasource=docker depName=rocm/dev-ubuntu-24.04 versioning=regex:^(?<major>\d+)\.(?<minor>\d+)\.(?<patch>\d+)-full$
ROCM_IMAGE := rocm/dev-ubuntu-24.04:10.2.0-full
# renovate: datasource=docker depName=nvidia/cuda versioning=regex:^(?<major>\d+)\.(?<minor>\d+)\.(?<patch>\d+)-devel-ubuntu24\.04$
CUDA_IMAGE := nvidia/cuda:13.5.1-devel-ubuntu24.04

.PHONY: image
image:
		docker build \
			--build-arg BASE_IMAGE=$(UBUNTU_IMAGE) \
			--target user_base -t $(IMAGE)-amd64:user_base \
			--target main -t $(IMAGE)-amd64 -t devbox-local:amd64 .

.PHONY: rocm
rocm:
		docker build \
			--build-arg BASE_IMAGE=$(ROCM_IMAGE) \
			--target user_base -t $(IMAGE)-rocm:user_base \
			--target main -t $(IMAGE)-rocm -t devbox-local:rocm .

.PHONY: cuda
cuda:
		docker build \
			--build-arg BASE_IMAGE=$(CUDA_IMAGE) \
			--target user_base -t $(IMAGE)-cuda:user_base \
			--target main -t $(IMAGE)-cuda -t devbox-local:cuda .
