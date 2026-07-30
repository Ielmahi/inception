#!/bin/sh
# Initialise MariaDB on first boot, then hand PID 1 to mysqld.
set -eu

DB_PASSWORD="$(cat /run/secrets/db_password)"
DB_ROOT_PASSWORD="$(cat /run/secrets/db_root_password)"

# The data directory is a named volume: it survives restarts, so only
# bootstrap when it is genuinely empty.
if [ ! -d /var/lib/mysql/mysql ]; then
	echo "[mariadb] empty data directory, initialising..."
	mysql_install_db --user=mysql --datadir=/var/lib/mysql --skip-test-db >/dev/null

	cat > /tmp/bootstrap.sql <<-EOSQL
		USE mysql;
		FLUSH PRIVILEGES;

		ALTER USER 'root'@'localhost' IDENTIFIED BY '${DB_ROOT_PASSWORD}';
		DELETE FROM mysql.global_priv WHERE User='';
		DROP DATABASE IF EXISTS test;

		CREATE DATABASE IF NOT EXISTS \`${MYSQL_DATABASE}\`
			CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;

		CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${DB_PASSWORD}';
		GRANT ALL PRIVILEGES ON \`${MYSQL_DATABASE}\`.* TO '${MYSQL_USER}'@'%';

		FLUSH PRIVILEGES;
	EOSQL

	# --bootstrap runs the SQL in a temporary single-user server and exits.
	mysqld --user=mysql --bootstrap < /tmp/bootstrap.sql
	rm -f /tmp/bootstrap.sql
	echo "[mariadb] initialisation done."
else
	echo "[mariadb] existing data directory found, skipping initialisation."
fi

# exec: mysqld replaces this script and becomes PID 1, so it receives
# SIGTERM from `docker stop` directly and shuts down cleanly.
exec mysqld --user=mysql
