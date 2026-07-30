#!/bin/sh
# Generate the TLS certificate on first boot, then hand PID 1 to nginx.
set -eu

CRT=/etc/nginx/ssl/inception.crt
KEY=/etc/nginx/ssl/inception.key

# nginx does not expand environment variables in its config, so inject the
# domain here. Idempotent: after the first pass the placeholder is gone.
sed -i "s|\${DOMAIN_NAME}|${DOMAIN_NAME}|g" /etc/nginx/conf.d/default.conf

if [ ! -f "$CRT" ]; then
	echo "[nginx] generating self-signed certificate for ${DOMAIN_NAME}..."
	openssl req -x509 -nodes -newkey rsa:2048 \
		-days 365 \
		-keyout "$KEY" \
		-out "$CRT" \
		-subj "/C=MA/L=Khouribga/O=42/CN=${DOMAIN_NAME}"
	chmod 600 "$KEY"
fi

nginx -t

# exec + `daemon off`: nginx stays in the foreground as PID 1 instead of
# forking into the background and letting the container exit.
exec nginx -g 'daemon off;'
