#!/bin/bash
set -e
mkdir -p /var/run/vsftpd/empty

FTP_PASSWORD=$(cat /run/secrets/ftp_password)

if ! id "${FTP_USER}" >/dev/null 2>&1; then
	useradd -M \
		-d /var/www/html \
		-s /bin/bash \
		-G www-data \
		"${FTP_USER}"
fi

echo "${FTP_USER}:${FTP_PASSWORD}" | chpasswd

chgrp -R www-data /var/www/html
chmod -R g+rwX /var/www/html
find /var/www/html -type d -exec chmod g+s {} \;

if [ -n "${FTP_PASV_ADDRESS}" ]; then
	echo "pasv_address=${FTP_PASV_ADDRESS}" >> /etc/vsftpd.conf
fi

exec /usr/sbin/vsftpd /etc/vsftpd.conf
