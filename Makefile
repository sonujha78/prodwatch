# prodwatch: one command for each common task. Run `make` to see them all.
.RECIPEPREFIX = >
.DEFAULT_GOAL := help

COMPOSE := docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml
PY := $(if $(wildcard .venv/bin/python),.venv/bin/python,python3)

.PHONY: help setup venv up down ps logs lint test smoke deploy backup restore drift ansible urls destroy

help: ## Show this list
> @echo "prodwatch commands:"
> @grep -hE '^[a-zA-Z0-9_%-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "} {printf "  %-16s %s\n", $$1, $$2}'

setup: ## Create deploy/.env from the example if it is missing
> @test -f deploy/.env || { cp deploy/.env.example deploy/.env && echo "created deploy/.env (edit the passwords if you like)"; }

venv: ## Create the Python virtualenv and install test dependencies
> python3 -m venv .venv
> .venv/bin/pip install -q -r tests/requirements.txt ruff

up: setup ## Start the whole stack and provision the probe with Terraform
> $(COMPOSE) up -d --build
> ./scripts/tf.sh init -input=false
> ./scripts/tf.sh apply -auto-approve -input=false
> @echo "Stack is starting. Run 'make smoke' in about a minute."

down: ## Stop the stack (data volumes are kept)
> $(COMPOSE) down

ps: ## Show container status
> $(COMPOSE) ps

logs: ## Follow logs, e.g. make logs SERVICE=api
> $(COMPOSE) logs -f --tail 50 $(SERVICE)

lint: ## Lint the Python code
> $(PY) -m ruff check app tests

test: ## Run the unit tests
> $(PY) -m pytest tests -q

smoke: ## End-to-end check of the running stack
> ./scripts/smoke.sh

deploy: ## Deploy an API version with smoke test and rollback, e.g. make deploy VERSION=v5
> @test -n "$(VERSION)" || { echo "usage: make deploy VERSION=v5"; exit 1; }
> ./scripts/deploy.sh $(VERSION)

backup: ## Take a verified PostgreSQL backup
> ./scripts/backup.sh

restore: ## Restore test of a backup, e.g. make restore FILE=backups/x.sql.gz
> @test -n "$(FILE)" || { echo "usage: make restore FILE=backups/<file>.sql.gz"; exit 1; }
> ./scripts/restore.sh $(FILE)

drift: ## Check whether the infrastructure matches the Terraform code
> ./scripts/drift_check.sh

ansible: ## Prepare the environment with Ansible (add ARGS="--check --diff" to preview)
> ./scripts/ansible.sh $(ARGS)

incident-%: ## Run an incident drill, e.g. make incident-01 (see incidents/)
> ./incidents/$*-*/trigger.sh

resolve-%: ## Resolve an incident, e.g. make resolve-01
> ./incidents/$*-*/resolve.sh

urls: ## Print the local addresses
> @echo "API (via Nginx)  http://localhost:8080"
> @echo "Grafana          http://localhost:3000   (user admin, password in deploy/.env)"
> @echo "Prometheus       http://localhost:9090"
> @echo "Alertmanager     http://localhost:9094"

destroy: ## DELETE all prodwatch containers, volumes and built images (asks first)
> @read -r -p "This deletes ALL prodwatch containers, volumes and built images. Type 'yes' to continue: " a; [ "$$a" = "yes" ] || { echo "aborted"; exit 1; }
> -./scripts/tf.sh destroy -auto-approve -input=false
> -docker rm -f prodwatch-rogue-clients
> $(COMPOSE) down -v --remove-orphans
> -docker rmi $$(docker images --format '{{.Repository}}:{{.Tag}}' | grep -E '^prodwatch-(api|worker|ansible):')
