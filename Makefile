COMPOSE := docker compose -f srcs/docker-compose.yml
DATA_PATH := $(shell grep -E '^DATA_PATH=' srcs/.env | cut -d= -f2)
IMAGES := mariadb wordpress nginx redis adminer static_site ftp portainer

all: up

# Docker does not create the host directory backing a bind-backed named volume.
dirs:
	@mkdir -p $(DATA_PATH)/mariadb $(DATA_PATH)/wordpress $(DATA_PATH)/portainer

up: dirs
	$(COMPOSE) up -d --build

down:
	$(COMPOSE) down

re: down up

# Containers, network and volumes.
clean:
	$(COMPOSE) down --volumes --remove-orphans

# clean + images + the persisted data on the host.
fclean: clean
	-docker rmi $(IMAGES)
	-rm -rf $(DATA_PATH)/mariadb $(DATA_PATH)/wordpress $(DATA_PATH)/portainer

.PHONY: all dirs up down re clean fclean
