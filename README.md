*This project has been created as part of the 42 curriculum by ilelmahi.*

# Inception

## Description

A small web infrastructure built from scratch with Docker: eight services, each
in its own container, each built from a Dockerfile written for this project.

No ready-made image is pulled: `debian:bookworm` is the only thing that comes
from DockerHub, and every service is installed on top of it from Debian's own
packages. Three components are not packaged by Debian and are fetched during
the build from their upstream release pages instead — wp-cli (`wp-cli.phar`),
Adminer (a single `adminer.php`), and the Portainer release tarball. WordPress
core itself is downloaded by wp-cli at first boot, into its volume.

**Mandatory part**

| Service     | Contents                            | Listens on            |
| ----------- | ----------------------------------- | --------------------- |
| `nginx`     | NGINX, TLSv1.2/TLSv1.3 only         | host port **443**     |
| `wordpress` | WordPress + php-fpm 8.2, no nginx   | `wordpress:9000`, internal |
| `mariadb`   | MariaDB 10.11, no nginx             | `mariadb:3306`, internal |

**Bonus part**

| Service       | Contents                                  | Listens on             |
| ------------- | ----------------------------------------- | ---------------------- |
| `redis`       | Redis, object cache for WordPress         | `redis:6379`, internal |
| `ftp`         | vsftpd, rooted in the WordPress volume    | host port **21** (+ passive 21000–21010) |
| `adminer`     | Adminer 4.8.1 on PHP's built-in server    | host port **8081**     |
| `static_site` | A plain HTML page on its own NGINX, no PHP | host port **8080**    |
| `portainer`   | Portainer CE 2.21.4, container monitoring | host port **9000**     |

`portainer` is the free-choice service. It gives a live view of the whole
stack — container state, resource use, logs, volumes — which is exactly what
this project is about; the subject explicitly allows opening extra ports for
bonus services.

All eight share a private bridge network, `inception`. NGINX is the only way
into the *mandatory* infrastructure, and 443 is the only port it publishes;
`mariadb`, `wordpress` and `redis` publish nothing at all. Three named volumes
hold the database, the site files and Portainer's state, so data outlives the
containers.

```
browser ──HTTPS:443──▶ nginx ──FastCGI:9000──▶ wordpress ──SQL:3306──▶ mariadb
                         │                         │  │                   │
                         │                         │  └──cache:6379──▶ redis
                         └──── wordpress volume ───┤                      │
                                                   │              mariadb volume
                        ftp:21 ───────────────────┘

    adminer:8081 ──SQL──▶ mariadb        static_site:8080 (standalone)
    portainer:9000 ──▶ /var/run/docker.sock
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

The bonus services are reachable at <http://localhost:8080> (static site),
<http://localhost:8081> (Adminer), <http://localhost:9000> (Portainer) and
`ftp://localhost` on port 21.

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

### Design choices in the bonus services

**Redis is a cache, not a database.** Its config sets `save ""` and
`appendonly no`, so nothing is ever written to disk and the container needs no
volume: if Redis dies, WordPress simply rebuilds the cache from MariaDB. The
memory is capped at 256 MB with `allkeys-lru`, so a full cache evicts the
least-recently-used keys instead of refusing writes.

**The FTP account shares www-data's uid.** `/var/www/html` is one volume
mounted into three containers, and WordPress owns it as `www-data` with mode
755. An FTP account with a uid of its own can list that tree but cannot write
to it — vsftpd answers `553 Could not create file`. Creating the account with
`useradd -o -u $(id -u www-data)` makes it the owner rather than a stranger, so
uploads land as files php-fpm can serve. The login name stays distinct, which
is what vsftpd's userlist and PAM actually match on.

**The static site has no interpreter at all.** The subject excludes PHP, so
that container installs nginx and nothing else — there is no `php` binary in
the image. It is the smallest demonstration that a container only needs to hold
the one thing its service does.

**Portainer mounts the Docker socket.** That is what lets it show the live
state of the other containers, and it is also the honest cost of the free-choice
service: a container holding `/var/run/docker.sock` can control the daemon, so
it is effectively root on the host. Acceptable for a local monitoring dashboard
on a throwaway VM, and the reason it publishes only to a port the evaluator
opens deliberately — not something to do on a public machine.

### Virtual Machines vs Docker

A VM runs a full guest kernel on emulated hardware provided by a hypervisor. A
container is an ordinary host process whose view of the system is restricted by
kernel namespaces (PID, mount, network — what it can see) and cgroups (what it
can use). The VM carries its own kernel; the container borrows the host's.

So a VM boots in tens of seconds and costs a whole OS, while a container starts
in milliseconds and costs only its own files. The trade-off is the boundary: a
hypervisor enforces the VM's isolation and can run any OS, whereas containers
all share one kernel, so a kernel-level escape reaches the host. Containers fit
here because all eight services want the same kernel and differ only in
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
- Re-run the whole test plan on the Linux VM after the stack had been developed
  on macOS, which surfaced three defects Docker Desktop had been hiding. Two
  were uid problems: FTP uploads failed with `553` because the FTP account did
  not share `www-data`'s uid, and `make fclean` silently deleted nothing because
  the host user cannot remove trees owned by `mysql` and `www-data` — the `-`
  prefix on the `rm` was swallowing the error. The third was cosmetic: the nginx
  package's placeholder page was being seeded into the WordPress volume.
- Draft this documentation.

Three testing results were misleading and are worth recording. A TLS check
reported all protocols accepted because it grepped for `Cipher is`, which also
matches the failure line `Cipher is (NONE)`. `docker kill` does not trigger
`restart: always` — Docker treats it as a manual stop. And `kill -9 1` inside a
container does nothing, because the kernel ignores unhandled signals sent to
PID 1 from within its own namespace.
