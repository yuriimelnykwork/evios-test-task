# Full Stack FastAPI Template — RBAC Implementation

Role-based access control added on top of the [full-stack-fastapi-template](https://github.com/fastapi/full-stack-fastapi-template).

**Stack**: FastAPI · SQLModel · PostgreSQL · React · TypeScript · Docker Compose

---

## Table of Contents

- [Permission Matrix](#permission-matrix)
- [Authorization Approach](#authorization-approach)
- [Auth Flow Diagram](#auth-flow-diagram)
- [How to Run Locally](#how-to-run-locally)
- [Seed Test Data](#seed-test-data)
- [How to Run Tests](#how-to-run-tests)
- [Database Migrations](#database-migrations)
- [Deploy to DigitalOcean (One-Click)](#deploy-to-digitalocean-one-click)
- [Architecture Decision Records](#architecture-decision-records)

---

## Permission Matrix

| Action | admin | manager | member |
|--------|:-----:|:-------:|:------:|
| List all users | ✓ | ✓ | ✗ |
| Create user | ✓ | ✗ | ✗ |
| Update any user's profile | ✓ | ✗ | ✗ |
| Delete user | ✓ | ✗ | ✗ |
| View metrics | ✓ | ✓ | ✗ |
| View own profile | ✓ | ✓ | ✓ |
| Update own profile | ✓ | ✓ | ✓ |

---

## Authorization Approach

**Roles are stored in the database** as an enum (`admin`, `manager`, `member`) on the `User` model. The default role for new users is `member`. Role is returned by `GET /users/me`, so the frontend always has the current user's role available after login.

**Backend checks live in FastAPI dependencies** (`backend/app/api/deps.py`), not in route handlers. A single `require_role(allowed_roles)` factory produces typed dependency aliases: `AdminUser` and `ManagerOrAdmin`. Declaring the right type in a route's function signature is all it takes to protect an endpoint — no decorators, no middleware, no scattered `if` checks.

**Frontend reads capabilities from a single utility** (`frontend/src/utils/permissions.ts`) — pure functions like `canListUsers(user)` and `canViewMetrics(user)` that map role to boolean. All UI logic imports from there. Route guards use TanStack Router's `beforeLoad` to fetch the current user and redirect to `/forbidden` before the page renders. Sidebar navigation hides links the user cannot access.

**Adding a new protected endpoint** requires touching exactly two places: the route file (declare the dependency type) and — if there's a matching UI — `permissions.ts` plus the route's `beforeLoad`.

---

## Auth Flow Diagram

```mermaid
sequenceDiagram
    actor User
    participant Frontend
    participant Router as TanStack Router<br/>(beforeLoad)
    participant API as FastAPI
    participant Deps as deps.py<br/>(require_role)
    participant DB as PostgreSQL

    User->>Frontend: Navigate to /metrics (as member)
    Frontend->>API: GET /users/me
    API-->>Frontend: { role: "member" }
    Frontend->>Router: canViewMetrics(user) → false
    Router-->>User: Redirect to /forbidden

    User->>Frontend: Navigate to /metrics (as manager)
    Frontend->>API: GET /users/me
    API-->>Frontend: { role: "manager" }
    Frontend->>Router: canViewMetrics(user) → true
    Router->>Frontend: Render Metrics page
    Frontend->>API: GET /utils/metrics
    API->>Deps: ManagerOrAdmin check
    Deps->>DB: Verify role
    DB-->>Deps: role = "manager" ✓
    API-->>Frontend: { total_users, total_items, users_by_role }
```

---

## How to Run Locally

**Prerequisites**: Docker Desktop

```bash
# 1. Clone the repo
git clone <repo-url>
cd evios-test-task

# 2. Start all services
docker-compose up -d

# 3. Services available at:
#    Frontend:       http://localhost:5173
#    Backend API:    http://localhost:8000/api/v1
#    API docs:       http://localhost:8000/docs
#    Mailcatcher:    http://localhost:1080
```

The first superuser is created automatically on startup using values from `.env`:

```
FIRST_SUPERUSER=admin@example.com
FIRST_SUPERUSER_PASSWORD=changethis
```

---

## Seed Test Data

Log in as admin and use the Admin panel in the UI, or create users via the API:

```bash
# Get admin token
TOKEN=$(curl -s -X POST http://localhost:8000/api/v1/login/access-token \
  -d "username=admin@example.com&password=changethis" \
  | jq -r '.access_token')

# Create a manager
curl -X POST http://localhost:8000/api/v1/users/ \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"email": "manager@example.com", "password": "password123", "role": "manager"}'

# Create a member
curl -X POST http://localhost:8000/api/v1/users/ \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"email": "member@example.com", "password": "password123", "role": "member"}'
```

---

## How to Run Tests

```bash
# RBAC-specific tests
docker-compose exec backend pytest tests/api/routes/test_rbac.py -v

# All backend tests
docker-compose exec backend pytest
```

The RBAC test suite covers all critical authorization paths — both allowed and denied scenarios — across five test classes: `TestListUsers`, `TestCreateUser`, `TestMetrics`, `TestOwnProfile`, `TestUpdateAnyProfile`.

---

## Database Migrations

A migration adding the `role` column to the `user` table is included (`a1b2c3d4e5f6_add_role_to_user.py`). Migrations run automatically on startup. To run manually:

```bash
docker-compose exec backend alembic upgrade head
```

---

## Observability

All denied access attempts are logged via `logging.getLogger("app.auth")` at `WARNING` level. Covered events:

- **Role-based denials** (`deps.py`): user, role, path, method, required roles
- **Failed logins** (`login.py`): invalid credentials, inactive user
- **Token failures** (`deps.py`): invalid/expired token, user not found
- **Inline auth checks** (`users.py`, `items.py`): unauthorized profile view, item access, admin self-delete

Example log output:
```
WARNING app.auth: Access denied: user=member@example.com role=member path=/api/v1/users/ method=GET required=['admin', 'manager']
WARNING app.auth: Login failed: invalid credentials for email=unknown@example.com
```

---

## Deploy to DigitalOcean (One-Click)

Deploys the full stack (backend + frontend + PostgreSQL) to a DigitalOcean droplet with **zero public ports** — all access is through a Tailscale VPN tunnel.

### Prerequisites

| Tool | Install |
|------|---------|
| `doctl` | `brew install doctl` |
| Tailscale | [tailscale.com/download](https://tailscale.com/download) (must be running on your machine) |
| DigitalOcean API token | [cloud.digitalocean.com/account/api/tokens](https://cloud.digitalocean.com/account/api/tokens) |
| Tailscale auth key | [login.tailscale.com/admin/settings/keys](https://login.tailscale.com/admin/settings/keys) — create a **reusable** key |

### Steps

```bash
# 1. Configure credentials
cd infra/deploy
cp .env.deploy.example .env.deploy
# Edit .env.deploy — set DO_TOKEN and TS_AUTH_KEY

# 2. Deploy (creates droplet, builds images, starts everything)
./deploy.sh

# 3. Wait ~5-10 minutes for build to finish, then open:
#    App:       http://<tailscale-ip>:8080
#    API docs:  http://<tailscale-ip>:8080/docs
#    SSH:       ssh root@evios-app
```

### What the Script Does

1. Creates a DigitalOcean droplet with a cloud-init script (no SSH needed)
2. Cloud-init installs Docker, Tailscale, clones the repo, builds and starts all containers
3. Blocks **all inbound ports** (DigitalOcean firewall + UFW)
4. Disables SSH daemon — access only via Tailscale SSH (`ssh root@evios-app`)
5. Nginx reverse proxy on port 8080: `/` → frontend, `/api/` → backend

### Architecture

```
┌──────────────────────────────────────────────────┐
│  DigitalOcean Droplet (all ports blocked)         │
│                                                    │
│  ┌──────────┐  ┌──────────┐  ┌──────────────────┐ │
│  │ Nginx    │→ │ Frontend │  │ Backend (FastAPI) │ │
│  │ :8080    │→ │ :80      │  │ :8000             │ │
│  └──────────┘  └──────────┘  └──────────────────┘ │
│       │                            │               │
│       │         ┌──────────────┐   │               │
│       │         │ PostgreSQL   │←──┘               │
│       │         │ :5432        │                    │
│       │         └──────────────┘                    │
│       │                                            │
│  ┌────┴────────────────────────────┐               │
│  │ Tailscale (WireGuard tunnel)    │               │
│  │ SSH + HTTP access via VPN only  │               │
│  └─────────────────────────────────┘               │
└──────────────────────────────────────────────────┘
         │
         │  WireGuard tunnel (encrypted)
         │
┌────────┴───────────┐
│ Your machine       │
│ (Tailscale client) │
│ http://<ts-ip>:8080│
└────────────────────┘
```

### Destroy

```bash
cd infra/deploy
./destroy.sh
# Also remove the machine from Tailscale admin:
# https://login.tailscale.com/admin/machines
```

---

## Architecture Decision Records

### ADR 1: Authorization in Dependencies, Not Middleware

**Problem**: Where should role checks live — middleware, route decorators, or FastAPI dependencies?

**Options considered**:
- Middleware: runs on every request, harder to make route-specific
- Custom decorators: adds boilerplate, less idiomatic in FastAPI
- FastAPI dependencies: native pattern, composable, testable in isolation

**Decision**: FastAPI dependencies. A single `require_role(allowed_roles)` factory creates typed aliases (`AdminUser`, `ManagerOrAdmin`). Declaring the type in a route's signature both documents and enforces the permission — one line per endpoint.

**Trade-offs**: Slightly less flexible than a full policy engine, but the simplicity is the point. For this surface area, a policy engine (e.g. Casbin) would be over-engineered and harder to read at a glance.

---

### ADR 2: Frontend Permissions as Pure Functions

**Problem**: How should the frontend determine what to show or hide based on the user's role?

**Options considered**:
- Check `user.role === "admin"` inline in each component — readable but scattered
- Fetch a permissions object from the API — adds a round-trip and a new endpoint to maintain
- Centralize in a `permissions.ts` utility — single source of truth, easy to update

**Decision**: `permissions.ts` with named boolean functions (`canListUsers`, `canCreateUser`, etc.). The frontend gets the user's role from `GET /users/me` (already called on every page load), so no extra requests are needed.

**Trade-offs**: If permissions become complex (e.g. resource-level rules), this pattern would need to evolve toward a policy engine. For the current three-role, action-based model it is the clearest option.
