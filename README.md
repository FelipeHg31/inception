*This project has been created as part of the 42 curriculum by juan-her.*

# Inception

## Description

**Inception** is a system administration project in which a complete web infrastructure is built from scratch using **Docker** and **Docker Compose**, entirely inside a single virtual machine. The goal is to containerize and orchestrate a multi-service stack — a WordPress site served by NGINX over HTTPS, backed by MariaDB — using only custom-built images, a private Docker network, persistent volumes, Docker secrets, and a single `make` command to bring everything up.

### What the stack provides

| Service | Role |
| --- | --- |
| **nginx** | Only public entry point. Serves the site over HTTPS (TLS 1.2/1.3) on port 443, routes PHP to WordPress via FastCGI, serves the static portfolio at `/portfolio/` and Adminer at `/adminer.php`. |
| **wordpress** | WordPress core + PHP-FPM 8.2. Installs and configures WordPress automatically with WP-CLI, connects to MariaDB and uses Redis as object cache. |
| **mariadb** | MariaDB database. Stores all WordPress data. Only reachable from the private network. |
| **redis** | Redis server used by the WordPress `redis-cache` plugin to speed up page generation. |
| **adminer** *(bonus)* | Lightweight web database administration tool, exposed through NGINX at `/adminer.php`. |
| **ftp** *(bonus)* | vsftpd server for remote file management of the WordPress content, with passive ports 21100–21110. |
| **uptime-kuma** *(bonus)* | Self-hosted monitoring tool (status pages, uptime checks) on port 3001. |
| **static-site** *(bonus)* | A static portfolio site served by NGINX under `/portfolio/`. |

### Sources included in the project

- Base image: `debian:bookworm` (penultimate stable Debian release) for every service.
- [WordPress](https://wordpress.org/) installed at build/run time via [WP-CLI](https://wp-cli.org/).
- [Adminer](https://www.adminer.org/) downloaded during the image build.
- [Uptime Kuma](https://github.com/louislam/uptime-kuma) (v2.5.12) cloned and built inside its own image.
- [vsftpd](https://security.appspot.com/vsftpd.html), MariaDB and Redis from the Debian repositories.
- TLS certificates are generated on container start with OpenSSL (self-signed).

### Main design choices

1. **One Dockerfile per service.** Each service is built from `debian:bookworm` and installs only what it needs. No pre-made application images are pulled from registries.
2. **Custom entrypoint scripts (`init.sh`).** Each container performs its own first-run initialization (database creation, WordPress installation, TLS generation, user creation) and then `exec`s the main process as PID 1 — no infinite loops or `tail -f`.
3. **Single private bridge network (`inception`).** Containers reach each other by service name (`mariadb`, `wordpress`, `redis`). Only NGINX publishes a port to the host.
4. **Named volumes bound to `/home/<login>/data/`.** Data persists across container recreation and lives in a predictable host location, as required by the subject.
5. **Docker secrets for all passwords.** Credentials are never written in Dockerfiles, compose files, or images; they are read from `/run/secrets/*` at runtime.
6. **`depends_on` with health checks.** WordPress waits for MariaDB to be reachable and for Redis to answer `PING` before installing.
7. **Everything automated with a `Makefile`.** `make` creates the data directories, builds the images and starts the whole stack.

### Virtual Machines vs Docker

| | Virtual Machine | Docker |
| --- | --- | --- |
| **Virtualization level** | Hardware (full OS with its own kernel) | Operating system (shared host kernel) |
| **Size** | Gigabytes (full disk image) | Megabytes to hundreds of MB (application layers) |
| **Boot time** | Minutes | Seconds |
| **Isolation** | Complete, strongest | Process/filesystem/network isolation via namespaces and cgroups |
| **Overhead** | High (hypervisor, guest OS) | Near-native performance |
| **Portability** | Depends on the hypervisor | "Build once, run anywhere" with the same image |
| **Density** | Typically a few VMs per host | Hundreds of containers per host |

In this project, Docker is used *inside* a virtual machine: the VM is the "house" and the containers are the "rooms". Containers share the VM's kernel, which makes the stack lightweight and fast to rebuild, while the VM still provides the isolation required by the 42 environment.

### Secrets vs Environment Variables

| | Docker Secrets | Environment Variables |
| --- | --- | --- |
| **Storage** | Files under `/run/secrets/` inside the container | Key-value pairs injected into the process environment |
| **Security** | Designed for sensitive data; not visible in `docker inspect` of the env | Visible via `docker inspect`, `docker exec env`, and often in logs |
| **Rotation** | Replace the file / update the secret | Requires recreating the container |
| **Use case** | Passwords, API keys, certificates | Non-sensitive configuration (domain, port, usernames) |
| **Compose support** | `secrets:` section with external files | `environment:` or `env_file:` |

**Choice:** all passwords (MariaDB user and root, WordPress admin/editor, FTP) are Docker **secrets** stored in `secrets/*.txt` (git-ignored). Only non-sensitive settings (domain, database name, usernames, emails) live in `srcs/.env`.

### Docker Network vs Host Network

| | Docker Network (bridge) | Host Network |
| --- | --- | --- |
| **Isolation** | Containers get their own network namespace | Container shares the host's network stack |
| **Port mapping** | Requires explicit `ports:` to expose services | All ports bind directly on the host |
| **Inter-service communication** | Service-name DNS resolution on the private network | Must use `localhost` (port conflicts) |
| **Security** | Services not exposed unless published | Everything potentially reachable |
| **Subject compliance** | Required — `network_mode: host` is forbidden | Forbidden in Inception |

**Choice:** a single **bridge network** named `inception`. Only NGINX publishes `443`. MariaDB, WordPress, Redis, Adminer and FTP communicate internally by container name and never expose their ports to the host.

### Docker Volumes vs Bind Mounts

| | Docker Volume | Bind Mount |
| --- | --- | --- |
| **Definition** | Managed by Docker under its own directory tree | Direct path on the host filesystem |
| **Lifecycle** | Created/removed with `docker volume` commands | Tied to an existing host directory |
| **Portability** | Same path inside any container | Host-specific absolute path |
| **Driver options** | Can be mapped to a host path with `driver_opts` (`type: none`, `o: bind`, `device:`) | Simple `-v /host/path:/container/path` syntax |
| **Subject compliance** | Required — "two named volumes" | Explicitly forbidden as service-level mounts |

**Choice:** two **named volumes** (`db_data`, `wp_files`) declared in the compose `volumes:` section, whose `driver_opts.device` points to `/home/<login>/data/mariadb` and `/home/<login>/data/wordpress`. This satisfies the subject requirement of named volumes storing data under `/home/<login>/data/`, while still using Docker's volume management (no service-level bind mounts).

## Instructions

### Prerequisites

- A Debian-based virtual machine (the subject runs inside a VM).
- Docker Engine and the Docker Compose plugin installed:

```bash
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo usermod -aG docker $USER   # log out and back in
docker run --rm hello-world     # verify
```

- The domain `juan-her.42.fr` pointing to the local machine:

```bash
echo "127.0.0.1 juan-her.42.fr" | sudo tee -a /etc/hosts
```

### Configuration

1. **Environment variables** — edit `srcs/.env` with your own values (`LOGIN`, `DOMAIN_NAME`, database/user names, WordPress settings, FTP user).

2. **Secrets** — create the `secrets/` directory at the repository root with the credential files (see [USER_DOC.md](USER_DOC.md) for the exact format):

```text
secrets/
├── db_password.txt
├── db_root_password.txt
├── credentials.txt
└── ftp_password.txt
```

> Never commit these files. They must stay out of Git.

### Build and run

```bash
make          # create data dirs, build images and start the stack
```

Then open `https://juan-her.42.fr` in the browser (accept the self-signed certificate warning).

### Other useful commands

```bash
make down     # stop and remove containers (keeps data)
make clean    # stop containers and remove built images
make fclean   # full cleanup: containers, images, volumes and host data
make re       # fclean + all (full rebuild)
```

Direct Compose usage:

```bash
docker compose --env-file srcs/.env -f srcs/docker-compose.yml ps
docker compose --env-file srcs/.env -f srcs/docker-compose.yml logs -f
```

### Access points

| URL / Port | Service |
| --- | --- |
| `https://juan-her.42.fr` | WordPress site |
| `https://juan-her.42.fr/wp-admin` | WordPress admin panel |
| `https://juan-her.42.fr/portfolio/` | Static portfolio |
| `https://juan-her.42.fr/adminer.php` | Adminer (DB administration) |
| `https://juan-her.42.fr:3001` → `http://…:3001` | Uptime Kuma (`localhost:3001`) |
| FTP `juan-her.42.fr:21` | vsftpd (passive ports 21100–21110) |

## Resources

### Documentation and references

- [Docker documentation](https://docs.docker.com/)
- [Docker Compose specification](https://docs.docker.com/compose/)
- [Docker secrets](https://docs.docker.com/engine/swarm/secrets/)
- [Docker volumes](https://docs.docker.com/storage/volumes/)
- [Docker networking](https://docs.docker.com/engine/network/)
- [Debian Bookworm release notes](https://www.debian.org/releases/bookworm/)
- [NGINX documentation](https://nginx.org/en/docs/)
- [NGINX FastCGI proxying](https://nginx.org/en/docs/http/ngx_http_fastcgi_module.html)
- [WordPress](https://wordpress.org/support/) / [WP-CLI handbook](https://wp-cli.org/docs/)
- [PHP-FPM documentation](https://www.php.net/manual/en/install.fpm.php)
- [MariaDB documentation](https://mariadb.com/kb/en/)
- [Redis documentation](https://redis.io/docs/)
- [vsftpd configuration](https://security.appspot.com/vsftpd/Conf.html)
- [Adminer](https://www.adminer.org/)
- [Uptime Kuma](https://github.com/louislam/uptime-kuma)
- [OpenSSL command-line tools](https://docs.openssl.org/master/man1/)
- [42 School documentation](https://cdn.intra.42.fr/pdf/pdf/65819/inception.en.pdf)

### Articles and tutorials

- [Docker Compose tutorial (official)](https://docs.docker.com/compose/gettingstarted/)
- [Best practices for writing Dockerfiles](https://docs.docker.com/build/building/best-practices/)
- [Why containers? VMs vs containers explained](https://www.redhat.com/en/topics/containers/containers-vs-vms)
- [Docker secrets vs environment variables](https://tech.scribd.com/blog/2020/docker-secrets-vs-env-variables/)

### Use of AI

AI assistants (ChatGPT / opencode with large language models) were used during this project for the following tasks:

- **Understanding concepts:** explaining the differences between virtual machines and containers, Docker networks (bridge vs host), volumes vs bind mounts, and secrets vs environment variables, to support the technical choices documented above.
- **Debugging:** analyzing error messages from `docker logs` (MariaDB initialization failures, PHP-FPM 502 errors, WordPress installation issues) and suggesting fixes.
- **Script and configuration review:** reviewing `init.sh` entrypoints, `nginx.conf` directives and the `docker-compose.yml` structure for correctness and idempotency.
- **Documentation drafting:** generating first drafts and structural outlines of `README.md`, `USER_DOC.md` and `DEV_DOC.md`, which were then reviewed, adapted and completed manually with project-specific details.
- **Code writing assistance:** initial versions of Dockerfiles and entrypoint scripts were proposed by AI and then manually adjusted to match the project's requirements and conventions.

All AI-generated content was verified against the official documentation and tested in the running stack before being kept.
