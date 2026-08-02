#!/bin/sh
# Install WordPress on first boot, then hand PID 1 to php-fpm.
set -eu

WP="wp --allow-root --path=/var/www/html"

# MariaDB initialises its data directory on first run, which takes a few
# seconds. Wait for it, but give up rather than looping forever.
echo "[wordpress] waiting for mariadb..."
i=0
until mariadb -h mariadb -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" -e 'SELECT 1' >/dev/null 2>&1; do
	i=$((i + 1))
	if [ "$i" -ge 60 ]; then
		echo "[wordpress] mariadb unreachable after 60 attempts, aborting." >&2
		exit 1
	fi
	sleep 1
done
echo "[wordpress] mariadb is up."

# /var/www/html is a named volume, so this only runs on a fresh install.
if [ ! -f /var/www/html/wp-config.php ]; then
	echo "[wordpress] installing WordPress..."

	$WP core download --version=6.7.1

	$WP config create \
		--dbname="$MYSQL_DATABASE" \
		--dbuser="$MYSQL_USER" \
		--dbpass="$MYSQL_PASSWORD" \
		--dbhost=mariadb:3306

	$WP core install \
		--url="https://${DOMAIN_NAME}" \
		--title="Inception" \
		--admin_user="$WP_ADMIN_USER" \
		--admin_password="$WP_ADMIN_PASSWORD" \
		--admin_email="$WP_ADMIN_EMAIL" \
		--skip-email

	# The subject requires a second, non-administrator user.
	$WP user create "$WP_USER" "$WP_USER_EMAIL" \
		--role=author \
		--user_pass="$WP_USER_PASSWORD"

	# Bonus: object cache in redis instead of the database.
	# No --raw here: the host must be written as a quoted string. With --raw it
	# becomes a bare PHP constant and every page fatals.
	$WP config set WP_REDIS_HOST redis
	$WP config set WP_REDIS_PORT 6379 --raw
	$WP plugin install redis-cache --activate
	$WP redis enable

	chown -R www-data:www-data /var/www/html
	echo "[wordpress] installation done."
else
	echo "[wordpress] existing installation found, skipping install."
fi

# exec: php-fpm becomes PID 1. -F keeps it in the foreground, which is how
# a container is meant to stay alive — no tail -f, no sleep infinity.
exec php-fpm8.2 -F
