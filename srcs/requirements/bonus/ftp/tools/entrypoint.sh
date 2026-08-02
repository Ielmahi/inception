#!/bin/sh
set -eu

# Create the FTP account on first start. Its home is the WordPress volume, so
# the files served by nginx are the files reachable over FTP.
#
# The account reuses www-data's uid/gid, because that is who owns the volume:
# WordPress installs as www-data with mode 755, so an account with a uid of its
# own could list the tree but never write to it (vsftpd answers 553). -o allows
# the duplicate uid; the login name stays distinct, which is what vsftpd's
# userlist and PAM match on.
if ! id "$FTP_USER" >/dev/null 2>&1; then
	useradd -o -u "$(id -u www-data)" -g "$(id -g www-data)" \
		-M -d /var/www/html -s /bin/bash "$FTP_USER"
	echo "${FTP_USER}:${FTP_PASSWORD}" | chpasswd
	echo "$FTP_USER" > /etc/vsftpd.userlist
fi

# vsftpd runs in the foreground as PID 1.
exec vsftpd /etc/vsftpd.conf
