# Implementation Notes

## What Was Done

Implemented RBAC on top of the full-stack-fastapi-template. Backend and frontend enforce the same permission model consistently.

**Backend**:
- Added `UserRole` enum (`admin`, `manager`, `member`) to the `User` model with `member` as default
- `require_role()` dependency factory in `deps.py` with typed aliases `AdminUser` and `ManagerOrAdmin`
- Added structured logging for access denials and invalid authentication
- All sensitive endpoints protected: list users, create user, update/delete any user, view metrics
- Alembic migration for the `role` column
- 5 test classes covering allowed and denied scenarios for every protected action

**Frontend**:
- `permissions.ts` — single source of truth for role-to-capability mapping
- Route guards via `beforeLoad` redirect unauthorized users to `/forbidden` before render
- Sidebar hides links the current user cannot access
- `/forbidden` page with a friendly Access Denied message
- Metrics page fetches real data from `GET /utils/metrics`

## Scope Cuts

**No Playwright / E2E tests** — the existing Playwright setup requires a running environment with seeded users. Given the timebox, focused backend unit tests on critical auth paths are a better trade-off than brittle E2E setup.

**No resource-level permissions** — all checks are action-based (role vs. endpoint), not resource-based (e.g. "can this manager see only their team's users"). The current surface doesn't require it.

## Infrastructure: One-Click Deploy

Added `infra/deploy/deploy.sh` — a single script that deploys the full stack to a DigitalOcean droplet with no public ports. All access is through Tailscale VPN tunnel.

**How it works**: The script uses `doctl` to create a droplet with a cloud-init script baked in. Cloud-init runs on first boot (no SSH needed) and: installs Docker + Tailscale, clones the repo, builds images, starts containers, disables SSH, blocks all inbound ports via UFW + DO firewall. Nginx on port 8080 proxies `/` to the React frontend and `/api/` to FastAPI backend.

**Key decisions**:
- Tailscale SSH replaces OpenSSH — no public port 22, no SSH keys to manage
- cloud-init handles all provisioning — truly one-click, no manual steps after `./deploy.sh`
- DigitalOcean firewall + UFW — defense in depth, both block all inbound

## What I'd Do With More Time

- Add Playwright tests for the forbidden redirect flow and role-specific sidebar visibility
- Consider extracting role checks into a small policy table if the number of roles or actions grows beyond ~5
- Add a `redeploy.sh` script that pulls latest code and rebuilds on the existing droplet
- Set up Tailscale Funnel for public HTTPS access without a custom domain
