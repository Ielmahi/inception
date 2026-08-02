#!/bin/sh
set -eu

# Create the FTP account on first start. Its home is the WordPress volume, so
# the files served by nginx are the files reachable over FTP.
if ! id "$FTP_USER" >/dev/null 2>&1; then
	adduser --disabled-password --gecos "" --no-create-home --home /var/www/html "$FTP_USER"
	echo "${FTP_USER}:${FTP_PASSWORD}" | chpasswd
	echo "$FTP_USER" > /etc/vsftpd.userlist
fi

# vsftpd runs in the foreground as PID 1.
exec vsftpd /etc/vsftpd.conf
