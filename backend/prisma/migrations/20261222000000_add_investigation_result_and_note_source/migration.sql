-- Bring two n8n-owned schema pieces under Prisma migrations:
--   1. bcp_patient_investigation_result (written by n8n Step 7, read by Steps 10/11)
--   2. bcp_clinical_note.source / recorded_at (written by n8n Step 5)
--
-- Some sites (e.g. NH) already created these by hand before this migration
-- existed. Every statement is therefore idempotent: on a fresh database it
-- creates the objects; on an existing one it keeps the data and only normalises
-- column types to match schema.prisma (enum category, JSONB payload,
-- TIMESTAMPTZ timestamps — see ADR-0006).

-- ─── investigation_category_enum ─────────────────────────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'investigation_category_enum') THEN
    CREATE TYPE "investigation_category_enum" AS ENUM ('LAB', 'RAD', 'OTHER');
  END IF;
END $$;

-- ─── bcp_patient_investigation_result ────────────────────────────────────────
CREATE TABLE IF NOT EXISTS "bcp_patient_investigation_result" (
    "id" BIGSERIAL NOT NULL,
    "tenant_id" VARCHAR(100) NOT NULL,
    "source_system" VARCHAR(100) NOT NULL,
    "patient_id" VARCHAR(100),
    "mrn" VARCHAR(50) NOT NULL,
    "uhid" VARCHAR(50),
    "encounter_id" VARCHAR(100),
    "visit_number" VARCHAR(50),
    "category" "investigation_category_enum" NOT NULL,
    "result_data" JSONB NOT NULL,
    "last_synced_at" TIMESTAMPTZ(6) NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "bcp_patient_investigation_result_pkey" PRIMARY KEY ("id")
);

-- Hand-created tables may be missing columns. Added as nullable so this cannot
-- fail on existing rows; n8n Step 7 populates all of them on every insert.
ALTER TABLE "bcp_patient_investigation_result"
  ADD COLUMN IF NOT EXISTS "patient_id" VARCHAR(100),
  ADD COLUMN IF NOT EXISTS "uhid" VARCHAR(50),
  ADD COLUMN IF NOT EXISTS "encounter_id" VARCHAR(100),
  ADD COLUMN IF NOT EXISTS "visit_number" VARCHAR(50),
  ADD COLUMN IF NOT EXISTS "created_at" TIMESTAMPTZ(6) DEFAULT CURRENT_TIMESTAMP,
  ADD COLUMN IF NOT EXISTS "updated_at" TIMESTAMPTZ(6) DEFAULT CURRENT_TIMESTAMP;

-- Normalise column types on a pre-existing table.
DO $$
DECLARE
  col RECORD;
BEGIN
  -- category: any other enum/text type -> investigation_category_enum.
  -- Fails (and rolls back) if a row holds a value outside LAB/RAD/OTHER.
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'bcp_patient_investigation_result'
      AND column_name = 'category'
      AND udt_name <> 'investigation_category_enum'
  ) THEN
    ALTER TABLE "bcp_patient_investigation_result"
      ALTER COLUMN "category" TYPE "investigation_category_enum"
      USING "category"::text::"investigation_category_enum";
  END IF;

  -- result_data: json/text -> jsonb.
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'bcp_patient_investigation_result'
      AND column_name = 'result_data'
      AND data_type <> 'jsonb'
  ) THEN
    ALTER TABLE "bcp_patient_investigation_result"
      ALTER COLUMN "result_data" TYPE JSONB USING "result_data"::jsonb;
  END IF;

  -- Naive timestamps -> TIMESTAMPTZ. n8n wrote them as site-local wall-clock,
  -- so interpret them in the session TimeZone (the site TZ), as in
  -- 20261116000000_timestamps_to_timestamptz.
  FOR col IN
    SELECT column_name FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'bcp_patient_investigation_result'
      AND column_name IN ('last_synced_at', 'created_at', 'updated_at')
      AND data_type = 'timestamp without time zone'
  LOOP
    EXECUTE format(
      'ALTER TABLE "bcp_patient_investigation_result" ALTER COLUMN %I TYPE TIMESTAMPTZ(6) USING %I AT TIME ZONE current_setting(''TimeZone'')',
      col.column_name, col.column_name
    );
  END LOOP;
END $$;

ALTER TABLE "bcp_patient_investigation_result"
  ALTER COLUMN "created_at" SET DEFAULT CURRENT_TIMESTAMP,
  ALTER COLUMN "updated_at" SET DEFAULT CURRENT_TIMESTAMP;

CREATE INDEX IF NOT EXISTS "idx_investigation_result_tenant_mrn"
  ON "bcp_patient_investigation_result"("tenant_id", "mrn");
CREATE INDEX IF NOT EXISTS "idx_investigation_result_encounter_id"
  ON "bcp_patient_investigation_result"("encounter_id");

-- ─── bcp_clinical_note: HIS-synced note metadata ─────────────────────────────
ALTER TABLE "bcp_clinical_note"
  ADD COLUMN IF NOT EXISTS "source" VARCHAR(50),
  ADD COLUMN IF NOT EXISTS "recorded_at" TIMESTAMPTZ(6);

-- recorded_at created by hand as a naive timestamp: n8n Step 5 wrote the HIS
-- createdOn value as site-local wall-clock.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'bcp_clinical_note'
      AND column_name = 'recorded_at'
      AND data_type = 'timestamp without time zone'
  ) THEN
    ALTER TABLE "bcp_clinical_note"
      ALTER COLUMN "recorded_at" TYPE TIMESTAMPTZ(6)
      USING "recorded_at" AT TIME ZONE current_setting('TimeZone');
  END IF;
END $$;
