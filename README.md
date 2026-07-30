*This project has been created as part of the 42 curriculum by ilelmahi.*

# Inception

## Description

Inception builds a small web infrastructure from scratch using Docker. Three
services, each in its own container, each built from a Dockerfile written for
this project — no ready-made images are pulled from DockerHub apart from the
Debian base:

| Service     | Contents                          | Reachable on          |
| ----------- | --------------------------------- | --------------------- |
| `nginx`     | NGINX with TLSv1.2/TLSv1.3 only   | host port **443**     |
| `wordpress` | WordPress + php-fpm 8.2 (no nginx)| `wordpress:9000`, internal |
| `mariadb`   | MariaDB 10.11 (no nginx)          | `mariadb:3306`, internal |

They are wired together by `docker compose` on a private bridge network called
`inception`. NGINX is the single entry point: it is the only container that
publishes a port to the host, and it only speaks TLS. Two named volumes hold
the state — the WordPress database and the WordPress site files — so the data
outlives the containers.

```
                        WWW
                         │ 443 (TLS 1.2 / 1.3)
        ┌────────────────┼─────────────────────────────┐
        │  docker network "inception"                  │
        │                                              │
        │  ┌─────────┐ 3306  ┌───────────┐ 9000  ┌─────┴───┐
        │  │ mariadb │◀─────▶│ wordpress │◀─────▶│  nginx  │
        │  └────┬────┘       └─────┬─────┘       └────┬────┘
        └───────┼──────────────────┼──────────────────┼─────┘
                │                  │                  │
           ┌────▼────┐        ┌────▼──────────────────▼─┐
           │ mariadb │        │        wordpress        │   named volumes,
           │ volume  │        │         volume          │   backed by
           └─────────┘        └─────────────────────────┘   $DATA_PATH
```

## Instructions

Prerequisites: `docker`, `docker compose`, `make`, and an entry in `/etc/hosts`
pointing `ilelmahi.42.fr` at `127.0.0.1`.

```sh
git clone git@github.com:Ielmahi/inception.git
cd inception

cp srcs/.env.example srcs/.env          # then edit it — see DEV_DOC.md
# create secrets/db_password.txt, db_root_password.txt, credentials.txt

make
```

Then open <https://ilelmahi.42.fr>. The certificate is self-signed, so the
browser shows a warning — that is expected here.

`srcs/.env` and `secrets/*.txt` are deliberately **not** in the repository and
must be recreated after cloning. `DEV_DOC.md` explains exactly how.

Available targets: `all` `build` `up` `down` `stop` `start` `re` `logs` `ps`
`clean` `fclean` `prune`.

## Project description

### Design choices

**Debian bookworm as the base image.** The subject asks for the penultimate
stable release of Alpine or Debian. Debian 13 (trixie) is current stable, so
bookworm is the penultimate one. It ships PHP 8.2 and MariaDB 10.11 as
packages, which keeps the Dockerfiles short and reproducible.

**One process per container, as PID 1.** Every entrypoint ends in `exec`, so
the real daemon — `mysqld`, `php-fpm8.2 -F`, `nginx -g 'daemon off;'` —
replaces the shell and becomes PID 1. That matters: PID 1 receives the
`SIGTERM` that `docker stop` sends, so shutdown is clean instead of a 10-second
timeout followed by `SIGKILL`. It is also why none of the containers need
`tail -f`, `sleep infinity`, or a `while true` loop to stay alive; a container
lives exactly as long as its PID 1 does, so the daemon *is* the container.

**Bootstrap once, not on every boot.** Both `mariadb/tools/init.sh` and
`wordpress/tools/entrypoint.sh` check whether their volume already holds data
and skip initialisation if it does. Debian's `mariadb-server` package populates
`/var/lib/mysql` at build time, and Docker copies image content into an empty
named volume — which would make that check believe a fresh database already
existed. The MariaDB Dockerfile therefore empties the directory
(`RUN rm -rf /var/lib/mysql/*`) so the first boot really does start from
nothing.

**Waiting for MariaDB is bounded.** WordPress cannot install until the database
answers, but the wait loop gives up after 60 attempts rather than spinning
forever. A container that exits is visible and gets restarted by the restart
policy; a container that hangs silently is not.

### Virtual Machines vs Docker

A virtual machine emulates hardware and runs a complete guest kernel on top of
a hypervisor. A container shares the host kernel and is only an isolated set of
processes — separated by namespaces (PID, network, mount, user) and limited by
cgroups. So a VM boots in tens of seconds and costs hundreds of megabytes for
the guest OS, while a container starts in milliseconds and costs little beyond
its own files.

The trade-off is the boundary. A VM's isolation is enforced by the hypervisor
and it can run a different kernel entirely — a Linux guest on macOS, for
instance. Containers cannot: everything here runs on one shared Linux kernel,
so a kernel-level escape affects the host. For this project containers are the
right tool because the three services want the same kernel and differ only in
userspace, and because an image is a reproducible build artifact in a way a VM
disk image is not.

### Secrets vs Environment Variables

Environment variables are convenient but leaky. They are visible in
`docker inspect`, inherited by every child process, and easy to commit by
accident. Docker secrets are mounted read-only into the container as files
under `/run/secrets/` and are never written into the image or its metadata.

This project splits them by sensitivity. Non-secret configuration —
`DOMAIN_NAME`, `MYSQL_DATABASE`, `MYSQL_USER`, `DATA_PATH`, the WordPress
usernames and emails — lives in `srcs/.env`. Every password lives in
`secrets/*.txt` and is read from `/run/secrets/` by the entrypoint scripts at
runtime. No password appears in any Dockerfile, in the compose file, or in the
git history.

### Docker Network vs Host Network

With `network_mode: host` a container shares the host's network stack
directly: no isolation, no per-container addresses, and every listening port
lands straight on the host. A user-defined bridge network — the `inception`
network here — gives the containers their own subnet, their own addresses, and
an embedded DNS server, which is why `fastcgi_pass wordpress:9000` and
`--dbhost=mariadb:3306` resolve by service name.

That is also what makes the security requirement enforceable. MariaDB and
WordPress use `expose`, not `ports`, so 3306 and 9000 are reachable from
sibling containers but not from the host or the network beyond it. Only NGINX
publishes anything, and only 443. Host networking would make that impossible,
which is why the subject forbids it, along with the deprecated `--link` flag
that the bridge network's DNS replaces.

### Docker Volumes vs Bind Mounts

A bind mount maps an arbitrary host path into a container. It depends on that
path existing with the right permissions, is not managed by Docker, and does
not appear in `docker volume ls`. A named volume is managed by Docker, has a
lifecycle of its own, and survives `docker compose down` — so the database
outlives every container that used it.

The subject requires named volumes *and* requires their data to sit in
`/home/<login>/data` on the host. Both are satisfied by giving each named
volume `driver_opts` with `type: none, o: bind, device: ${DATA_PATH}/...`:
Docker still manages them as named volumes, but their backing store is the
directory the subject asks for. `DATA_PATH` comes from `srcs/.env`, which is
per-machine and untracked, so the same `docker-compose.yml` works unchanged on
any host.

## Resources

- [Docker documentation](https://docs.docker.com/) — Dockerfile reference, compose file reference, volumes, secrets, networking
- [Docker and PID 1 / zombie reaping](https://blog.phusion.nl/2015/01/20/docker-and-the-pid-1-zombie-reaping-problem/)
- [MariaDB Knowledge Base](https://mariadb.com/kb/en/documentation/) — `mysql_install_db`, `--bootstrap`, server options
- [WP-CLI handbook](https://make.wordpress.org/cli/handbook/) — `core download`, `config create`, `core install`, `user create`
- [nginx documentation](https://nginx.org/en/docs/) — `ngx_http_ssl_module`, `ngx_http_fastcgi_module`
- [Mozilla SSL Configuration Generator](https://ssl-config.mozilla.org/) — TLS protocol and cipher selection

### Use of AI

An AI assistant (Claude) was used on this project for:

- **Reading the subject against the implementation** — cross-checking the
  Dockerfiles, compose file, and scripts for rule violations (forbidden `latest`
  tag, `network_mode: host`, infinite-loop entrypoints, credentials in git).
- **Debugging two concrete failures.** The first: WordPress could not
  authenticate to MariaDB because Debian's package pre-initialises
  `/var/lib/mysql` at build time and Docker copies image content into an empty
  named volume, so the "is this a fresh database?" check was wrong. The second:
  Debian's `nginx.conf` sets `ssl_protocols TLSv1 TLSv1.1 TLSv1.2 TLSv1.3` at
  `http` level, which had to be overridden rather than merely shadowed.
- **Writing the first draft of the Dockerfiles, entrypoint scripts, compose
  file, and Makefile**, which were then run, broken, fixed, and reviewed
  line by line.
- **Drafting this documentation.**

Testing methodology worth recording, since two results were misleading:
`docker kill` does not trigger `restart: always` — Docker treats it as a manual
stop — and `kill -9 1` inside a container does nothing, because the kernel
ignores unhandled signals sent to PID 1 from within its own namespace. Crash
recovery has to be demonstrated with `docker exec <container> kill -TERM 1`.
