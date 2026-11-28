#!/bin/bash
set -e

: "${DOMAIN_NAME:?DOMAIN_NAME no esta definido}"

if [ ! -f /etc/nginx/ssl/inception.crt ]; then
    openssl req -x509 -nodes -days 365 \
        -newkey rsa:2048 \
        -keyout /etc/nginx/ssl/inception.key \
        -out /etc/nginx/ssl/inception.crt \
        -subj "/CN=${DOMAIN_NAME}"
fi

envsubst '${DOMAIN_NAME}' < /tmp/nginx.conf \
    > /etc/nginx/nginx.conf

nginx -t

exec nginx -g "daemon off;"
