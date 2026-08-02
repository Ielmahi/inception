# Developer documentation

## Setting up from scratch

Prerequisites: `docker`, the `docker compose` plugin, `make`, `git`, and

```sh
sudo sh -c 'echo "127.0.0.1 ilelmahi.42.fr" >> /etc/hosts'
```

### After cloning: recreate srcs/.env

A fresh clone will not run. `srcs/.env` holds every password and is excluded
from git on purpose — the subject fails the project for credentials found in
the repository.

```sh
cp srcs/.env.example srcs/.env
```

Then fill it in:

```sh
DOMAIN_NAME=ilelmahi.42.fr

# The one value that changes per machine: where the named volumes are backed.
#   Linux / school VM : /home/ilelmahi/data
#   macOS             : /Users/<your-mac-user>/data
DATA_PATH=/home/ilelmahi/data

MYSQL_DATABASE=wordpress
MYSQL_USER=wpuser

WP_ADMIN_USER=ilelmahi            # must not contain admin / administrator
WP_ADMIN_EMAIL=ilelmahi@student.42.fr
WP_USER=redouane
WP_USER_EMAIL=redouane@student.42.fr

MYSQL_PASSWORD=...
MYSQL_ROOT_PASSWORD=...
WP_ADMIN_PASSWORD=...
WP_USER_PASSWORD=...

# Bonus: the FTP account, whose home is the WordPress volume.
FTP_USER=ftpuser
FTP_PASSWORD=...
```

Every variable is required, and every password must actually be filled in — an
empty value produces a passwordless database user rather than an error.

Then `make`. It creates `$DATA_PATH/mariadb` and `$DATA_PATH/wordpress` first —
Docker does not create the backing directory of a bind-backed named volume, and
the mount fails if it is missing.

## Repository layout

```
inception/
├── Makefile
├── README.md  USER_DOC.md  DEV_DOC.md
├── .gitignore                   excludes srcs/.env
└── srcs/
    ├── .env                     LOCAL ONLY, never committed
    ├── .env.example             template, committed
    ├── docker-compose.yml
    └── requirements/
        ├── mariadb/    Dockerfile, conf/50-server.cnf, tools/init.sh
        ├── nginx/      Dockerfile, conf/default.conf
        ├── wordpress/  Dockerfile, conf/www.conf,      tools/entrypoint.sh
        └── bonus/
            ├── redis/        Dockerfile, conf/redis.conf
            ├── ftp/          Dockerfile, conf/vsftpd.conf, tools/entrypoint.sh
            ├── adminer/      Dockerfile
            ├── static_site/  Dockerfile, conf/static.conf, site/index.html
            └── portainer/    Dockerfile
```

`nginx` has no entrypoint script: everything it needs is baked at build time,
so `CMD ["nginx", "-g", "daemon off;"]` is enough.

## Build and launch

`make` wraps `docker compose -f srcs/docker-compose.yml`. Compose reads
`srcs/.env` automatically because it sits beside the compose file.

| Target   | Does                                                          |
| -------- | ------------------------------------------------------------- |
| `up`     | `mkdir` the data dirs, then `up -d --build`                   |
| `down`   | Remove containers and network, keep volumes                   |
| `re`     | `down` then `up`                                              |
| `clean`  | `down --volumes --remove-orphans`                             |
| `fclean` | `clean`, remove all eight images, delete the data on disk      |

Editing a config file changes nothing until you rebuild — containers run from
the built image. Use `make re`.

## Managing containers and volumes

```sh
docker exec -it wordpress bash
docker compose -f srcs/docker-compose.yml build --no-cache nginx

# PID 1 must be the daemon itself, not a shell or a sleep loop
docker exec nginx cat /proc/1/comm        # -> nginx
docker exec wordpress cat /proc/1/comm    # -> php-fpm8.2
docker exec mariadb cat /proc/1/comm      # -> mysqld

# Database — the password comes from srcs/.env, so source it first
docker exec -it mariadb mariadb -u root -p"$(grep '^MYSQL_ROOT_PASSWORD=' srcs/.env | cut -d= -f2-)"

# WordPress
docker exec wordpress wp --allow-root --path=/var/www/html user list
docker exec wordpress wp --allow-root --path=/var/www/html post list

docker volume ls
```

## Where the data lives

| Volume           | Mounted at        | Backed by              | Holds                           |
| ---------------- | ----------------- | ---------------------- | ------------------------------- |
| `srcs_mariadb`   | `/var/lib/mysql`  | `$DATA_PATH/mariadb`   | The database                    |
| `srcs_wordpress` | `/var/www/html`   | `$DATA_PATH/wordpress` | Core, themes, uploads           |
| `srcs_portainer` | `/data`           | `$DATA_PATH/portainer` | Portainer's users and settings  |

`srcs_wordpress` is mounted into **three** containers: php-fpm executes the
PHP, nginx serves the static files from the same tree, and `ftp` exposes it as
the FTP user's home. That shared mount is why the FTP account is created with
`www-data`'s uid — it has to be able to write files that php-fpm then owns.

The volumes survive `make down`, `make re` and a reboot. `make clean` and
`make fclean` destroy them.

### Two consequences of volumes that shaped the code

**Setup must happen at runtime.** A volume mount hides whatever the image put
at that path, so a `chown` or an install performed in a Dockerfile is silently
discarded. `init.sh` prepares `/var/lib/mysql` and the WordPress entrypoint
installs into `/var/www/html` while the container is running. Ownership matters
here: the host directory is created by the Makefile as your user, not as
`mysql`, and only a runtime `chown` can fix that. On macOS, Docker Desktop
remaps ownership and hides the problem; on Linux it does not.

**Initialisation must be guarded.** `init.sh` bootstraps only when
`/var/lib/mysql/mysql` is absent; the WordPress entrypoint installs only when
`wp-config.php` is absent. Debian's `mariadb-server` package populates
`/var/lib/mysql` at image build time, and Docker copies image content into an
empty named volume — which made the guard see a populated directory and skip
setup, so the database and its user were never created. Hence
`RUN rm -rf /var/lib/mysql/*` in the MariaDB Dockerfile.

## Verifying a change

```sh
docker compose -f srcs/docker-compose.yml ps        # 8 Up
docker volume ls | grep srcs                        # 3 volumes
curl -sk -o /dev/null -w '%{http_code}\n' https://ilelmahi.42.fr   # 200
curl -I --max-time 5 http://ilelmahi.42.fr:80                      # must fail
```

TLS versions — run this **inside** the container, since the host's OpenSSL may
negotiate a different version than the flag requests and produce a false pass:

```sh
for v in tls1 tls1_1 tls1_2 tls1_3; do
	printf '%-8s ' "$v"
	docker exec nginx sh -c "echo | openssl s_client -connect 127.0.0.1:443 -$v 2>&1 \
		| grep -oE 'New, TLSv[0-9.]+|alert protocol version' | head -1"
done
```

Expected:

```
tls1     alert protocol version
tls1_1   alert protocol version
tls1_2   New, TLSv1.2
tls1_3   New, TLSv1.3
```

Match on `New, TLSv...`, not the `Protocol :` summary — closing stdin with
`echo |` ends the session before that summary prints for TLS 1.3, so grepping
for `Protocol` reports nothing on a working server.

Persistence and crash recovery:

```sh
docker exec wordpress wp --allow-root --path=/var/www/html \
	post create --post_title='persistence test' --post_status=publish
make down && make up
docker exec wordpress wp --allow-root --path=/var/www/html post list

docker exec wordpress kill -TERM 1
sleep 20
docker inspect wordpress --format '{{.RestartCount}}'    # incremented
```

Two traps that look like failures but are not:

- `docker kill` does **not** trigger `restart: always`; Docker treats it as a
  manual stop. Use `docker exec <container> kill -TERM 1`.
- `kill -9 1` inside a container does nothing — the kernel ignores signals with
  no handler when they target PID 1 from inside its own namespace. `SIGTERM`
  works because each daemon installs a handler.

## Before committing

```sh
git ls-files | grep -E '(^|/)\.env$'     # must print nothing
git log -p | grep -iE 'password|passwd'  # must print nothing
git ls-files -s | grep tools/            # must show mode 100755
```

If a password reaches a commit, fixing the tip is not enough — the whole
history is what gets checked. Rewrite it with `git filter-repo` and change the
password itself.
