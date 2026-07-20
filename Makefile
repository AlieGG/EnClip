.PHONY: build bundle run test clean verify doctor audit

CONFIGURATION ?= debug
SWIFT_CACHE = $(CURDIR)/.build/clang-module-cache
SWIFT_ENV = CLANG_MODULE_CACHE_PATH="$(SWIFT_CACHE)" SWIFTPM_MODULECACHE_OVERRIDE="$(SWIFT_CACHE)"

doctor:
	scripts/doctor.sh

audit:
	scripts/audit-source.sh

build:
	@mkdir -p "$(SWIFT_CACHE)"
	$(SWIFT_ENV) swift build --disable-sandbox -c $(CONFIGURATION) --product EnClip

test:
	@mkdir -p "$(SWIFT_CACHE)"
	$(SWIFT_ENV) swift test --disable-sandbox -c $(CONFIGURATION)

bundle:
	CONFIGURATION=$(CONFIGURATION) scripts/bundle.sh

verify:
	scripts/verify-bundle.sh build/EnClip.app

run: bundle
	scripts/run.sh build/EnClip.app

clean:
	@test "$(CURDIR)" != "/"
	@test -n "$(CURDIR)"
	rm -rf "$(CURDIR)/.build" "$(CURDIR)/build"
