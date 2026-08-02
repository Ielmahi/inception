# User documentation

## What the stack provides

| Service     | Job                                                            |
| ----------- | -------------------------------------------------------------- |
| `nginx`     | The web server, and the only way in — port 443, TLS 1.2 or 1.3. |
| `wordpress` | The website: WordPress on php-fpm.                              |
| `mariadb`   | The database: posts, pages, users, settings.                    |

Plus five extra services:

| Service       | Job                                                     | Where            |
| ------------- | ------------------------------------------------------- | ---------------- |
| `redis`       | Caches WordPress queries so pages load without hitting the database every time. | internal only |
| `ftp`         | Upload and download the website's files directly.       | `ftp://localhost` (port 21) |
| `adminer`     | A web interface for the database.                       | <http://localhost:8081> |
| `static_site` | A plain HTML page, served by its own web server.        | <http://localhost:8080> |
| `portainer`   | A dashboard showing every container, its logs and usage. | <http://localhost:9000> |

The website itself is reachable only through `nginx` on port 443. `wordpress`,
`mariadb` and `redis` publish nothing to the host at all — they talk over a
private Docker network. The four bonus services with a host port are extra
tools, not another way into the website.

## Starting and stopping

Run from the project root.

| Command       | Effect                                                              |
| ------------- | ------------------------------------------------------------------- |
| `make`        | Build if needed, start everything in the background.                  |
| `make down`   | Stop and remove the containers. **Data is kept.**                     |
| `make re`     | Restart from scratch (`down` then `up`).                              |
| `make clean`  | Remove containers, network and volumes. **Site and database go.**     |
| `make fclean` | `clean`, plus the images and the data on disk.                        |

The first `make` takes a few minutes — eight images are built and WordPress is
installed. Allow about 30 seconds after it returns before the site answers:
MariaDB initialises first, and WordPress waits for it.

## Accessing the website

- Site: **https://ilelmahi.42.fr**
- Admin panel: **https://ilelmahi.42.fr/wp-admin**

The domain only resolves if `/etc/hosts` contains:

```
127.0.0.1 ilelmahi.42.fr
```

The browser will warn that the connection is not private. That is expected —
the certificate is self-signed rather than issued by a public authority. Choose
"Advanced" and continue.

## Credentials

Two WordPress accounts:

| Account    | Role          | Can do                                      |
| ---------- | ------------- | ------------------------------------------- |
| `ilelmahi` | administrator | Everything, including settings and plugins  |
| `redouane` | author        | Write and publish their own posts           |

Three more accounts for the extra services:

| Account              | Used for                                                    |
| -------------------- | ----------------------------------------------------------- |
| `FTP_USER`           | Logging in to the FTP server. It lands directly in the website's files. |
| `MYSQL_USER`         | Logging in to Adminer — server `mariadb`, database `wordpress`. |
| *(set on first use)* | Portainer asks you to create its admin account the first time you open it. |

All usernames and passwords live in **`srcs/.env`**, which is local to your
machine and never committed. To read them:

```sh
cat srcs/.env
```

To change the administrator password after installation:

```sh
docker exec wordpress wp --allow-root --path=/var/www/html \
	user update ilelmahi --user_pass='new-password-here'
```

Keep `srcs/.env` out of git. It is already covered by `.gitignore`.

## Checking that everything is running

```sh
docker compose -f srcs/docker-compose.yml ps
```

Expect eight containers, all `Up`. Then:

```sh
curl -sk -o /dev/null -w '%{http_code}\n' https://ilelmahi.42.fr
```

`200` means healthy. `502` means WordPress is still starting or has stopped.
`000` means nginx is unreachable.

Nothing should answer on port 80 — this must fail:

```sh
curl -I --max-time 5 http://ilelmahi.42.fr:80
```

And the extra services should all answer:

```sh
for p in 8080 8081 9000; do curl -s -o /dev/null -w "$p -> %{http_code}\n" http://localhost:$p/; done
```

Logs, the first place to look when something is wrong:

```sh
docker compose -f srcs/docker-compose.yml logs -f
docker logs wordpress
```

## If something goes wrong

**502 Bad Gateway** — WordPress is not answering. Check `docker logs
wordpress`. Normal for up to a minute on a first start.

**Browser cannot find the site** — the `/etc/hosts` entry is missing.

**`make` fails on a missing variable** — `srcs/.env` is absent or incomplete.
See `DEV_DOC.md`.

**Start over completely** — `make fclean && make`. This deletes the site and
the database.

## A note on data

Posts and settings live in three Docker named volumes (database, website files,
and Portainer's own settings), backed by the directory
set as `DATA_PATH` in `srcs/.env`. They survive `make down` and `make re`. They
are deliberately destroyed by `make clean` and `make fclean`.
