FROM debian:bookworm

RUN apt-get update \
	&& apt-get install -y --no-install-recommends nginx \
	&& rm -rf /var/lib/apt/lists/*

RUN rm -f /etc/nginx/sites-enabled/default

COPY conf/static.conf /etc/nginx/conf.d/static.conf
COPY site/ /var/www/static/

CMD ["nginx", "-g", "daemon off;"]
