# Implementation Notes

## What Was Done

Implemented RBAC on top of the full-stack-fastapi-template. Backend and frontend enforce the same permission model consistently.

**Backend**:
- Added `UserRole` enum (`admin`, `manager`, `member`) to the `User` model with `member` as default
- `require_role()` dependency factory in `deps.py` with typed aliases `AdminUser` and `ManagerOrAdmin`
- Added structured JSON logging for access denials and invalid authentication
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

## What I'd Do With More Time

- Add Playwright tests for the forbidden redirect flow and role-specific sidebar visibility
- Consider extracting role checks into a small policy table if the number of roles or actions grows beyond ~5
