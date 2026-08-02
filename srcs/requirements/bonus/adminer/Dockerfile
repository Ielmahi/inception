FROM debian:bookworm

RUN apt-get update \
	&& apt-get install -y --no-install-recommends \
		php8.2-cli php8.2-mysql curl ca-certificates \
	&& rm -rf /var/lib/apt/lists/*

# Adminer is a single PHP file, so there is nothing architecture specific.
RUN mkdir -p /var/www/adminer \
	&& curl -fsSL -o /var/www/adminer/index.php \
		https://github.com/vrana/adminer/releases/download/v4.8.1/adminer-4.8.1.php

WORKDIR /var/www/adminer

# PHP's built-in server, in the foreground as PID 1.
CMD ["php", "-S", "0.0.0.0:8080", "-t", "/var/www/adminer"]
