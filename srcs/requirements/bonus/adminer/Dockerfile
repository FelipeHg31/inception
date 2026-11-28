FROM debian:bookworm

RUN apt-get update && apt-get install -y \
	php8.2-fpm \
	php8.2-mysql \
	wget \
	ca-certificates \
	&& rm -rf /var/lib/apt/lists/*

RUN sed -i 's|^listen = .*|listen = 9000|' \
	/etc/php/8.2/fpm/pool.d/www.conf

RUN mkdir -p /var/www/html \
	&& wget https://www.adminer.org/latest.php \
	-O /var/www/html/adminer.php

EXPOSE 9000

CMD ["php-fpm8.2", "-F"]
