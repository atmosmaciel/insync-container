# insync-docker — developer & operator tasks.
# Usage: `make help`

IMAGE   ?= ghcr.io/atmosmaciel/insync-docker
TAG     ?= latest
CONTAINER ?= insync
COMPOSE ?= docker compose

.DEFAULT_GOAL := help

.PHONY: help build run up down restart logs shell status authorize \
        manage-sync manage-ignore lint push

help: ## Show this help
	@grep -hE '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

build: ## Build the image locally
	docker build -t $(IMAGE):$(TAG) .

up: ## Start the stack in the background (docker compose)
	$(COMPOSE) up -d

down: ## Stop and remove the stack
	$(COMPOSE) down

restart: ## Recreate the stack (verifies idempotent re-auth)
	$(COMPOSE) down && $(COMPOSE) up -d

logs: ## Follow container logs
	$(COMPOSE) logs -f

shell: ## Open a root shell inside the running container
	docker exec -it $(CONTAINER) bash

status: ## Show Insync sync status (get_status)
	docker exec $(CONTAINER) /usr/local/bin/healthcheck.sh

authorize: ## Re-run idempotent account authorization in the live container
	docker exec $(CONTAINER) /usr/local/bin/insync-authorize

manage-sync: ## Open the selective-sync TUI (use: make manage-sync ARGS=email)
	docker exec -it $(CONTAINER) manage-sync $(ARGS)

manage-ignore: ## Open the ignore-list TUI (use: make manage-ignore ARGS=email)
	docker exec -it $(CONTAINER) manage-ignore $(ARGS)

lint: ## Lint Dockerfile (hadolint) and shell scripts (shellcheck) if available
	@command -v hadolint >/dev/null 2>&1 && hadolint Dockerfile || echo "hadolint not installed — skipping Dockerfile lint"
	@command -v shellcheck >/dev/null 2>&1 && shellcheck -x -P rootfs rootfs/usr/local/bin/* || echo "shellcheck not installed — skipping shell lint"

push: build ## Build and push the image to the registry
	docker push $(IMAGE):$(TAG)
