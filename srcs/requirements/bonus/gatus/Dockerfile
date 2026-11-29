FROM ghcr.io/twin/gatus:v5.38.0 AS gatus

FROM debian:bookworm

RUN apt-get update && apt-get install -y \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

COPY --from=gatus /gatus /usr/local/bin/gatus

COPY config/config.yaml /config/config.yaml

ENV GATUS_CONFIG_PATH=/config/config.yaml

EXPOSE 8080

CMD ["/usr/local/bin/gatus"]
