FROM debian:bookworm

RUN apt-get update \
	&& apt-get install -y --no-install-recommends mariadb-server \
	&& rm -rf /var/lib/apt/lists/*

COPY conf/50-server.cnf /etc/mysql/mariadb.conf.d/50-server.cnf
COPY tools/init.sh /usr/local/bin/init.sh

# The Debian package initialises /var/lib/mysql at build time. Docker copies
# image content into an empty named volume, which would make init.sh believe
# the database already exists and skip the bootstrap. Start from empty.
RUN rm -rf /var/lib/mysql/*

RUN chmod +x /usr/local/bin/init.sh \
	&& mkdir -p /var/run/mysqld \
	&& chown -R mysql:mysql /var/run/mysqld /var/lib/mysql

EXPOSE 3306

ENTRYPOINT ["/usr/local/bin/init.sh"]
