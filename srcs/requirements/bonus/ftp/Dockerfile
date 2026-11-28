FROM debian:bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
	vsftpd \
	&& rm -rf /var/lib/apt/lists/*

COPY tools/ftp.conf /etc/vsftpd.conf
COPY tools/init.sh /init.sh

RUN chmod +x /init.sh

EXPOSE 21 21100-21110

ENTRYPOINT ["/init.sh"]
