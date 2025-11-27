$(BUILDDIR)/media-sdk-stamp:
	@echo "$(COLOUR_GREEN)Staging vendor media SDK (modules/libs) if present$(END_COLOUR)"
	@mkdir -p /rootfs/tmp/vendor
	@if [ ! -d /builder/vendor ]; then \
		echo "$(COLOUR_RED)WARNING: ./vendor directory not found; hardware CSI/codec modules will not be copied$(END_COLOUR)"; \
	else \
		[ ! -d /builder/vendor/modules ] || cp -a /builder/vendor/modules /rootfs/tmp/vendor/; \
		[ ! -d /builder/vendor/lib ] || cp -a /builder/vendor/lib /rootfs/tmp/vendor/; \
		[ ! -d /builder/vendor/bin ] || cp -a /builder/vendor/bin /rootfs/tmp/vendor/; \
		[ ! -d /builder/vendor/firmware ] || cp -a /builder/vendor/firmware /rootfs/tmp/vendor/; \
	fi
	@touch $@
