FROM debian:bookworm

RUN apt-get update \
	&& apt-get install -y --no-install-recommends mariadb-server \
	&& rm -rf /var/lib/apt/lists/*

COPY conf/50-server.cnf /etc/mysql/mariadb.conf.d/50-server.cnf
COPY tools/init.sh /usr/local/bin/init.sh

# The Debian package initialises /var/lib/mysql at build time, and Docker copies
# image content into an empty named volume — which would make init.sh believe a
# database already exists and skip setup. Start from a genuinely empty datadir.
RUN rm -rf /var/lib/mysql/*

# The Debian package initialises /var/lib/mysql at build time. Docker copies
# Note: /var/lib/mysql is deliberately NOT prepared here. It is a volume, so the
# mount would hide anything written at build time — init.sh does it at runtime.
RUN chmod +x /usr/local/bin/init.sh

ENTRYPOINT ["/usr/local/bin/init.sh"]
