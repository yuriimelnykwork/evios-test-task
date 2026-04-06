#!/usr/bin/env bash
set -euo pipefail

# Destroy evios-app droplet and firewall on DigitalOcean

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

load_env() {
    local file="$1"
    [[ -f "$file" ]] || return 0
    while IFS= read -r line; do
        line="${line%%#*}"
        [[ "$line" =~ ^[[:space:]]*$ ]] && continue
        local key="${line%%=*}" val="${line#*=}"
        key="$(echo "$key" | xargs)"
        [[ -z "${!key:-}" && -n "$val" ]] && export "$key=$val"
    done < "$file"
}
load_env "${ENV_FILE:-${SCRIPT_DIR}/.env.deploy}"

DO_TOKEN="${DO_TOKEN:?Set DO_TOKEN in .env.deploy}"
DROPLET_NAME="${DROPLET_NAME:-evios-app}"
export DIGITALOCEAN_ACCESS_TOKEN="${DO_TOKEN}"

info()  { printf '\033[0;32m[INFO]\033[0m %s\n' "$*"; }
warn()  { printf '\033[1;33m[WARN]\033[0m %s\n' "$*"; }

printf '\033[0;31mThis will DESTROY droplet "%s" and its firewall.\033[0m\n' "${DROPLET_NAME}"
read -p "Type 'yes' to confirm: " confirm
[[ "$confirm" == "yes" ]] || { echo "Aborted."; exit 0; }

# Firewall
FW_NAME="${DROPLET_NAME}-fw"
FW_ID=$(doctl compute firewall list --format ID,Name --no-header 2>/dev/null | grep "${FW_NAME}" | awk '{print $1}' || true)
if [[ -n "$FW_ID" ]]; then
    doctl compute firewall delete "$FW_ID" --force
    info "Firewall deleted"
else
    warn "Firewall not found"
fi

# Droplet
if doctl compute droplet get "${DROPLET_NAME}" >/dev/null 2>&1; then
    doctl compute droplet delete "${DROPLET_NAME}" --force
    info "Droplet deleted"
else
    warn "Droplet not found"
fi

info "Done. Remove the machine from Tailscale: https://login.tailscale.com/admin/machines"
