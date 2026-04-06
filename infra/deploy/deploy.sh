#!/usr/bin/env bash
set -euo pipefail

# One-click deploy: evios-test-task on DigitalOcean
# No public SSH — access only via Tailscale VPN

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ---------- Load .env ----------
load_env() {
    local file="${1:-.env.deploy}"
    [[ -f "$file" ]] || return 0
    while IFS= read -r line; do
        line="${line%%#*}"                # strip comments
        [[ "$line" =~ ^[[:space:]]*$ ]] && continue
        local key="${line%%=*}"
        local val="${line#*=}"
        key="$(echo "$key" | xargs)"
        [[ -z "${!key:-}" && -n "$val" ]] && export "$key=$val"
    done < "$file"
}
load_env "${ENV_FILE:-${SCRIPT_DIR}/.env.deploy}"

# ---------- Config ----------
DO_TOKEN="${DO_TOKEN:?Set DO_TOKEN in .env.deploy}"
TS_AUTH_KEY="${TS_AUTH_KEY:?Set TS_AUTH_KEY in .env.deploy}"

DROPLET_NAME="${DROPLET_NAME:-evios-app}"
DROPLET_SIZE="${DROPLET_SIZE:-s-2vcpu-4gb}"
DROPLET_REGION="${DROPLET_REGION:-fra1}"
DROPLET_IMAGE="${DROPLET_IMAGE:-ubuntu-24-04-x64}"

GITHUB_REPO="${GITHUB_REPO:-https://github.com/yuriimelnykwork/evios-test-task.git}"
GITHUB_BRANCH="${GITHUB_BRANCH:-main}"

POSTGRES_USER="${POSTGRES_USER:-postgres}"
POSTGRES_PASSWORD="${POSTGRES_PASSWORD:-$(openssl rand -hex 16)}"
POSTGRES_DB="${POSTGRES_DB:-app}"

FIRST_SUPERUSER="${FIRST_SUPERUSER:-admin@example.com}"
FIRST_SUPERUSER_PASSWORD="${FIRST_SUPERUSER_PASSWORD:-$(openssl rand -hex 12)}"
SECRET_KEY="${SECRET_KEY:-$(openssl rand -hex 32)}"

# ---------- Helpers ----------
info()  { printf '\033[0;32m[INFO]\033[0m %s\n' "$*"; }
warn()  { printf '\033[1;33m[WARN]\033[0m %s\n' "$*"; }
error() { printf '\033[0;31m[ERROR]\033[0m %s\n' "$*"; exit 1; }

command -v doctl >/dev/null 2>&1 || error "doctl not found. Install: brew install doctl"
export DIGITALOCEAN_ACCESS_TOKEN="${DO_TOKEN}"

# ---------- Cloud-init ----------
info "Preparing cloud-init..."

read -r -d '' CLOUD_INIT <<'EOF' || true
#cloud-config
package_update: true
package_upgrade: true

packages:
  - docker.io
  - docker-compose-v2
  - ufw
  - curl
  - git

write_files:
  - path: /opt/app/.env
    permissions: "0600"
    content: |
      DOMAIN=localhost
      ENVIRONMENT=production
      PROJECT_NAME="Evios Test Task"
      STACK_NAME=evios-app
      FRONTEND_HOST=__FRONTEND_HOST__
      BACKEND_CORS_ORIGINS=__CORS__
      SECRET_KEY=__SECRET_KEY__
      FIRST_SUPERUSER=__SUPERUSER_EMAIL__
      FIRST_SUPERUSER_PASSWORD=__SUPERUSER_PW__
      SMTP_HOST=
      SMTP_USER=
      SMTP_PASSWORD=
      EMAILS_FROM_EMAIL=info@example.com
      SMTP_TLS=True
      SMTP_SSL=False
      SMTP_PORT=587
      POSTGRES_SERVER=db
      POSTGRES_PORT=5432
      POSTGRES_DB=__PG_DB__
      POSTGRES_USER=__PG_USER__
      POSTGRES_PASSWORD=__PG_PW__
      SENTRY_DSN=
      DOCKER_IMAGE_BACKEND=backend
      DOCKER_IMAGE_FRONTEND=frontend
      TAG=latest

  - path: /opt/app/docker-compose.prod.yml
    permissions: "0600"
    content: |
      services:
        db:
          image: postgres:18
          restart: always
          healthcheck:
            test: ["CMD-SHELL", "pg_isready -U ${POSTGRES_USER} -d ${POSTGRES_DB}"]
            interval: 10s
            retries: 5
            start_period: 30s
            timeout: 10s
          volumes:
            - app-db-data:/var/lib/postgresql/data/pgdata
          env_file: [.env]
          environment:
            PGDATA: /var/lib/postgresql/data/pgdata
            POSTGRES_PASSWORD: ${POSTGRES_PASSWORD}
            POSTGRES_USER: ${POSTGRES_USER}
            POSTGRES_DB: ${POSTGRES_DB}

        prestart:
          image: backend:latest
          build: { context: ./repo, dockerfile: backend/Dockerfile }
          depends_on:
            db: { condition: service_healthy, restart: true }
          command: bash scripts/prestart.sh
          env_file: [.env]
          environment: { POSTGRES_SERVER: db }

        backend:
          image: backend:latest
          restart: always
          build: { context: ./repo, dockerfile: backend/Dockerfile }
          depends_on:
            db: { condition: service_healthy, restart: true }
            prestart: { condition: service_completed_successfully }
          env_file: [.env]
          environment: { POSTGRES_SERVER: db }
          healthcheck:
            test: ["CMD", "curl", "-f", "http://localhost:8000/api/v1/utils/health-check/"]
            interval: 10s
            timeout: 5s
            retries: 5

        frontend:
          image: frontend:latest
          restart: always
          build:
            context: ./repo
            dockerfile: frontend/Dockerfile
            args: [VITE_API_URL=, NODE_ENV=production]

        nginx:
          image: nginx:alpine
          restart: always
          ports: ["0.0.0.0:8080:80"]
          depends_on:
            backend: { condition: service_healthy }
          volumes: ["./nginx.conf:/etc/nginx/conf.d/default.conf:ro"]

      volumes:
        app-db-data:

  - path: /opt/app/nginx.conf
    permissions: "0644"
    content: |
      server {
          listen 80;
          server_name _;
          client_max_body_size 20M;

          location /api/ {
              proxy_pass http://backend:8000/api/;
              proxy_set_header Host $host;
              proxy_set_header X-Real-IP $remote_addr;
              proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
              proxy_set_header X-Forwarded-Proto $scheme;
          }

          location ~ ^/(docs|redoc|openapi\.json) {
              proxy_pass http://backend:8000;
              proxy_set_header Host $host;
              proxy_set_header X-Real-IP $remote_addr;
          }

          location / {
              proxy_pass http://frontend:80;
              proxy_set_header Host $host;
              proxy_set_header X-Real-IP $remote_addr;
              proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
              proxy_set_header X-Forwarded-Proto $scheme;
          }
      }

  - path: /opt/app/setup.sh
    permissions: "0700"
    content: |
      #!/bin/bash
      set -euo pipefail
      exec > /var/log/setup.log 2>&1
      echo "=== Setup started at $(date) ==="

      # Firewall: block ALL public incoming
      ufw default deny incoming
      ufw default allow outgoing
      ufw --force enable

      # Install and start Tailscale
      curl -fsSL https://tailscale.com/install.sh | sh
      tailscale up --authkey=__TS_AUTH_KEY__ --ssh --hostname=__HOSTNAME__ --accept-routes

      # Disable public SSH — Tailscale SSH replaces it
      systemctl disable --now ssh.service || true
      systemctl disable --now sshd.service || true

      # Clone repo
      cd /opt/app
      git clone --branch __BRANCH__ --depth 1 __REPO__ repo

      # Resolve Tailscale FQDN for CORS / frontend URLs
      sleep 5
      TS_FQDN=$(tailscale status --json | python3 -c \
        "import sys,json; print(json.load(sys.stdin)['Self']['DNSName'].rstrip('.'))" \
        2>/dev/null || echo "__HOSTNAME__")
      sed -i "s|__FRONTEND_HOST__|http://${TS_FQDN}:8080|g" /opt/app/.env
      sed -i "s|__CORS__|http://${TS_FQDN}:8080,http://localhost|g" /opt/app/.env

      # Build and start
      cd /opt/app
      docker compose -f docker-compose.prod.yml build
      docker compose -f docker-compose.prod.yml up -d

      # Wait for healthy backend
      for i in $(seq 1 60); do
        curl -sf http://127.0.0.1:8080/api/v1/utils/health-check/ >/dev/null 2>&1 && break
        sleep 5
      done

      echo "=== Setup completed at $(date) ==="
      echo "App: http://${TS_FQDN}:8080 | Docs: http://${TS_FQDN}:8080/docs"

runcmd:
  - bash /opt/app/setup.sh
EOF

# Replace placeholders
declare -A PLACEHOLDERS=(
    [__TS_AUTH_KEY__]="${TS_AUTH_KEY}"
    [__HOSTNAME__]="${DROPLET_NAME}"
    [__REPO__]="${GITHUB_REPO}"
    [__BRANCH__]="${GITHUB_BRANCH}"
    [__PG_USER__]="${POSTGRES_USER}"
    [__PG_PW__]="${POSTGRES_PASSWORD}"
    [__PG_DB__]="${POSTGRES_DB}"
    [__SECRET_KEY__]="${SECRET_KEY}"
    [__SUPERUSER_EMAIL__]="${FIRST_SUPERUSER}"
    [__SUPERUSER_PW__]="${FIRST_SUPERUSER_PASSWORD}"
)
for key in "${!PLACEHOLDERS[@]}"; do
    CLOUD_INIT="${CLOUD_INIT//${key}/${PLACEHOLDERS[$key]}}"
done

CLOUD_INIT_FILE=$(mktemp)
echo "${CLOUD_INIT}" > "${CLOUD_INIT_FILE}"
trap 'rm -f "${CLOUD_INIT_FILE}"' EXIT

# ---------- Create Droplet ----------
info "Creating droplet: ${DROPLET_NAME}..."

if doctl compute droplet get "${DROPLET_NAME}" >/dev/null 2>&1; then
    warn "Droplet '${DROPLET_NAME}' already exists"
    DROPLET_IP=$(doctl compute droplet get "${DROPLET_NAME}" --format PublicIPv4 --no-header)
else
    doctl compute droplet create "${DROPLET_NAME}" \
        --size "${DROPLET_SIZE}" \
        --region "${DROPLET_REGION}" \
        --image "${DROPLET_IMAGE}" \
        --user-data-file "${CLOUD_INIT_FILE}" \
        --tag-name "evios" \
        --wait
    DROPLET_IP=$(doctl compute droplet get "${DROPLET_NAME}" --format PublicIPv4 --no-header)
    info "Droplet created: ${DROPLET_IP}"
fi

# ---------- Create Firewall ----------
FW_NAME="${DROPLET_NAME}-fw"
if doctl compute firewall list --format Name --no-header 2>/dev/null | grep -q "^${FW_NAME}$"; then
    warn "Firewall '${FW_NAME}' already exists"
else
    DROPLET_ID=$(doctl compute droplet get "${DROPLET_NAME}" --format ID --no-header)
    doctl compute firewall create \
        --name "${FW_NAME}" \
        --droplet-ids "${DROPLET_ID}" \
        --outbound-rules "protocol:tcp,ports:all,address:0.0.0.0/0,address:::/0 protocol:udp,ports:all,address:0.0.0.0/0,address:::/0 protocol:icmp,address:0.0.0.0/0,address:::/0" \
        --inbound-rules ""
    info "Firewall applied: all inbound blocked"
fi

# ---------- Wait for Tailscale ----------
TS_IP=""
if command -v tailscale >/dev/null 2>&1; then
    info "Waiting for Tailscale..."
    for _ in $(seq 1 40); do
        if tailscale status 2>/dev/null | grep -q "${DROPLET_NAME}"; then
            TS_IP=$(tailscale status 2>/dev/null | grep "${DROPLET_NAME}" | awk '{print $1}')
            info "Tailscale connected: ${TS_IP}"
            break
        fi
        printf "."
        sleep 15
    done
    echo ""
    [[ -z "${TS_IP}" ]] && warn "Not in Tailscale yet — check: tailscale status"
fi

# ---------- Summary ----------
echo ""
echo "============================================"
info "Deployment initiated!"
echo "============================================"
echo ""
echo "  Droplet:      ${DROPLET_NAME} (${DROPLET_IP})"
[[ -n "${TS_IP}" ]] && echo "  Tailscale IP: ${TS_IP}"
echo ""
echo "  PostgreSQL:   ${POSTGRES_USER} / ${POSTGRES_PASSWORD}"
echo "  Admin login:  ${FIRST_SUPERUSER} / ${FIRST_SUPERUSER_PASSWORD}"
echo ""
warn "SAVE THESE CREDENTIALS — they won't be shown again."
echo ""
echo "  Bootstrapping takes ~5-10 min. Then:"
echo ""
[[ -n "${TS_IP}" ]] && echo "  App:      http://${TS_IP}:8080" || echo "  App:      http://<tailscale-ip>:8080"
[[ -n "${TS_IP}" ]] && echo "  API docs: http://${TS_IP}:8080/docs" || echo "  API docs: http://<tailscale-ip>:8080/docs"
echo "  SSH:      ssh root@${DROPLET_NAME}"
echo "  Logs:     ssh root@${DROPLET_NAME} tail -f /var/log/setup.log"
echo "============================================"
