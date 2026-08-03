COMPOSE := docker compose -f srcs/docker-compose.yml
DATA_PATH := $(shell grep -E '^DATA_PATH=' srcs/.env | cut -d= -f2)
IMAGES := mariadb wordpress nginx redis adminer static_site ftp portainer

all: up

dirs:
	@mkdir -p $(DATA_PATH)/mariadb $(DATA_PATH)/wordpress $(DATA_PATH)/portainer

up: dirs
	$(COMPOSE) up -d --build

down:
	$(COMPOSE) down

re: down up

clean:
	$(COMPOSE) down --volumes --remove-orphans

fclean: clean
	-docker rmi $(IMAGES)
	-docker run --rm -v $(DATA_PATH):/data debian:bookworm \
		rm -rf /data/mariadb /data/wordpress /data/portainer

.PHONY: all dirs up down re clean fclean
