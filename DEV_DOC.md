# Developer Documentation — Inception

This guide describes how to set up the development environment from scratch, build and launch the project with the Makefile and Docker Compose, manage containers and volumes, and understand where data lives and how it persists.

---

## 1. Project structure

```text
inception/
├── Makefile                          # Entry point: make / down / clean / fclean / re
├── README.md                         # Project overview (required)
├── USER_DOC.md                       # End-user documentation (required)
├── DEV_DOC.md                        # This file (required)
├── secrets/                          # Docker secrets (GIT-IGNORED, never commit)
│   ├── db_password.txt
│   ├── db_root_password.txt
│   ├── credentials.txt
│   └── ftp_password.txt
└── srcs/
    ├── .env                          # Non-sensitive environment variables
    ├── docker-compose.yml            # Stack definition (services, networks, volumes, secrets)
    └── requirements/
        ├── mariadb/
        │   ├── Dockerfile
        │   └── tools/init.sh
        ├── wordpress/
        │   ├── Dockerfile
        │   └── tools/init.sh
        ├── nginx/
        │   ├── Dockerfile
        │   ├── conf/nginx.conf
        │   └── tools/init.sh
        └── bonus/
            ├── adminer/Dockerfile
            ├── redis/
            │   ├── Dockerfile
            │   └── tools/redis.conf
            ├── ftp/
            │   ├── Dockerfile
            │   └── tools/
            │       ├── ftp.conf
            │       └── init.sh
            ├── gatus/
            │   ├── Dockerfile
            │   └── config/config.yaml
            └── static-site/          # Served by nginx at /portfolio/
                ├── index.html
                ├── css/style.css
                └── files/CV.pdf
```

---

## 2. Environment setup from scratch

### 2.1 Prerequisites

| Requirement | Version / notes |
| --- | --- |
| Host OS | Debian-based VM (tested on Debian 12 *bookworm*) |
| CPU / RAM | 2 vCPU, ≥ 2 GB RAM recommended |
| Docker Engine | `docker-ce` (official repo) or `docker.io` |
| Docker Compose | Plugin `docker compose` (v2 syntax) |
| Domain | `<login>.42.fr` → `127.0.0.1` in `/etc/hosts` |
| Shell tools | `make`, `git`, `curl`, `wget`, `openssl` |

Install Docker (official repository):

```bash
sudo apt update && sudo apt install -y make git curl wget vim openssl ca-certificates

sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo $VERSION_CODENAME) stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

sudo usermod -aG docker $USER   # re-login afterwards
docker run --rm hello-world     # verify installation
```

Point the domain to the VM:

```bash
echo "127.0.0.1 <login>.42.fr" | sudo tee -a /etc/hosts
```

### 2.2 Configuration files

#### `srcs/.env` — environment variables

Read by Compose (`env_file`) and injected into containers. Contains only **non-sensitive** data:

```text
DOMAIN_NAME=login.42.fr
LOGIN=login

MYSQL_DATABASE=wordpress
MYSQL_USER=wpuser

WP_TITLE=Inception
WP_ADMIN_USER=wpuser
WP_ADMIN_EMAIL=admin@example.com
WP_USER=login_user
WP_USER_EMAIL=user@example.com

FTP_USER=ftpuser
FTP_PASV_ADDRESS=<VM_IP>
```

| Variable | Purpose |
| --- | --- |
| `DOMAIN_NAME` | NGINX `server_name`, TLS CN, WordPress URL |
| `LOGIN` | Used by the Makefile to compute `/home/<login>/data` |
| `MYSQL_DATABASE` / `MYSQL_USER` | Database name and application DB user |
| `WP_*` | WordPress site title, admin and editor accounts |
| `FTP_USER` / `FTP_PASV_ADDRESS` | FTP account name and passive-mode address |

> **Rules:** no quotes, no spaces around `=`, avoid `$` in values (Compose interprets it).

#### `secrets/` — Docker secrets (passwords)

Located at the **repository root** (not inside `srcs/`). Each file is mounted read-only into containers at `/run/secrets/<name>`.

| File | Mounted as | Read by |
| --- | --- | --- |
| `secrets/db_password.txt` | `db_password` | mariadb, wordpress |
| `secrets/db_root_password.txt` | `db_root_password` | mariadb |
| `secrets/credentials.txt` | `credentials` | wordpress |
| `secrets/ftp_password.txt` | `ftp_password` | ftp |

**Formats:**

```text
# secrets/db_password.txt  (single line)
super_secret_password

# secrets/credentials.txt  (KEY=value lines)
WP_ADMIN_PASSWORD=admin_secret
WP_USER_PASSWORD=user_secret
```

Create them before the first build:

```bash
mkdir -p secrets
printf '%s\n' 'your_db_password'        > secrets/db_password.txt
printf '%s\n' 'your_root_password'      > secrets/db_root_password.txt
printf 'WP_ADMIN_PASSWORD=%s\nWP_USER_PASSWORD=%s\n' 'admin_pw' 'user_pw' > secrets/credentials.txt
printf '%s\n' 'your_ftp_password'       > secrets/ftp_password.txt
chmod 600 secrets/*.txt
```

**Never commit these files.** Ensure `.gitignore` contains at least:

```text
secrets/
srcs/.env
```

#### `srcs/docker-compose.yml` — stack definition

Declares:

- **7 services** (`mariadb`, `redis`, `adminer`, `wordpress`, `ftp`, `gatus`, `nginx`), each with `build`, `restart: always`, and the `inception` network.
- **1 network:** `inception` (bridge, fixed name).
- **2 named volumes** with `driver_opts` mapping to `/home/${LOGIN}/data/...`.
- **4 secrets** pointing to `../secrets/*.txt`.

Key patterns used:

```yaml
# Wait for a real readiness signal (not just container start)
depends_on:
  redis:
    condition: service_healthy

# Named volume bound to a host path (NOT a service-level bind mount)
volumes:
  db_data:
    name: db_data
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/${LOGIN}/data/mariadb
```

---

## 3. Building and launching

### 3.1 Makefile targets

| Target | What it does |
| --- | --- |
| `make` (or `make all`) | `mkdir -p` data dirs + `docker compose up -d --build` |
| `make down` | Stop and remove containers + network (volumes/data kept) |
| `make clean` | `down` + remove all built images (`--rmi all`) |
| `make fclean` | `down -v --rmi all` + `sudo rm -rf /home/<login>/data` |
| `make re` | `fclean` then `all` (clean rebuild) |

Implementation notes:

```makefile
LOGIN   := $(shell grep '^LOGIN=' srcs/.env | cut -d= -f2)
DATA    := /home/$(LOGIN)/data
COMPOSE := docker compose --env-file srcs/.env -f srcs/docker-compose.yml
```

- Recipe lines use **tabs**, not spaces.
- `LOGIN` is parsed from `srcs/.env` so the data path stays in sync automatically.
- `--env-file srcs/.env` makes `${LOGIN}` available for volume `driver_opts.device` interpolation.

### 3.2 First build and launch

```bash
cd ~/inception

# 1. Configure
$EDITOR srcs/.env
# create secrets/*.txt as described above

# 2. Build + start
make

# 3. Verify
docker compose --env-file srcs/.env -f srcs/docker-compose.yml ps
docker compose --env-file srcs/.env -f srcs/docker-compose.yml logs --tail 50
```

Expected startup order (enforced by `depends_on` + init scripts):

1. `mariadb` initializes the database (first run only) → accepts connections  
2. `redis` becomes healthy (`redis-cli ping` → `PONG`)  
3. `adminer`, `ftp`, `gatus` start  
4. `wordpress` waits for MariaDB, downloads WP core, creates `wp-config.php`, installs WP, creates users, enables Redis cache → PHP-FPM on `:9000`  
5. `nginx` generates TLS cert if missing, renders config with `envsubst`, starts on `:443`

### 3.3 Rebuild a single service

```bash
docker compose --env-file srcs/.env -f srcs/docker-compose.yml build wordpress
docker compose --env-file srcs/.env -f srcs/docker-compose.yml up -d --force-recreate wordpress
```

Or directly with Docker:

```bash
docker build -t wordpress ./srcs/requirements/wordpress
```

---

## 4. Managing containers, networks and volumes

### Containers

```bash
docker ps                          # running
docker ps -a                       # all (including stopped)
docker logs -f wordpress           # follow logs
docker logs --tail 100 nginx       # last 100 lines
docker exec -it wordpress bash     # shell inside container
docker exec -it mariadb mysql -u wpuser -p wordpress   # DB shell
docker restart wordpress           # restart one container
docker compose ... down            # stop whole stack (see Makefile)
```

### Network

```bash
docker network ls                          # must list "inception"
docker network inspect inception           # containers + IPs
docker run --rm --network inception alpine ping wordpress   # DNS by service name
```

All inter-service traffic uses container DNS names: `mariadb`, `wordpress`, `redis`, `adminer`. Nothing but NGINX publishes a host port (`443`), plus FTP (`21`, `21100-21110`) and Gatus (`8080`) for the bonus services.

### Volumes

```bash
docker volume ls                   # db_data, wp_files
docker volume inspect db_data      # Mountpoint should be /home/<login>/data/mariadb
docker volume inspect wp_files     # Mountpoint should be /home/<login>/data/wordpress

# Remove (only if stack is down and you want to recreate)
docker volume rm db_data wp_files
```

Compose operations:

```bash
docker compose --env-file srcs/.env -f srcs/docker-compose.yml up -d --build
docker compose --env-file srcs/.env -f srcs/docker-compose.yml down
docker compose --env-file srcs/.env -f srcs/docker-compose.yml down -v     # also removes volumes
docker compose --env-file srcs/.env -f srcs/docker-compose.yml ps
docker compose --env-file srcs/.env -f srcs/docker-compose.yml logs -f
docker compose --env-file srcs/.env -f srcs/docker-compose.yml pull        # not used: all images are local builds
```

### Cleaning everything

```bash
make clean     # images only
make fclean    # images + volumes + /home/<login>/data
docker system df   # inspect disk usage
```

---

## 5. Where data is stored and how it persists

### Data locations

| Data | Volume | Host path (via `driver_opts.device`) | Inside container |
| --- | --- | --- | --- |
| MariaDB (tables, ibdata, logs) | `db_data` | `/home/<login>/data/mariadb` | `/var/lib/mysql` |
| WordPress (core, plugins, themes, uploads, `wp-config.php`) | `wp_files` | `/home/<login>/data/wordpress` | `/var/www/html` |

`wp_files` is **shared** by three services:

- `wordpress` — writes (PHP-FPM / WP-CLI)
- `nginx` — reads (static files, serves `index.php` path resolution)
- `ftp` — reads/writes (file uploads via vsftpd)

### Persistence model

1. Volumes are **named** and declared in the top-level `volumes:` section of `docker-compose.yml`.
2. Their backing directory is an explicit host path under `/home/<login>/data/` (subject requirement), configured with `driver_opts` (`type: none`, `o: bind`, `device: ...`). This is still a **named Docker volume**, not a service-level bind mount.
3. Because data lives on the host disk:
   - `make down` / container recreation → **data survives**
   - `make clean` → **data survives** (only images removed)
   - `make fclean` → **data deleted** (`down -v` + `rm -rf /home/<login>/data`)
4. Initialization is **idempotent**: entrypoint scripts check for existing data/config (`/var/lib/mysql/<db>`, `wp-config.php`, `/etc/nginx/ssl/inception.crt`) and skip setup on subsequent boots.

### Verifying persistence

```bash
# Create content, then:
make down && make

# Content must still be there:
docker exec wordpress wp post list --allow-root
ls /home/<login>/data/wordpress | head
ls /home/<login>/data/mariadb | head
```

### Backup

```bash
# Database dump
docker exec mariadb mysqldump -u root -p"$(cat secrets/db_root_password.txt)" wordpress > backup.sql

# Full data directory
tar czf inception-data.tgz -C /home/<login> data
```

---

## 6. Architecture internals (for the defense)

### Request flow

```text
Browser ──HTTPS:443──▶ nginx
                        ├── /portfolio/*  → static files (wp_files volume, /var/www/portfolio)
                        ├── /adminer.php  → adminer:9000 (FastCGI)
                        └── *.php         → wordpress:9000 (FastCGI)
                                              ├──▶ mariadb:3306  (SQL)
                                              └──▶ redis:6379    (object cache)
```

### Design decisions recap

| Decision | Rationale |
| --- | --- |
| `debian:bookworm` everywhere | Penultimate stable Debian; consistent PHP 8.2 packages |
| Custom `init.sh` entrypoints | First-run setup + `exec` main process as PID 1 (no `tail -f` / `sleep infinity`) |
| PHP-FPM on TCP `:9000` instead of Unix socket | Sockets are not shareable across containers; TCP works over the Docker network |
| `WP_HOME` / `WP_SITEURL` set to `https://$DOMAIN_NAME` | Avoids redirect loops |
| Secrets for passwords, `.env` for config | Security requirement; passwords never in images or compose |
| Single bridge network | Service-name DNS; only NGINX exposed |
| `restart: always` | Auto-recovery on crash/reboot |
| Healthcheck on Redis + `condition: service_healthy` | WordPress only installs after cache is ready |
| Bounded wait loops (≤ 30 tries) | Subject forbids infinite loops in scripts |

### Ports summary

| Port | Service | Published to host? |
| --- | --- | --- |
| 443 | nginx (HTTPS) | ✅ yes |
| 9000 | wordpress (PHP-FPM), adminer | ❌ internal |
| 3306 | mariadb | ❌ internal |
| 6379 | redis | ❌ internal |
| 21, 21100–21110 | ftp (vsftpd) | ✅ yes (bonus) |
| 8080 | gatus | ✅ yes (bonus) |

---

## 7. Troubleshooting (developer view)

| Error | Diagnosis | Fix |
| --- | --- | --- |
| `wordpress` restarts in a loop | Secrets missing/malformed, or MariaDB not reachable | Check `secrets/`, `docker logs wordpress`, `docker logs mariadb` |
| `502 Bad Gateway` | PHP-FPM down or wrong port | `docker exec wordpress ss -lntp \| grep 9000`; check `listen = 9000` |
| `Access denied for user` | Wrong `db_password` secret or DB user | Recreate secret file, `make re` |
| Volume empty on host | `device:` path wrong or dirs not created | Check `LOGIN` in `.env`; `make` creates dirs via `mkdir -p` |
| Compose error: network exists | Leftover network from manual tests | `docker network rm inception` then `make` |
| Port already allocated | Another process using 443/8080/21 | `sudo ss -lntp \| grep <port>` and free it |
| TLS handshake fails on 1.2 | Custom nginx.conf regression | `docker exec nginx nginx -t` and review `ssl_protocols` |

### Useful debug commands

```bash
docker compose --env-file srcs/.env -f srcs/docker-compose.yml config   # validate rendered compose
docker inspect nginx | grep -A2 RestartPolicy
docker exec nginx nginx -t
docker exec wordpress wp config get DB_HOST --allow-root
docker network inspect inception
docker volume inspect db_data wp_files
```

---

## 8. Testing checklist

- [ ] `docker run --rm hello-world` works without errors  
- [ ] `make` brings up all containers (`docker ps` → all `Up`)  
- [ ] `https://<login>.42.fr` loads WordPress (cert warning accepted)  
- [ ] `https://<login>.42.fr/wp-admin` login works for admin and editor  
- [ ] `https://<login>.42.fr/portfolio/` serves the static site  
- [ ] `https://<login>.42.fr/adminer.php` connects to `mariadb`  
- [ ] `curl -k -I http://<login>.42.fr` → connection refused (no port 80)  
- [ ] TLS 1.1 rejected, TLS 1.2 accepted  
- [ ] `docker exec redis redis-cli ping` → `PONG`  
- [ ] `make down && make` keeps WordPress content  
- [ ] `make re` rebuilds everything from zero successfully  
- [ ] `secrets/` and `srcs/.env` are not tracked by Git (`git status` clean)  
