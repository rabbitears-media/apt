# CI and the publish workflow run these same targets. They need Linux with
# apt-utils, gpg, gh, curl and Docker; `make deps` installs nfpm.

NFPM_VERSION := 2.49.2
TOOLS := $(CURDIR)/build/tools
NFPM := $(TOOLS)/nfpm

# The server releases to package: the newest COUNT.
COUNT ?= 3
VERSIONS ?= $(shell scripts/versions.sh $(COUNT))

# The images every install test runs in: each supported release.
IMAGES ?= debian:12 debian:13 ubuntu:22.04 ubuntu:24.04 ubuntu:26.04 ubuntu:rolling

.DEFAULT_GOAL := help
.PHONY: help deps build site check-published test-key lint test test-install test-live clean

help: ## Print this target list
	@grep -hE '^[a-z0-9-]+:.*##' $(MAKEFILE_LIST) \
		| sort -t: -k1,1 \
		| awk 'BEGIN {FS = ":.*## "}; {printf "  %-14s %s\n", $$1, $$2}'

deps: ## Install nfpm into build/tools, and apt-utils if missing
	scripts/install-nfpm.sh $(NFPM_VERSION) $(TOOLS)
	command -v apt-ftparchive >/dev/null || sudo apt-get install -y -qq --no-install-recommends apt-utils

build: ## Build the packages of VERSIONS (default: the newest COUNT) into build/debs
	NFPM=$(NFPM) scripts/build-debs.sh $(VERSIONS)

site: ## Lay out and sign the repository in build/site; needs SIGNING_KEY
	scripts/build-repo.sh

check-published: ## Fail if build/site changes the bytes of a file the live repository serves
	scripts/check-published.sh https://rabbitears-media.github.io/apt

test-key: ## Make build/test-key.asc, a throwaway signing key for tests
	scripts/test-key.sh build/test-key.asc

lint: ## Check the scripts and maintainer scripts
	shellcheck -x scripts/*.sh packages/rabbit-ears/postinst packages/rabbit-ears/prerm packages/rabbit-ears/postrm

test: lint ## Build the newest two releases, sign with a throwaway key, and test them in IMAGES
	$(MAKE) --no-print-directory build COUNT=2
	$(MAKE) --no-print-directory test-key
	SIGNING_KEY="$$(cat build/test-key.asc)" $(MAKE) --no-print-directory site
	$(MAKE) --no-print-directory test-install

test-install: ## Install, upgrade, remove and purge from build/site in each of IMAGES
	UPGRADE=1 scripts/test-install.sh $(IMAGES)

test-live: ## Install from the published repository, as the README says, in each of IMAGES
	LIVE=1 scripts/test-install.sh $(IMAGES)

clean: ## Remove build products
	rm -rf build
