GODOT ?= godot
GODOT_PROJECT := $(CURDIR)/godot-game
GODOT_BUILD := $(GODOT_PROJECT)/build

PROD_ENV_FILE ?= .env.prod

PROD_COMPOSE := COMPOSE_ENV_FILE=$(PROD_ENV_FILE) CONTAINER_PREFIX=ft_prod \
				FRONTEND_PORT=8081 BACKEND_PORT=3001 \
				docker compose -f docker-compose.prod.yml \
				--env-file $(PROD_ENV_FILE) \
				--project-name transcendence-prod

# imports and exports share .godot/ state, so never run them concurrently
.NOTPARALLEL:

run: godot-game
	docker compose up --build

prod: godot-game
	$(PROD_COMPOSE) up --build -d

prod-logs:
	$(PROD_COMPOSE) logs -f

re: godot-game
	docker compose build --no-cache
	docker compose up

init-godot:
	mkdir -p "$(GODOT_BUILD)"
	"$(GODOT)" --headless --path "$(GODOT_PROJECT)" --log-file "$(GODOT_BUILD)/import.log" --editor --import --quit

server: init-godot
	mkdir -p "$(GODOT_BUILD)/server"
	"$(GODOT)" --headless --path "$(GODOT_PROJECT)" --log-file "$(GODOT_BUILD)/export_server.log" --export-release LinuxServer "$(GODOT_BUILD)/server/game-server.x86_64"

webclient: init-godot
	mkdir -p "$(CURDIR)/frontend/public/godot"
	"$(GODOT)" --headless --path "$(GODOT_PROJECT)" --log-file "$(GODOT_BUILD)/export_web.log" --export-release Web "$(CURDIR)/frontend/public/godot/index.html"

godot-game: server webclient

stop:
	docker compose down

stop-prod:
	$(PROD_COMPOSE) down

clean:
	docker compose down -v

.PHONY: run prod prod-logs re stop stop-prod clean init-godot server webclient godot-game
