-- Convert every TIMESTAMP(6) column to TIMESTAMPTZ(6).
--
-- Why: n8n writes these columns as site-local wall-clock strings
-- (DateTime.now().format(...)) and via now()/CURRENT_TIMESTAMP under the
-- postgres `timezone` override (= site TZ). A naive TIMESTAMP keeps only the
-- wall-clock value, and Prisma always reads naive timestamps as UTC, so the
-- API returned instants shifted by the site's UTC offset ("Last synced: -3h ago"
-- in IST, silently +5h stale in America/Bogota). With TIMESTAMPTZ, Postgres
-- resolves offset-less input in the session TimeZone (the site TZ), keeps
-- explicit offsets (Prisma, ISO strings with Z), and every reader gets the
-- correct instant.
--
-- Existing values: the cast below needs to know which zone each stored
-- wall-clock value was written in.
--   * Sync-owned columns (written by n8n)      -> session TimeZone (site TZ).
--   * App-owned columns (written by Prisma, UTC) -> 'UTC'.
--   * bcp_active_patient mixes both: BCP_LOCAL temp patients are written by
--     the API (UTC); everything else comes from n8n (site TZ).
-- Sync-owned rows are rewritten on every sync run, so any row whose original
-- zone differs from this assumption self-corrects on the next sync.

-- ─── bcp_active_patient (mixed: n8n + BCP_LOCAL temp patients) ───────────────
ALTER TABLE "bcp_active_patient"
  ALTER COLUMN "admission_datetime"     TYPE TIMESTAMPTZ(6) USING CASE WHEN "source_system" = 'BCP_LOCAL' THEN "admission_datetime"     AT TIME ZONE 'UTC' ELSE "admission_datetime"     AT TIME ZONE current_setting('TimeZone') END,
  ALTER COLUMN "visit_start_datetime"   TYPE TIMESTAMPTZ(6) USING CASE WHEN "source_system" = 'BCP_LOCAL' THEN "visit_start_datetime"   AT TIME ZONE 'UTC' ELSE "visit_start_datetime"   AT TIME ZONE current_setting('TimeZone') END,
  ALTER COLUMN "discharge_datetime"     TYPE TIMESTAMPTZ(6) USING CASE WHEN "source_system" = 'BCP_LOCAL' THEN "discharge_datetime"     AT TIME ZONE 'UTC' ELSE "discharge_datetime"     AT TIME ZONE current_setting('TimeZone') END,
  ALTER COLUMN "active_from"            TYPE TIMESTAMPTZ(6) USING CASE WHEN "source_system" = 'BCP_LOCAL' THEN "active_from"            AT TIME ZONE 'UTC' ELSE "active_from"            AT TIME ZONE current_setting('TimeZone') END,
  ALTER COLUMN "active_until"           TYPE TIMESTAMPTZ(6) USING CASE WHEN "source_system" = 'BCP_LOCAL' THEN "active_until"           AT TIME ZONE 'UTC' ELSE "active_until"           AT TIME ZONE current_setting('TimeZone') END,
  ALTER COLUMN "last_seen_in_source_at" TYPE TIMESTAMPTZ(6) USING CASE WHEN "source_system" = 'BCP_LOCAL' THEN "last_seen_in_source_at" AT TIME ZONE 'UTC' ELSE "last_seen_in_source_at" AT TIME ZONE current_setting('TimeZone') END,
  ALTER COLUMN "last_synced_at"         TYPE TIMESTAMPTZ(6) USING CASE WHEN "source_system" = 'BCP_LOCAL' THEN "last_synced_at"         AT TIME ZONE 'UTC' ELSE "last_synced_at"         AT TIME ZONE current_setting('TimeZone') END,
  ALTER COLUMN "created_at"             TYPE TIMESTAMPTZ(6) USING CASE WHEN "source_system" = 'BCP_LOCAL' THEN "created_at"             AT TIME ZONE 'UTC' ELSE "created_at"             AT TIME ZONE current_setting('TimeZone') END,
  ALTER COLUMN "updated_at"             TYPE TIMESTAMPTZ(6) USING CASE WHEN "source_system" = 'BCP_LOCAL' THEN "updated_at"             AT TIME ZONE 'UTC' ELSE "updated_at"             AT TIME ZONE current_setting('TimeZone') END;

-- ─── Sync-owned tables (n8n) → site TZ ───────────────────────────────────────
ALTER TABLE "bcp_patient_clinical_profile"
  ALTER COLUMN "last_clinical_update_at" TYPE TIMESTAMPTZ(6) USING "last_clinical_update_at" AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "last_synced_at"          TYPE TIMESTAMPTZ(6) USING "last_synced_at"          AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "created_at"              TYPE TIMESTAMPTZ(6) USING "created_at"              AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "updated_at"              TYPE TIMESTAMPTZ(6) USING "updated_at"              AT TIME ZONE current_setting('TimeZone');

ALTER TABLE "bcp_patient_pdf_document"
  ALTER COLUMN "document_datetime" TYPE TIMESTAMPTZ(6) USING "document_datetime" AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "last_synced_at"    TYPE TIMESTAMPTZ(6) USING "last_synced_at"    AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "created_at"        TYPE TIMESTAMPTZ(6) USING "created_at"        AT TIME ZONE current_setting('TimeZone');

ALTER TABLE "bcp_patient_clinical_summary"
  ALTER COLUMN "admission_datetime"     TYPE TIMESTAMPTZ(6) USING "admission_datetime"     AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "visit_start_datetime"   TYPE TIMESTAMPTZ(6) USING "visit_start_datetime"   AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "document_datetime"      TYPE TIMESTAMPTZ(6) USING "document_datetime"      AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "last_seen_in_source_at" TYPE TIMESTAMPTZ(6) USING "last_seen_in_source_at" AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "last_synced_at"         TYPE TIMESTAMPTZ(6) USING "last_synced_at"         AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "created_at"             TYPE TIMESTAMPTZ(6) USING "created_at"             AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "updated_at"             TYPE TIMESTAMPTZ(6) USING "updated_at"             AT TIME ZONE current_setting('TimeZone');

ALTER TABLE "bcp_sync_status"
  ALTER COLUMN "last_successful_sync_at" TYPE TIMESTAMPTZ(6) USING "last_successful_sync_at" AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "last_attempt_at"         TYPE TIMESTAMPTZ(6) USING "last_attempt_at"         AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "created_at"              TYPE TIMESTAMPTZ(6) USING "created_at"              AT TIME ZONE current_setting('TimeZone'),
  ALTER COLUMN "updated_at"              TYPE TIMESTAMPTZ(6) USING "updated_at"              AT TIME ZONE current_setting('TimeZone');

-- ─── App-owned tables (Prisma, UTC) ──────────────────────────────────────────
ALTER TABLE "bcp_audit_log"
  ALTER COLUMN "event_timestamp" TYPE TIMESTAMPTZ(6) USING "event_timestamp" AT TIME ZONE 'UTC';

ALTER TABLE "bcp_user"
  ALTER COLUMN "last_login_at" TYPE TIMESTAMPTZ(6) USING "last_login_at" AT TIME ZONE 'UTC',
  ALTER COLUMN "created_at"    TYPE TIMESTAMPTZ(6) USING "created_at"    AT TIME ZONE 'UTC',
  ALTER COLUMN "updated_at"    TYPE TIMESTAMPTZ(6) USING "updated_at"    AT TIME ZONE 'UTC';

ALTER TABLE "bcp_role"
  ALTER COLUMN "created_at" TYPE TIMESTAMPTZ(6) USING "created_at" AT TIME ZONE 'UTC',
  ALTER COLUMN "updated_at" TYPE TIMESTAMPTZ(6) USING "updated_at" AT TIME ZONE 'UTC';

ALTER TABLE "bcp_user_role"
  ALTER COLUMN "created_at" TYPE TIMESTAMPTZ(6) USING "created_at" AT TIME ZONE 'UTC';

ALTER TABLE "bcp_clinical_note"
  ALTER COLUMN "created_at" TYPE TIMESTAMPTZ(6) USING "created_at" AT TIME ZONE 'UTC';
