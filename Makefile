NAME    := inception
COMPOSE := docker compose -f srcs/docker-compose.yml
ENV     := srcs/.env

# The named volumes bind to $(DATA_PATH) on the host, and docker will not
# create that directory for us — read it from .env and make it ourselves.
DATA_PATH := $(shell grep -E '^DATA_PATH=' $(ENV) 2>/dev/null | cut -d= -f2)

all: up

$(ENV):
	@echo "srcs/.env is missing. Copy srcs/.env.example to srcs/.env and fill it in."
	@exit 1

dirs: $(ENV)
	@mkdir -p $(DATA_PATH)/mariadb $(DATA_PATH)/wordpress

build: dirs
	$(COMPOSE) build

up: dirs
	$(COMPOSE) up -d --build

down:
	$(COMPOSE) down

stop:
	$(COMPOSE) stop

start:
	$(COMPOSE) start

re: down up

logs:
	$(COMPOSE) logs -f

ps:
	$(COMPOSE) ps

# Remove containers, networks and the project's named volumes.
clean: down
	$(COMPOSE) down --volumes --remove-orphans

# clean + drop the built images and wipe the persisted data on the host.
fclean: clean
	-docker rmi mariadb wordpress nginx
	-rm -rf $(DATA_PATH)/mariadb $(DATA_PATH)/wordpress

prune: fclean
	docker system prune -af

.PHONY: all dirs build up down stop start re logs ps clean fclean prune
