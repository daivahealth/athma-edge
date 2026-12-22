-- Bring the remaining n8n-owned schema pieces under Prisma migrations:
--   1. bcp_patient_clinical_profile.intake_output_chart (n8n Step 9 writes, Steps 10/11 read)
--   2. bcp_discharge_patient (n8n Step 8 writes)
--
-- Like 20261222000000, every statement is idempotent: a fresh database gets
-- the objects created; a site that created them by hand (e.g. NH) keeps its
-- data and only has column types normalised to match schema.prisma.

-- ─── bcp_patient_clinical_profile.intake_output_chart ────────────────────────
ALTER TABLE "bcp_patient_clinical_profile"
  ADD COLUMN IF NOT EXISTS "intake_output_chart" JSONB;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'bcp_patient_clinical_profile'
      AND column_name = 'intake_output_chart'
      AND data_type <> 'jsonb'
  ) THEN
    ALTER TABLE "bcp_patient_clinical_profile"
      ALTER COLUMN "intake_output_chart" TYPE JSONB USING "intake_output_chart"::jsonb;
  END IF;
END $$;

-- ─── bcp_discharge_patient ───────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS "bcp_discharge_patient" (
    "id" BIGSERIAL NOT NULL,
    "tenant_id" VARCHAR(100),
    "patient_id" VARCHAR(100),
    "mrn" VARCHAR(50),
    "patient_name" VARCHAR(255),
    "mobile_number" VARCHAR(30),
    "age" INTEGER,
    "gender" VARCHAR(20),
    "birth_date" DATE,
    "admission_date" TIMESTAMPTZ(6),
    "admission_type" VARCHAR(50),
    "visit_number" VARCHAR(50),
    "visit_date" TIMESTAMPTZ(6),
    "consultant_id" VARCHAR(100),
    "consultant_name" VARCHAR(255),
    "unit" VARCHAR(100),
    "ward" VARCHAR(100),
    "discharge_date" TIMESTAMPTZ(6),
    "encounter_number" VARCHAR(100),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "bcp_discharge_patient_pkey" PRIMARY KEY ("id")
);

-- Columns a hand-created table may lack. tenant_id and created_at are new;
-- created_at back-fills existing rows with the migration time.
ALTER TABLE "bcp_discharge_patient"
  ADD COLUMN IF NOT EXISTS "tenant_id" VARCHAR(100),
  ADD COLUMN IF NOT EXISTS "patient_id" VARCHAR(100),
  ADD COLUMN IF NOT EXISTS "mrn" VARCHAR(50),
  ADD COLUMN IF NOT EXISTS "patient_name" VARCHAR(255),
  ADD COLUMN IF NOT EXISTS "mobile_number" VARCHAR(30),
  ADD COLUMN IF NOT EXISTS "age" INTEGER,
  ADD COLUMN IF NOT EXISTS "gender" VARCHAR(20),
  ADD COLUMN IF NOT EXISTS "birth_date" DATE,
  ADD COLUMN IF NOT EXISTS "admission_date" TIMESTAMPTZ(6),
  ADD COLUMN IF NOT EXISTS "admission_type" VARCHAR(50),
  ADD COLUMN IF NOT EXISTS "visit_number" VARCHAR(50),
  ADD COLUMN IF NOT EXISTS "visit_date" TIMESTAMPTZ(6),
  ADD COLUMN IF NOT EXISTS "consultant_id" VARCHAR(100),
  ADD COLUMN IF NOT EXISTS "consultant_name" VARCHAR(255),
  ADD COLUMN IF NOT EXISTS "unit" VARCHAR(100),
  ADD COLUMN IF NOT EXISTS "ward" VARCHAR(100),
  ADD COLUMN IF NOT EXISTS "discharge_date" TIMESTAMPTZ(6),
  ADD COLUMN IF NOT EXISTS "encounter_number" VARCHAR(100),
  ADD COLUMN IF NOT EXISTS "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- Normalise column types on a pre-existing table.
DO $$
DECLARE
  col RECORD;
BEGIN
  -- External IDs are VARCHAR, never numeric (ADR-0004). Lossless: number -> text.
  FOR col IN
    SELECT column_name FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'bcp_discharge_patient'
      AND column_name IN ('patient_id', 'consultant_id')
      AND data_type NOT IN ('character varying', 'text')
  LOOP
    EXECUTE format(
      'ALTER TABLE "bcp_discharge_patient" ALTER COLUMN %I TYPE VARCHAR(100) USING %I::text',
      col.column_name, col.column_name
    );
  END LOOP;

  -- HIS date-times stored as naive timestamps: n8n wrote them as site-local
  -- wall-clock, so interpret them in the session TimeZone (the site TZ).
  FOR col IN
    SELECT column_name FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'bcp_discharge_patient'
      AND column_name IN ('admission_date', 'visit_date', 'discharge_date')
      AND data_type = 'timestamp without time zone'
  LOOP
    EXECUTE format(
      'ALTER TABLE "bcp_discharge_patient" ALTER COLUMN %I TYPE TIMESTAMPTZ(6) USING %I AT TIME ZONE current_setting(''TimeZone'')',
      col.column_name, col.column_name
    );
  END LOOP;

  -- birth_date is a calendar date; drop any time part.
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'bcp_discharge_patient'
      AND column_name = 'birth_date'
      AND data_type IN ('timestamp without time zone', 'timestamp with time zone')
  ) THEN
    ALTER TABLE "bcp_discharge_patient"
      ALTER COLUMN "birth_date" TYPE DATE USING "birth_date"::date;
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS "idx_discharge_patient_mrn"
  ON "bcp_discharge_patient"("mrn");
CREATE INDEX IF NOT EXISTS "idx_discharge_patient_encounter_number"
  ON "bcp_discharge_patient"("encounter_number");
