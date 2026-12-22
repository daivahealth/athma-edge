# ADR-0006: Timezone-Aware Timestamps

**Status:** Accepted
**Date:** 2026-11-16

## Context

Edge boxes run in different site timezones (e.g. `Asia/Kolkata`, `America/Bogota`), set once via `TZ` in `.env`. That `TZ` drives the n8n clock and Postgres's `timezone` GUC (see [DOCKER-COMPOSE.md](../deployment/DOCKER-COMPOSE.md)).

All date-time columns were originally naive `TIMESTAMP(6)`. n8n writes them as site-local wall-clock values (`DateTime.now().format('yyyy-MM-dd HH:mm:ss')`, or `now()`/`CURRENT_TIMESTAMP` under the site `timezone`). A naive column stores only the wall-clock value, and Prisma always reads naive timestamps as UTC. The API therefore returned instants shifted by the site's UTC offset. In IST, `last_synced_at` was 5h30m in the future and the UI showed "Last synced: -12192s ago". In Bogota (UTC-5), data looked 5 hours older than it was, so the stale-data banner was always on.

## Decision

- Every date-time column is `TIMESTAMPTZ(6)` (`@db.Timestamptz(6)` in Prisma).
- Postgres resolves offset-less input (n8n's local strings, `now()`) in the session `TimeZone`, which is the site `TZ`. It keeps explicit offsets (Prisma writes, ISO strings ending in `Z`) as given.
- Date-only columns (`date_of_birth`, `business_date`) remain `DATE`.
- The API returns true instants (ISO-8601 UTC). The browser formats them in its local timezone.

Migration `20261116000000_timestamps_to_timestamptz` converts existing data as follows:

- Sync-owned tables (written by n8n) are read as site `TZ`.
- App-owned tables (`bcp_audit_log`, `bcp_user`, `bcp_role`, `bcp_user_role`, `bcp_clinical_note`) are read as UTC.
- `bcp_active_patient` rows with `source_system = 'BCP_LOCAL'` are read as UTC.

Any sync-owned row that was written in a different zone corrects itself on the next sync run.

## Consequences

- No n8n workflow changes are needed, and the same build is correct in any site timezone.
- `TZ` must be set correctly on the `postgres` service. Offset-less n8n values are interpreted in it.
- New date-time columns must use `@db.Timestamptz(6)`.
