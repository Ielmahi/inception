FROM debian:bookworm

RUN apt-get update \
	&& apt-get install -y --no-install-recommends vsftpd \
	&& rm -rf /var/lib/apt/lists/*

COPY conf/vsftpd.conf /etc/vsftpd.conf
COPY tools/entrypoint.sh /usr/local/bin/entrypoint.sh

RUN chmod +x /usr/local/bin/entrypoint.sh \
	&& mkdir -p /var/run/vsftpd/empty

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
