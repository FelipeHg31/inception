FROM debian:bookworm

RUN apt-get update && apt-get install -y \
	curl \
	ca-certificates \
	git \
	python3 \
	make \
	g++ \
	libsqlite3-dev \
	&& rm -rf /var/lib/apt/lists/*

RUN curl -fsSL https://deb.nodesource.com/setup_22.x | bash - \
	&& apt-get update \
	&& apt-get install -y nodejs \
	&& rm -rf /var/lib/apt/lists/*

WORKDIR /app

RUN git clone --depth 1 --branch 2.5.12 \
	 https://github.com/louislam/uptime-kuma.git . \
	&& npm run setup

EXPOSE 3001

CMD ["node", "server/server.js"]
