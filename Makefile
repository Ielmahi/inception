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
#
# The data is deleted from inside a throwaway container rather than with a
# plain rm: the trees are owned by the uids that wrote them (mysql, www-data),
# so the host user gets "Permission denied" and fclean would silently leave a
# stale database behind. debian:bookworm is the base image every service is
# built from; BuildKit keeps it in the build cache rather than as a tagged
# image, so this may pull it once.
fclean: clean
	-docker rmi $(IMAGES)
	-docker run --rm -v $(DATA_PATH):/data debian:bookworm \
		rm -rf /data/mariadb /data/wordpress /data/portainer

.PHONY: all dirs up down re clean fclean
