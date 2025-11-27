IMAGE_NAME ?= milkv-duos-debian-builder
BOARD ?= duos
STORAGE_TYPE ?= sd
IMAGE_USER ?= $(IMAGE_USER_OVERRIDE)
IMAGE_USER ?= duo
IMAGE_PASSWORD ?= $(IMAGE_PASSWORD_OVERRIDE)
IMAGE_PASSWORD ?= duo

# Use CURDIR so volume mounts are absolute even if PWD is unset
HOST_DIR := $(CURDIR)
APT_CACHE ?= $(HOST_DIR)/apt-cache

.PHONY: builder image clean vendor-extract

builder:
	docker build -t $(IMAGE_NAME) -f scripts/Dockerfile .

image: builder
	mkdir -p image $(APT_CACHE)/archives $(APT_CACHE)/lists
	rm -f image/linux-image-*.deb image/linux-headers-*.deb image/linux-libc-dev*.deb
	docker run --privileged --rm \
		-e BOARD=$(BOARD) \
		-e STORAGE_TYPE=$(STORAGE_TYPE) \
		-e IMAGE_USER=$(IMAGE_USER) \
		-e IMAGE_PASSWORD=$(IMAGE_PASSWORD) \
		-v $(HOST_DIR)/configs:/configs \
		-v $(HOST_DIR)/image:/output \
		-v $(HOST_DIR)/vendor:/builder/vendor:ro \
		-v $(APT_CACHE):/var/cache/apt:rw \
		$(IMAGE_NAME) make BOARD=$(BOARD) STORAGE_TYPE=$(STORAGE_TYPE) IMAGE_USER=$(IMAGE_USER) IMAGE_PASSWORD=$(IMAGE_PASSWORD) image

vendor-extract:
	@test -n "$(IMAGE)" || (echo "Usage: make vendor-extract IMAGE=/path/to/milkv-image.img[.zip]"; exit 1)
	@mkdir -p vendor
	PATTERNS="$$PATTERNS" scripts/vendor/extract_from_image.sh $(IMAGE) vendor

clean:
	rm -rf image

smoke:
	bash scripts/test_smoke.sh
