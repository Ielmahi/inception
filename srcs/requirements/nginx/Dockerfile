FROM debian:bookworm

ARG DOMAIN_NAME

RUN apt-get update \
	&& apt-get install -y --no-install-recommends nginx openssl \
	&& rm -rf /var/lib/apt/lists/*

# Debian ships an enabled default vhost on port 80; the subject allows 443 only.
RUN rm -f /etc/nginx/sites-enabled/default

# The package also drops a placeholder page in /var/www/html. That path is the
# WordPress volume, and Docker seeds an empty named volume from the image, so
# the placeholder would end up sitting next to the real site.
RUN rm -rf /var/www/html/*

# Debian's nginx.conf permits TLSv1 and TLSv1.1 at http level.
RUN sed -i 's/^\(\s*\)ssl_protocols .*/\1ssl_protocols TLSv1.2 TLSv1.3;/' /etc/nginx/nginx.conf

COPY conf/default.conf /etc/nginx/conf.d/default.conf

# nginx does not expand environment variables in its config, so the domain is
# substituted here instead.
RUN sed -i "s|\${DOMAIN_NAME}|${DOMAIN_NAME}|g" /etc/nginx/conf.d/default.conf

RUN mkdir -p /etc/nginx/ssl \
	&& openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
		-keyout /etc/nginx/ssl/inception.key \
		-out /etc/nginx/ssl/inception.crt \
		-subj "/CN=${DOMAIN_NAME}"

# No `nginx -t` here: nginx resolves fastcgi_pass upstreams when it parses the
# config, and the wordpress container does not exist during the build.

# daemon off: nginx stays in the foreground as PID 1 instead of forking away
# and letting the container exit.
CMD ["nginx", "-g", "daemon off;"]
