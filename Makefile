COMPOSE = docker compose

.PHONY: up down wait setup test test-all test-chaos install

up:
	$(COMPOSE) up -d db rabbitmq toxiproxy wiremock app

wait:
	$(COMPOSE) run --rm dockerize \
		-wait tcp://db:5432 \
		-wait tcp://rabbitmq:5672 \
		-wait http://toxiproxy:8474/version \
		-wait http://wiremock:8080/__admin/mappings \
		-wait http://app/health \
		-timeout 2m

down:
	$(COMPOSE) down --remove-orphans

setup:
	mix deps.get

ecto-setup: wait
	MIX_ENV=test mix ecto.setup

test:
	mix test

test-all: wait
	mix test.all --trace

# Repo must hit Toxiproxy's host-mapped Postgres listen port (not direct 5433).
test-chaos: wait
	POSTGRES_PORT=$${TOXIPROXY_POSTGRES_PORT:-15433} \
	TOXIPROXY_URL=$${TOXIPROXY_URL:-http://localhost:8475} \
	mix test.chaos

# Copy Cursor rules into another project: make install DEST=/path/to/project
DEST ?= .
install:
	@test -n "$(DEST)" || { echo "DEST required"; exit 1; }
	mkdir -p "$(DEST)/.cursor/rules"
	cp -a .cursor/rules/. "$(DEST)/.cursor/rules/"
	@echo "Installed rules → $(DEST)/.cursor/rules"
