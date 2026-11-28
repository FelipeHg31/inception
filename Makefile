LOGIN   := $(shell grep '^LOGIN=' srcs/.env | cut -d= -f2)
DATA    := /home/$(LOGIN)/data
COMPOSE := docker compose --env-file srcs/.env -f srcs/docker-compose.yml

all:
	mkdir -p $(DATA)/wordpress $(DATA)/mariadb
	$(COMPOSE) up -d --build

down:
	$(COMPOSE) down

clean:
	$(COMPOSE) down --rmi all

fclean:
	$(COMPOSE) down -v --rmi all
	sudo rm -rf $(DATA)

re: fclean all

.PHONY: all down clean fclean re
