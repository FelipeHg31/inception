FROM debian:bookworm

RUN apt-get update && apt-get install -y \
    nginx \
    openssl \
    gettext-base \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /etc/nginx/ssl /var/www/portfolio

COPY nginx/conf/nginx.conf /tmp/nginx.conf

COPY nginx/tools/init.sh /init.sh

COPY bonus/static-site/ /var/www/portfolio/

RUN chmod +x /init.sh

EXPOSE 443

ENTRYPOINT ["/init.sh"]
