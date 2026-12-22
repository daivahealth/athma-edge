# Docker Compose

Service topology for the Athma Edge BCP application.

## Services

| Service | Image | Internal Port | Exposed Port | Purpose |
|---------|-------|--------------|-------------|---------|
| postgres | postgres:16-alpine | 5432 | 127.0.0.1:**5433** | Database. Host port is 5433 to avoid colliding with other local Postgres instances; inside the stack it is `postgres:5432` |
| bcp-api | Build from ./backend | 3100 | — | NestJS API |
| n8n | n8nio/n8n:latest | 5678 | 127.0.0.1:5678 | Sync/ETL workflows |

## Network

All services on `bcp-network` (bridge driver).

## Volumes

| Volume | Type | Purpose |
|--------|------|---------|
| postgres_data | Named | PostgreSQL data persistence |
| n8n_data | Named | n8n workflow and credential storage |
| ./local-bcp-storage/pdfs/ | Bind mount | PDF document storage (shared by bcp-api and n8n) |
| ./init-scripts/ | Bind mount | PostgreSQL initialization scripts |

n8n only reads/writes this path because `N8N_RESTRICT_FILE_ACCESS_TO=/data/pdfs` allow-lists it explicitly — n8n's Read/Write Files from Disk (and other file-system) nodes refuse paths outside this list by default and fail with "Access to the file is not allowed" otherwise.

## Dependencies

```
postgres (healthcheck) ← bcp-api (serves the API and the SPA)
postgres ← n8n
```

## Init Scripts

Mounted to `/docker-entrypoint-initdb.d/` on the postgres container:

1. `001-create-databases.sql` — creates `bcp_db` and `n8n_db`

## Health Checks

- **postgres**: `pg_isready -U bcp_user -d bcp_db` every 10s
- **bcp-api**: depends on postgres health
- **bcp-api**: depends on postgres being healthy. Built from the repository root, because the image compiles the frontend as well as the API and ships `dist/` as `public/`

## Environment Variables

See `.env.example` at the project root. Key variables:

- `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`
- `DATABASE_URL` (for Prisma in bcp-api)
- `JWT_SECRET`, `JWT_EXPIRY`, `FRONTEND_ORIGIN`, `ADMIN_BOOTSTRAP_PASSWORD`
- `PDF_STORAGE_PATH`
- `N8N_BASIC_AUTH_USER`, `N8N_BASIC_AUTH_PASSWORD`
- `N8N_RESTRICT_FILE_ACCESS_TO` — fixed at `/data/pdfs` in both compose files; required for n8n's file-system nodes to write synced PDFs
- `NODE_FUNCTION_ALLOW_BUILTIN` — fixed at `fs,path`; n8n's Code node sandboxes `require()` by default, and several workflows (Step 6, Step 11) need these built-ins to read/write/delete PDFs directly
- `TZ` — site timezone, defaults to `Asia/Kolkata`. Drives the n8n container clock and
  `GENERIC_TIMEZONE`, which is what n8n cron/schedule triggers are evaluated against.
  The same `TZ` also overrides postgres's server-side `timezone` GUC (via `command: postgres -c timezone=...`),
  so `now()`/`CURRENT_TIMESTAMP` in Postgres agree with n8n's `DateTime.now()` instead of
  Postgres silently staying on UTC (its default) while n8n reports local time.
  All date-time columns are `TIMESTAMPTZ`, so offset-less values n8n writes are resolved in this
  zone and the API returns correct instants in any site timezone ([ADR-0006](../ADR/ADR-0006-timezone-aware-timestamps.md)).
  Changing `TZ` on an existing site is safe for stored data. Only new offset-less writes are affected.
  See [N8N-WORKFLOWS.md](N8N-WORKFLOWS.md) — leaving it unset makes every scheduled
  sync fire at the wrong local time with no error in the logs.

Security notes:

- The production compose file requires explicit secret values instead of shipping usable defaults.
- Postgres and n8n admin are bound to localhost to reduce external exposure.
- API sessions are cookie-based (`bcp_session`) and require `FRONTEND_ORIGIN` to be set correctly for browser access.
