#!/bin/sh
set -eu

# The volume is backed by a host directory created by the Makefile, so it
# arrives owned by the host user rather than by mysql. This must happen at
# runtime: a chown in the Dockerfile would be hidden by the volume mount.
mkdir -p /run/mysqld
chown -R mysql:mysql /run/mysqld /var/lib/mysql

# Initialise only on the first start.
if [ ! -d /var/lib/mysql/mysql ]; then
	echo "Initializing MariaDB for the first time..."

	mariadb-install-db --user=mysql --skip-test-db >/dev/null

	# --bootstrap runs the SQL in a temporary, single-user server that exits
	# on its own. Nothing runs in the background, and no waiting is needed.
	mariadbd --user=mysql --bootstrap <<-EOF
		-- Bootstrap mode starts with --skip-grant-tables, which rejects
		-- CREATE USER and GRANT. This loads the grant tables and enables them.
		FLUSH PRIVILEGES;

		CREATE DATABASE IF NOT EXISTS \`${MYSQL_DATABASE}\`;
		CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${MYSQL_PASSWORD}';
		GRANT ALL PRIVILEGES ON \`${MYSQL_DATABASE}\`.* TO '${MYSQL_USER}'@'%';
		ALTER USER 'root'@'localhost' IDENTIFIED BY '${MYSQL_ROOT_PASSWORD}';
		FLUSH PRIVILEGES;
	EOF

	echo "MariaDB initialised."
else
	echo "MariaDB is already initialized. Skipping setup."
fi

# mariadbd replaces this script and becomes PID 1.
exec mariadbd --user=mysql
