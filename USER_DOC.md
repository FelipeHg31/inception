# User Documentation — Inception

This guide is for end users and administrators of the **Inception** stack. It explains what services are available, how to start/stop the project, how to access the website and admin panels, where credentials live, and how to check that everything is healthy.

---

## 1. What services does the stack provide?

| Service | What it does | How you access it |
| --- | --- | --- |
| **nginx** | Web server and reverse proxy. Only public entry point, HTTPS only (TLS 1.2/1.3). | `https://<login>.42.fr` (port 443) |
| **wordpress** | The CMS itself (WordPress + PHP-FPM). Serves your blog/site. | Through NGINX: `https://<login>.42.fr` |
| **mariadb** | Relational database storing all WordPress content (posts, users, options). | Internal only; managed via Adminer or WP. |
| **redis** | In-memory cache used by WordPress (`redis-cache` plugin) to accelerate page loads. | Internal only. |
| **adminer** *(bonus)* | Web UI to inspect and manage the MariaDB database. | `https://<login>.42.fr/adminer.php` (redirects from `/adminer`) |
| **ftp** *(bonus)* | vsftpd server to upload/download WordPress files (themes, plugins, media). | FTP client → `<login>.42.fr` port `21` (passive: `21100–21110`) |
| **gatus** *(bonus)* | Monitoring tool: uptime checks and status dashboard. | `http://localhost:8080` (inside the VM) |

> Replace `<login>` with your actual 42 login (default in this repo: `juan-her`).

---

## 2. Starting and stopping the project

All management is done from the repository root through the **Makefile**.

### Start

```bash
make
```

This creates the data directories (`/home/<login>/data/...`), builds all images and starts every container in the background. First run takes a few minutes (image build).

### Stop (keep data)

```bash
make down
```

Stops and removes the containers and network. **Your data is preserved** in the volumes.

### Full cleanup

```bash
make clean    # stop + remove built images
make fclean   # stop + remove images + volumes + host data (/home/<login>/data)
make re       # fclean + make (full rebuild from zero)
```

> ⚠️ `make fclean` **deletes the database and WordPress files permanently**. Use it only when you want a completely fresh install.

### Alternative: Docker Compose directly

```bash
docker compose --env-file srcs/.env -f srcs/docker-compose.yml up -d --build
docker compose --env-file srcs/.env -f srcs/docker-compose.yml down
```

---

## 3. Accessing the website and administration panel

### Website (public)

1. Ensure the domain resolves to your machine:

   ```bash
   echo "127.0.0.1 <login>.42.fr" | sudo tee -a /etc/hosts
   ```

2. Open **`https://<login>.42.fr`** in the browser.
3. Accept the **self-signed certificate** warning (the cert is generated automatically at first start).

### WordPress administration panel

- URL: **`https://<login>.42.fr/wp-admin`**
- Username: value of `WP_ADMIN_USER` in `srcs/.env`
- Password: `WP_ADMIN_PASSWORD` from `secrets/credentials.txt`

A second user (role: *Author*) is also created automatically:
- Username: `WP_USER` in `srcs/.env`
- Password: `WP_USER_PASSWORD` from `secrets/credentials.txt`

### Static portfolio

- URL: **`https://<login>.42.fr/portfolio/`**
- Served by NGINX directly from the static files; no login required.

### Adminer (database panel)

- URL: **`https://<login>.42.fr/adminer.php`**
- System: **MySQL**
- Server: **mariadb**
- Username: `MYSQL_USER` in `srcs/.env` (e.g. `wpuser`)
- Password: content of `secrets/db_password.txt`
- Database: `MYSQL_DATABASE` in `srcs/.env` (e.g. `wordpress`)

### Gatus (monitoring)

- URL: **`http://localhost:8080`** (from inside the VM browser)
- The dashboard needs no login; the monitored endpoints are defined in `srcs/requirements/bonus/gatus/config/config.yaml`.

### FTP access

- Host: `<login>.42.fr`
- Port: `21` (control), passive range `21100–21110`
- Username: `FTP_USER` in `srcs/.env`
- Password: content of `secrets/ftp_password.txt`
- Root directory: the WordPress files (`/var/www/html` inside the container)

---

## 4. Locating and managing credentials

### Where each credential lives

| Credential | File | Variable / key |
| --- | --- | --- |
| Domain, login, DB name, users, emails | `srcs/.env` | `DOMAIN_NAME`, `LOGIN`, `MYSQL_DATABASE`, `MYSQL_USER`, `WP_*`, `FTP_USER`, … |
| MariaDB user password | `secrets/db_password.txt` | single line, the password |
| MariaDB root password | `secrets/db_root_password.txt` | single line, the password |
| WordPress admin & editor passwords | `secrets/credentials.txt` | `WP_ADMIN_PASSWORD=...` and `WP_USER_PASSWORD=...` |
| FTP user password | `secrets/ftp_password.txt` | single line, the password |

### Rules

- **`.env`** holds only non-sensitive configuration (no passwords).
- **`secrets/*.txt`** holds passwords, one file per secret. They are injected into containers as Docker secrets at `/run/secrets/`.
- **Never commit `secrets/` or a `.env` with real passwords to Git.** Keep them in `.gitignore`.
- To **change a password**: edit the corresponding file and recreate the affected containers (`make down && make`). For WordPress, you can also change it from `/wp-admin` → Users → Profile.

### Reading a secret (for reference)

```bash
cat secrets/db_password.txt
```

Inside a running container:

```bash
docker exec mariadb sh -c 'echo "$MYSQL_PASSWORD"'   # if exposed as env
# or simply:
docker exec wordpress cat /run/secrets/db_password
```

---

## 5. Checking that the services are running correctly

### Quick status

```bash
docker ps
```

Expected: containers `nginx`, `wordpress`, `mariadb`, `redis`, `adminer`, `ftp`, `gatus` in state **Up**.

### Via Makefile / Compose

```bash
docker compose --env-file srcs/.env -f srcs/docker-compose.yml ps
docker compose --env-file srcs/.env -f srcs/docker-compose.yml logs --tail 50
```

### Health checks per service

| Check | Command / action | Healthy result |
| --- | --- | --- |
| Overall HTTP | `curl -k -I https://<login>.42.fr` | `HTTP/2 200` or `301/302` |
| HTTP port 80 closed | `curl -I http://<login>.42.fr` | Connection refused (80 is not exposed) |
| TLS only 1.2+ | `openssl s_client -connect <login>.42.fr:443 -tls1_1 </dev/null` | Handshake fails |
| TLS 1.2 works | `openssl s_client -connect <login>.42.fr:443 -tls1_2 </dev/null` | Handshake succeeds |
| MariaDB | `docker exec mariadb mysqladmin ping -u root -p"$(cat secrets/db_root_password.txt)"` | `mysqld is alive` |
| Redis | `docker exec redis redis-cli ping` | `PONG` (also used as container healthcheck) |
| WordPress / PHP-FPM | `docker exec wordpress php-fpm8.2 -t` or check `docker logs wordpress` | `test is successful` / no errors |
| NGINX config | `docker exec nginx nginx -t` | `syntax is ok` / `test is successful` |
| WordPress install | `docker exec wordpress wp core is-installed --allow-root` | `Success: WordPress is installed.` |
| Gatus | Open `http://localhost:8080` | Dashboard loads |

### Container logs (first place to look on failure)

```bash
docker logs nginx
docker logs wordpress
docker logs mariadb
docker logs redis
docker logs ftp
docker logs gatus
```

### Common issues

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Browser says "not secure" / cert warning | Self-signed certificate | Accept the warning (expected) |
| `502 Bad Gateway` | PHP-FPM not ready or WordPress still installing | `docker logs wordpress`, wait and retry |
| WordPress redirect loop or wrong URL | `DOMAIN_NAME` mismatch | Align `srcs/.env` and `/etc/hosts` |
| Cannot log in to WP | Wrong password / secret file | Verify `secrets/credentials.txt` |
| Containers restarting | Init script error | `docker logs <container>` for the exact error |
| FTP cannot list directories | Passive ports blocked or wrong `FTP_PASV_ADDRESS` | Check `FTP_PASV_ADDRESS` in `.env` and firewall |

---

## 6. Where data is stored

| Data | Host location | Volume name |
| --- | --- | --- |
| MariaDB files | `/home/<login>/data/mariadb` | `db_data` |
| WordPress files | `/home/<login>/data/wordpress` | `wp_files` |

Both survive `make down` and container recreation. Only `make fclean` (or manual deletion of `/home/<login>/data`) erases them.

---

## 7. Quick reference card

```bash
make                                  # start everything
make down                             # stop (keep data)
make re                               # full reset and restart

https://<login>.42.fr                 # website
https://<login>.42.fr/wp-admin        # WordPress admin
https://<login>.42.fr/portfolio/      # static portfolio
https://<login>.42.fr/adminer.php     # database admin
http://localhost:8080                 # Gatus

docker ps                             # service status
docker logs <container>               # service logs
```

For setup from scratch and developer internals, see [DEV_DOC.md](DEV_DOC.md).
