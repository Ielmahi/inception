FROM debian:bookworm

RUN apt-get update \
	&& apt-get install -y --no-install-recommends nginx openssl \
	&& rm -rf /var/lib/apt/lists/*

# Debian ships an enabled default vhost on port 80; the subject allows 443 only.
RUN rm -f /etc/nginx/sites-enabled/default

# Debian's nginx.conf permits TLSv1 and TLSv1.1 at http level. Our server block
# already overrides it, but leave no permissive protocol listed anywhere.
RUN sed -i 's/^\(\s*\)ssl_protocols .*/\1ssl_protocols TLSv1.2 TLSv1.3;/' /etc/nginx/nginx.conf

COPY conf/default.conf /etc/nginx/conf.d/default.conf
COPY tools/entrypoint.sh /usr/local/bin/entrypoint.sh

RUN chmod +x /usr/local/bin/entrypoint.sh \
	&& mkdir -p /etc/nginx/ssl /var/www/html

EXPOSE 443

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
