# insync-docker — developer & operator tasks.
# Usage: `make help`

IMAGE     ?= ghcr.io/atmosmaciel/insync-docker
TAG       ?= latest
PLATFORM  ?= linux/amd64
CONTAINER ?= insync
COMPOSE   ?= docker compose
HOST_OS   := $(shell uname -s)

.DEFAULT_GOAL := help

.PHONY: help check-linux build up down restart logs shell status authorize \
        manage-sync manage-ignore lint push

help: ## Show this help
	@grep -hE '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

check-linux: ## Verify host OS is Linux
	@if [ "$(HOST_OS)" != "Linux" ]; then \
		echo "ERROR: insync-docker supports Linux hosts only (detected: $(HOST_OS)). macOS and other non-Linux hosts are not supported." >&2; \
		exit 1; \
	fi

build: check-linux ## Build the image locally (linux/amd64)
	docker build --platform $(PLATFORM) -t $(IMAGE):$(TAG) .

up: check-linux ## Start the stack in the background (docker compose)
	$(COMPOSE) up -d

down: check-linux ## Stop and remove the stack
	$(COMPOSE) down

restart: check-linux ## Recreate the stack (verifies idempotent re-auth)
	$(COMPOSE) down && $(COMPOSE) up -d

logs: check-linux ## Follow container logs
	$(COMPOSE) logs -f

shell: check-linux ## Open a root shell inside the running container
	docker exec -it $(CONTAINER) bash

status: check-linux ## Show Insync sync status (get_status)
	docker exec $(CONTAINER) /usr/local/bin/healthcheck.sh

authorize: check-linux ## Re-run idempotent account authorization in the live container
	docker exec $(CONTAINER) /usr/local/bin/insync-authorize

manage-sync: check-linux ## Open the selective-sync TUI (use: make manage-sync ARGS=email)
	docker exec -it $(CONTAINER) manage-sync $(ARGS)

manage-ignore: check-linux ## Open the ignore-list TUI (use: make manage-ignore ARGS=email)
	docker exec -it $(CONTAINER) manage-ignore $(ARGS)

lint: check-linux ## Lint Dockerfile (hadolint) and shell scripts (shellcheck) if available
	@command -v hadolint >/dev/null 2>&1 && hadolint Dockerfile || echo "hadolint not installed - skipping Dockerfile lint"
	@command -v shellcheck >/dev/null 2>&1 && shellcheck -x -P rootfs rootfs/usr/local/bin/* || echo "shellcheck not installed - skipping shell lint"

push: check-linux build ## Build and push the image to the registry
	docker push $(IMAGE):$(TAG)
