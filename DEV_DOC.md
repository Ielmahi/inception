# Developer documentation

## Setting up from scratch

### Prerequisites

- `docker` and the `docker compose` plugin
- `make`, `git`
- The domain resolving locally:

```sh
sudo sh -c 'echo "127.0.0.1 ilelmahi.42.fr" >> /etc/hosts'
```

### After cloning: recreate the two untracked things

A fresh clone will **not** run. `srcs/.env` and `secrets/*.txt` are excluded
from git on purpose — the subject fails the project outright for credentials
found in the repository. Recreate them:

**1. The environment file**

```sh
cp srcs/.env.example srcs/.env
```

Then edit it:

```sh
DOMAIN_NAME=ilelmahi.42.fr

# Where the named volumes are backed on this host. This is the one value that
# changes per machine.
#   Linux / the school VM : /home/ilelmahi/data
#   macOS                 : /Users/<your-mac-user>/data
DATA_PATH=/home/ilelmahi/data

MYSQL_DATABASE=wordpress
MYSQL_USER=wpuser

WP_ADMIN_USER=ilelmahi            # must not contain admin / administrator
WP_ADMIN_EMAIL=ilelmahi@student.42.fr
WP_USER=redouane
WP_USER_EMAIL=redouane@student.42.fr
```

**2. The secret files**

Three files, no trailing spaces, one value per line:

```sh
printf '%s\n' 'choose-a-db-password'    > secrets/db_password.txt
printf '%s\n' 'choose-a-root-password'  > secrets/db_root_password.txt

cat > secrets/credentials.txt <<'EOF'
WP_ADMIN_PASSWORD=choose-an-admin-password
WP_USER_PASSWORD=choose-a-user-password
EOF

chmod 600 secrets/*.txt
```

`credentials.txt` is parsed with `grep '^WP_ADMIN_PASSWORD=' | cut -d= -f2-`,
so the `KEY=value` format matters. The other two files are read whole with
`cat`, so they must contain nothing but the password.

**3. Build**

```sh
make
```

`make` creates `$DATA_PATH/mariadb` and `$DATA_PATH/wordpress` first — Docker
will not create the backing directory for a bind-backed named volume, and the
mount fails if it is absent.

## Repository layout

```
inception/
├── Makefile                     entry point for every operation
├── README.md  USER_DOC.md  DEV_DOC.md
├── .gitignore                   excludes srcs/.env and secrets/*.txt
├── secrets/
│   ├── *.txt                    LOCAL ONLY, never committed
│   └── *.txt.example            templates, committed
└── srcs/
    ├── .env                     LOCAL ONLY, never committed
    ├── .env.example             template, committed
    ├── docker-compose.yml
    └── requirements/
        ├── mariadb/    Dockerfile, conf/50-server.cnf,   tools/init.sh
        ├── nginx/      Dockerfile, conf/default.conf,    tools/entrypoint.sh
        └── wordpress/  Dockerfile, conf/www.conf,        tools/entrypoint.sh
```

## Build and launch

`make` wraps `docker compose -f srcs/docker-compose.yml`. Compose reads
`srcs/.env` automatically because it sits next to the compose file.

| Target        | Does                                                          |
| ------------- | ------------------------------------------------------------- |
| `make` / `up` | `mkdir` the data dirs, then `up -d --build`                   |
| `build`       | Build images without starting                                 |
| `down`        | Remove containers and network, keep volumes                   |
| `stop`/`start`| Pause / resume without removing                               |
| `re`          | `down` then `up`                                              |
| `logs`        | `logs -f` across all services                                  |
| `ps`          | Container status                                              |
| `clean`       | `down --volumes --remove-orphans`                             |
| `fclean`      | `clean`, remove the three images, delete `$DATA_PATH` contents |
| `prune`       | `fclean` plus `docker system prune -af`                       |

## Managing containers and volumes

```sh
# Shell into a container
docker exec -it wordpress bash
docker exec -it mariadb bash

# Rebuild one service only
docker compose -f srcs/docker-compose.yml build --no-cache nginx
docker compose -f srcs/docker-compose.yml up -d nginx

# Confirm PID 1 is the real daemon and not a shell or a sleep loop
docker exec nginx cat /proc/1/comm        # -> nginx
docker exec wordpress cat /proc/1/comm    # -> php-fpm8.2
docker exec mariadb cat /proc/1/comm      # -> mysqld

# Inspect the database
docker exec -it mariadb mariadb -u root -p"$(cat secrets/db_root_password.txt)"
#   SHOW DATABASES;
#   SELECT User, Host FROM mysql.user;

# WordPress administration through wp-cli
docker exec wordpress wp --allow-root --path=/var/www/html user list
docker exec wordpress wp --allow-root --path=/var/www/html plugin list
docker exec wordpress wp --allow-root --path=/var/www/html post list

# Volumes
docker volume ls
docker volume inspect srcs_mariadb
```

## Where the data lives and how it persists

Two named volumes, declared in `docker-compose.yml` with `driver_opts` so that
Docker manages them as named volumes while their backing store is the directory
the subject requires:

| Volume           | Mounted at        | Backed by                  | Holds                    |
| ---------------- | ----------------- | -------------------------- | ------------------------ |
| `srcs_mariadb`   | `/var/lib/mysql`  | `$DATA_PATH/mariadb`       | The database             |
| `srcs_wordpress` | `/var/www/html`   | `$DATA_PATH/wordpress`     | WordPress core, themes, uploads |

`srcs_wordpress` is mounted into **both** `wordpress` and `nginx` — php-fpm
executes the PHP, and nginx serves the static files from the same tree.

Lifecycle: the volumes survive `make down`, `make stop`, `make re`, and a
reboot. They are destroyed by `make clean` and `make fclean`.

Because the data outlives the containers, both entrypoints are written to
initialise only once:

- `mariadb/tools/init.sh` bootstraps only when `/var/lib/mysql/mysql` is absent.
- `wordpress/tools/entrypoint.sh` installs only when `wp-config.php` is absent.

**A trap worth knowing.** Debian's `mariadb-server` package initialises
`/var/lib/mysql` at *image build time*, and Docker copies image content into an
empty named volume on first use. That made the "is this a fresh database?"
check see a populated directory and skip the bootstrap, so the `wordpress`
database and its user were never created and WordPress could not authenticate.
The MariaDB Dockerfile therefore runs `rm -rf /var/lib/mysql/*` so the volume
genuinely starts empty.

## Verifying a change

```sh
make ps                                    # 3 containers Up
docker volume ls | grep srcs               # 2 named volumes
ls $DATA_PATH/mariadb $DATA_PATH/wordpress # non-empty

curl -sk -o /dev/null -w '%{http_code}\n' https://ilelmahi.42.fr   # 200
curl -I --max-time 5 http://ilelmahi.42.fr:80                      # must fail
```

TLS versions — run this **inside** the container. The host's OpenSSL may
silently negotiate a different version than the flag asks for, which produces
false passes:

```sh
for v in tls1 tls1_1 tls1_2 tls1_3; do
	printf '%-8s ' "$v"
	docker exec nginx sh -c "echo | openssl s_client -connect 127.0.0.1:443 -$v 2>&1 \
		| grep -oE 'New, TLSv[0-9.]+|alert protocol version' | head -1"
done
```

Expected output:

```
tls1     alert protocol version
tls1_1   alert protocol version
tls1_2   New, TLSv1.2
tls1_3   New, TLSv1.3
```

Match on `New, TLSv...` rather than the `Protocol :` summary line — closing
stdin with `echo |` ends the session before that summary is printed for
TLS 1.3, so grepping for `Protocol` silently reports nothing on a working
server.

Persistence and crash recovery:

```sh
docker exec wordpress wp --allow-root --path=/var/www/html \
	post create --post_title='persistence test' --post_status=publish
make down && make up
docker exec wordpress wp --allow-root --path=/var/www/html post list   # still there

docker exec wordpress kill -TERM 1         # container dies on its own
sleep 20
docker inspect wordpress --format '{{.RestartCount}}'    # incremented
```

Two testing traps, both of which look like failures but are not:

- `docker kill` does **not** trigger `restart: always`. Docker treats it as a
  manual stop. Use `docker exec <container> kill -TERM 1` instead.
- `kill -9 1` inside a container does nothing. The kernel ignores signals
  without a handler when they are sent to PID 1 from inside its own namespace.
  `SIGTERM` works because each daemon installs a handler for it.

## Before committing

```sh
# No secrets tracked — both must print nothing
git ls-files | grep -E '(^|/)\.env$|secrets/(db_password|db_root_password|credentials)\.txt$'
git log -p | grep -iE 'password|passwd'

# Entrypoints keep their exec bit through a clone
git ls-files -s | grep tools/          # expect mode 100755
```

If a password ever reaches a commit, fixing the current tip is not enough — the
whole repository history is what gets checked. Rewrite it with `git filter-repo`
and change the password itself.
