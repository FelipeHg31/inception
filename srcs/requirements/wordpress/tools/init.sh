#!/bin/bash
set -e

MYSQL_PASSWORD=$(cat /run/secrets/db_password)
WP_ADMIN_PASSWORD=$(sed -n 's/^WP_ADMIN_PASSWORD=//p' /run/secrets/credentials)
WP_USER_PASSWORD=$(sed -n 's/^WP_USER_PASSWORD=//p' /run/secrets/credentials)

cd /var/www/html

ready=0

for i in $(seq 1 30); do
    if mysql -h mariadb -u "${MYSQL_USER}" -p"${MYSQL_PASSWORD}" \
        -e "SELECT 1" > /dev/null 2>&1; then
        ready=1
        break
    fi
    echo "Waiting for  MariaDB..."
    sleep 2
done

if [ "$ready" -ne 1 ]; then
    echo "Error: MariaDB"
    exit 1
fi

if [ ! -f index.php ]; then
    wp core download --allow-root
fi

if [ ! -f wp-config.php ]; then
    wp config create \
        --dbname="${MYSQL_DATABASE}" \
        --dbuser="${MYSQL_USER}" \
        --dbpass="${MYSQL_PASSWORD}" \
        --dbhost=mariadb:3306 \
        --allow-root
    wp config set WP_HOME "https://${DOMAIN_NAME}" --allow-root
    wp config set WP_SITEURL "https://${DOMAIN_NAME}" --allow-root
fi

wp config set WP_REDIS_HOST redis --type=constant --allow-root
wp config set WP_REDIS_PORT 6379 --type=constant --raw --allow-root

if ! wp core is-installed --allow-root; then
    wp core install \
        --url="https://${DOMAIN_NAME}" \
        --title="${WP_TITLE}" \
        --admin_user="${WP_ADMIN_USER}" \
        --admin_password="${WP_ADMIN_PASSWORD}" \
        --admin_email="${WP_ADMIN_EMAIL}" \
        --skip-email \
        --allow-root
fi

if ! wp user get "${WP_USER}" --allow-root > /dev/null 2>&1; then
    wp user create "${WP_USER}" "${WP_USER_EMAIL}" \
        --role=author \
        --user_pass="${WP_USER_PASSWORD}" \
        --allow-root
fi

if ! wp plugin is-installed redis-cache --allow-root; then
   wp plugin install redis-cache --activate --allow-root
else
   wp plugin activate redis-cache --allow-root
fi

wp redis enable --allow-root

chown -R www-data:www-data /var/www/html

exec php-fpm8.2 -F
