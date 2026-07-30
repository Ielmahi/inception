# User documentation

For someone who wants to run this stack and use the website, not modify it.

## What the stack provides

Three services running in three containers:

| Service     | What it does                                                        |
| ----------- | ------------------------------------------------------------------- |
| `nginx`     | The web server. The only way in, on port 443, over TLS 1.2 or 1.3.  |
| `wordpress` | The website itself: WordPress running on php-fpm.                    |
| `mariadb`   | The database, holding all posts, pages, users, and settings.         |

Only `nginx` is reachable from outside. `wordpress` and `mariadb` talk to each
other on a private Docker network and are not exposed to the host.

## Starting and stopping

All commands are run from the project root.

| Command      | Effect                                                                 |
| ------------ | ---------------------------------------------------------------------- |
| `make`       | Build the images if needed and start everything in the background.      |
| `make down`  | Stop and remove the containers. **Data is kept.**                       |
| `make stop`  | Pause the containers without removing them.                             |
| `make start` | Start containers that were stopped.                                     |
| `make re`    | Restart everything from scratch (`down` then `up`).                     |
| `make clean` | Remove containers, network, and volumes. **The site and database go.**  |
| `make fclean`| `clean`, plus delete the built images and the data on disk.             |

The first `make` takes a few minutes: it builds three images and installs
WordPress. Later runs start in seconds.

After `make`, give it about 30 seconds before the site answers — MariaDB
initialises its database first, and WordPress waits for it.

## Accessing the website

- Website: **https://ilelmahi.42.fr**
- Administration panel: **https://ilelmahi.42.fr/wp-admin**

The domain only works if it is in your `/etc/hosts`:

```
127.0.0.1 ilelmahi.42.fr
```

Your browser will warn that the connection is not private. That is expected:
the certificate is self-signed rather than issued by a public authority.
Choose "Advanced" and continue.

## Credentials

There are two WordPress accounts:

| Account    | Role          | Can do                                     |
| ---------- | ------------- | ------------------------------------------ |
| `ilelmahi` | administrator | Everything, including settings and plugins |
| `redouane` | author        | Write and publish their own posts          |

Usernames are set in `srcs/.env`. **Passwords are never stored in the
repository.** They live in two local files that you create yourself:

| File                          | Holds                                              |
| ----------------------------- | -------------------------------------------------- |
| `secrets/credentials.txt`     | `WP_ADMIN_PASSWORD=` and `WP_USER_PASSWORD=`        |
| `secrets/db_password.txt`     | The database password used by WordPress             |
| `secrets/db_root_password.txt`| The MariaDB root password                           |

To read the WordPress passwords:

```sh
cat secrets/credentials.txt
```

To change the administrator password after installation:

```sh
docker exec wordpress wp --allow-root --path=/var/www/html \
	user update ilelmahi --user_pass='new-password-here'
```

Keep these files out of git. They are already covered by `.gitignore`; if you
add new secret files, add them there too.

## Checking that everything is running

Are all three containers up?

```sh
make ps
```

Expect three lines, all showing `Up`:

```
NAME        STATUS
mariadb     Up 2 minutes
nginx       Up 2 minutes
wordpress   Up 2 minutes
```

Is the site answering?

```sh
curl -sk -o /dev/null -w '%{http_code}\n' https://ilelmahi.42.fr
```

`200` means the stack is healthy. `502` usually means WordPress is still
starting or has stopped; `000` means nginx is not reachable at all.

Is TLS configured correctly? These must fail:

```sh
curl -I http://ilelmahi.42.fr:80          # nothing listens on port 80
```

Watching the logs, which is the first thing to do when something is wrong:

```sh
make logs                  # all services, follow mode, Ctrl-C to quit
docker logs mariadb        # one service
docker logs wordpress
docker logs nginx
```

## If something goes wrong

**The site shows 502 Bad Gateway.** WordPress is not answering nginx. Check
`docker logs wordpress`. On a first start this is normal for up to a minute
while it waits for the database.

**The browser cannot find the site.** The `/etc/hosts` entry is missing. See
"Accessing the website" above.

**`make` fails saying `srcs/.env` is missing.** You have not created your
environment file yet — see `DEV_DOC.md`.

**Everything is broken and you do not mind losing the site.** `make fclean`
followed by `make` rebuilds from nothing.

## A note on data

Your posts and settings live in two Docker named volumes, backed by the
directory set as `DATA_PATH` in `srcs/.env`. They survive `make down` and
`make re`. They do **not** survive `make clean` or `make fclean`, both of which
delete the volumes deliberately.
