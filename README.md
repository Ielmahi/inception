*This project has been created as part of the 42 curriculum by ilelmahi.*

# Inception

## Description

A small web infrastructure built from scratch with Docker: three services, each
in its own container, each built from a Dockerfile written for this project.
Only the Debian base image is pulled from DockerHub.

| Service     | Contents                            | Listens on            |
| ----------- | ----------------------------------- | --------------------- |
| `nginx`     | NGINX, TLSv1.2/TLSv1.3 only         | host port **443**     |
| `wordpress` | WordPress + php-fpm 8.2, no nginx   | `wordpress:9000`, internal |
| `mariadb`   | MariaDB 10.11, no nginx             | `mariadb:3306`, internal |

They share a private bridge network, `inception`. NGINX is the single entry
point and the only container publishing a port. Two named volumes hold the
database and the site files, so data outlives the containers.

```
browser ──HTTPS:443──▶ nginx ──FastCGI:9000──▶ wordpress ──SQL:3306──▶ mariadb
                         │                         │                      │
                         └──── wordpress volume ───┘              mariadb volume
```

## Instructions

Requires `docker`, `docker compose`, `make`, and `127.0.0.1 ilelmahi.42.fr` in
`/etc/hosts`.

```sh
git clone git@github.com:Ielmahi/inception.git
cd inception
cp srcs/.env.example srcs/.env    # then fill it in — see DEV_DOC.md
make
```

Then open <https://ilelmahi.42.fr>. The certificate is self-signed, so the
browser warns; that is expected.

`srcs/.env` is not in the repository and must be recreated after cloning.

Targets: `all` `up` `down` `re` `clean` `fclean`.

## Project description

### Design choices

**Debian bookworm.** The subject asks for the penultimate stable release.
Debian 13 (trixie) is current stable, so bookworm is the one before it. Its
packaged PHP 8.2 and MariaDB 10.11 keep the Dockerfiles short. The tag is
pinned because `latest` is forbidden.

**One process per container, as PID 1.** Every entrypoint ends in `exec`, so
the real daemon — `mysqld`, `php-fpm8.2 -F`, `nginx -g 'daemon off;'` —
replaces the shell. PID 1 receives the `SIGTERM` that `docker stop` sends, so
shutdown is clean rather than a timeout followed by `SIGKILL`. It is also why
no container needs `tail -f` or `sleep infinity`: a container lives exactly as
long as its PID 1, so the daemon *is* the container.

**Runtime setup, not build-time, for anything under a volume.** A volume mount
hides whatever the image put at that path, so `init.sh` prepares
`/var/lib/mysql` and the WordPress entrypoint installs into `/var/www/html` at
runtime. A `chown` in the Dockerfile would be silently discarded. This also
matters for ownership: the host directory behind each volume is created by the
Makefile and arrives owned by the host user, not by `mysql`.

**Initialise once.** Both entrypoints check whether their volume already holds
data. Debian's `mariadb-server` package populates `/var/lib/mysql` at build
time and Docker copies image content into an empty named volume, which would
defeat that check — so the MariaDB Dockerfile empties the directory first.

**A bounded wait for the database.** `depends_on` waits for the container to
start, not for MariaDB to accept connections, so WordPress polls. The loop
gives up after 60 attempts: a container that exits is visible and gets
restarted, one that hangs silently is not.

### Virtual Machines vs Docker

A VM runs a full guest kernel on emulated hardware provided by a hypervisor. A
container is an ordinary host process whose view of the system is restricted by
kernel namespaces (PID, mount, network — what it can see) and cgroups (what it
can use). The VM carries its own kernel; the container borrows the host's.

So a VM boots in tens of seconds and costs a whole OS, while a container starts
in milliseconds and costs only its own files. The trade-off is the boundary: a
hypervisor enforces the VM's isolation and can run any OS, whereas containers
all share one kernel, so a kernel-level escape reaches the host. Containers fit
here because the three services want the same kernel and differ only in
userspace, and because an image is a reproducible build artifact.

### Secrets vs Environment Variables

Docker secrets are mounted read-only as files under `/run/secrets/` and never
enter the image or its metadata. Environment variables are simpler but leakier:
they appear in `docker inspect`, are inherited by every child process, and are
easy to commit by accident.

This project uses environment variables, supplied by `srcs/.env` through the
compose `environment:` block. `.env` is gitignored, so no credential reaches
the repository — the requirement the subject actually enforces. The cost is the
exposure above: `docker inspect wordpress` shows the passwords in plain text.
For a production system holding real user data, secrets would be the correct
choice; here the whole stack is local and rebuilt from scratch on demand.

### Docker Network vs Host Network

`network_mode: host` gives a container the host's network stack: no isolation,
and every listening port lands directly on the host. A user-defined bridge
network gives the containers their own subnet and an embedded DNS server, which
is why `fastcgi_pass wordpress:9000` and `--dbhost=mariadb:3306` resolve by
service name with no IP address anywhere in the project.

It is also what makes the security rule enforceable. MariaDB and WordPress use
`expose`, so 3306 and 9000 are reachable only by sibling containers; only NGINX
uses `ports`, and only for 443. Host networking would publish everything, hence
the ban — along with the deprecated `--link`, which bridge DNS replaces.

### Docker Volumes vs Bind Mounts

A bind mount maps an arbitrary host path into a container. It is not managed by
Docker, does not appear in `docker volume ls`, and depends on that path
existing. A named volume has a lifecycle of its own and survives
`docker compose down`.

The subject requires named volumes *and* their data to sit in
`/home/<login>/data`. Both hold at once by giving each named volume
`driver_opts` with `type: none, o: bind, device: ${DATA_PATH}/...`: Docker
manages them as named volumes, but the backing store is the required directory.
`DATA_PATH` comes from `srcs/.env`, so the same compose file works on any host.

## Resources

- [Docker documentation](https://docs.docker.com/) — Dockerfile and compose reference, volumes, networking
- [Docker and the PID 1 zombie-reaping problem](https://blog.phusion.nl/2015/01/20/docker-and-the-pid-1-zombie-reaping-problem/)
- [MariaDB Knowledge Base](https://mariadb.com/kb/en/documentation/) — `mysql_install_db`, `--bootstrap`
- [WP-CLI handbook](https://make.wordpress.org/cli/handbook/)
- [nginx documentation](https://nginx.org/en/docs/) — `ngx_http_ssl_module`, `ngx_http_fastcgi_module`

### Use of AI

An AI assistant (Claude) was used to:

- Draft the Dockerfiles, entrypoint scripts, compose file and Makefile, which
  were then run, broken, fixed and reviewed line by line.
- Cross-check the implementation against the subject's rules — forbidden
  `latest` tag, `network_mode: host`, infinite-loop entrypoints, credentials in
  git.
- Debug two failures: WordPress could not authenticate because Docker copies an
  image's pre-populated `/var/lib/mysql` into an empty named volume, defeating
  the "fresh database?" check; and Debian's `nginx.conf` permits `TLSv1` and
  `TLSv1.1` at `http` level, which had to be overridden rather than shadowed.
- Identify that a `chown` on a volume path in a Dockerfile is dead code, since
  the mount hides the image layer — the cause of a latent Linux-only failure.
- Draft this documentation.

Three testing results were misleading and are worth recording. A TLS check
reported all protocols accepted because it grepped for `Cipher is`, which also
matches the failure line `Cipher is (NONE)`. `docker kill` does not trigger
`restart: always` — Docker treats it as a manual stop. And `kill -9 1` inside a
container does nothing, because the kernel ignores unhandled signals sent to
PID 1 from within its own namespace.
