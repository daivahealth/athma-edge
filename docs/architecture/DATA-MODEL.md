# Data Model

Complete database schema reference for Athma Edge. All tables live in a single PostgreSQL database (`bcp_db`).

## Design Principles

- External IDs are VARCHAR (not UUID) — they come from source HIS systems
- Soft delete via `is_active`, `active_from`, `active_until`, `business_date`
- Every table includes `tenant_id` for multi-tenant scoping
- JSONB for semi-structured clinical data (vitals, medications, investigations)
- BIGSERIAL for internal primary keys
- All date-time columns are `TIMESTAMPTZ(6)` (never naive `TIMESTAMP`); offset-less values written by n8n are resolved in the site `TZ`. Date-only columns (`date_of_birth`, `business_date`) stay `DATE`. See [ADR-0006](../ADR/ADR-0006-timezone-aware-timestamps.md)

## Tables

### bcp_active_patient

Active patient census and patient search table.

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | NO | | |
| source_system | VARCHAR(100) | NO | | |
| patient_id | VARCHAR(100) | YES | | External patient ID |
| mrn | VARCHAR(50) | NO | | Medical Record Number |
| uhid | VARCHAR(50) | YES | | Unique Health ID |
| encounter_id | VARCHAR(100) | YES | | |
| visit_number | VARCHAR(50) | YES | | |
| patient_name | VARCHAR(255) | NO | | |
| date_of_birth | DATE | YES | | |
| age | VARCHAR(20) | YES | | Stored as string (e.g., "45Y", "3M") |
| gender | VARCHAR(20) | YES | | |
| mobile_number | VARCHAR(30) | YES | | |
| care_setting | VARCHAR(30) | NO | | INPATIENT, OUTPATIENT, DAYCARE, EMERGENCY |
| encounter_status | VARCHAR(50) | YES | | |
| appointment_status | VARCHAR(50) | YES | | |
| business_date | DATE | NO | | |
| unit_name | VARCHAR(100) | YES | | |
| ward_name | VARCHAR(100) | YES | | |
| bed_number | VARCHAR(50) | YES | | |
| consultant_id | VARCHAR(100) | YES | | |
| consultant_name | VARCHAR(255) | YES | | |
| admission_datetime | TIMESTAMPTZ | YES | | |
| visit_start_datetime | TIMESTAMPTZ | YES | | |
| discharge_datetime | TIMESTAMPTZ | YES | | |
| is_mlc | BOOLEAN | NO | false | Medico-Legal Case flag |
| is_active | BOOLEAN | NO | true | |
| active_from | TIMESTAMPTZ | YES | | |
| active_until | TIMESTAMPTZ | YES | | |
| last_seen_in_source_at | TIMESTAMPTZ | YES | | Last time seen in source HIS |
| last_synced_at | TIMESTAMPTZ | NO | | Last sync timestamp |
| created_at | TIMESTAMPTZ | NO | now() | |
| updated_at | TIMESTAMPTZ | NO | now() | |

**Constraints:**
- CHECK: `care_setting` IN ('INPATIENT', 'OUTPATIENT', 'DAYCARE', 'EMERGENCY')
- UNIQUE: `(tenant_id, source_system, mrn, visit_number)`

**Indexes:**
- `bcp_active_patient(mrn)`
- `bcp_active_patient(uhid)`
- `bcp_active_patient(patient_name)`
- `bcp_active_patient(care_setting)`
- `bcp_active_patient(business_date)`
- `bcp_active_patient(is_active)`
- `bcp_active_patient(ward_name, bed_number)`
- `bcp_active_patient(tenant_id, source_system, mrn, visit_number)` — unique index

---

### bcp_patient_clinical_profile

Lean clinical continuity profile per patient. Not a full EMR — just enough for clinical handover.

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | NO | | |
| source_system | VARCHAR(100) | NO | | |
| patient_id | VARCHAR(100) | YES | | |
| mrn | VARCHAR(50) | NO | | |
| uhid | VARCHAR(50) | YES | | |
| encounter_id | VARCHAR(100) | YES | | |
| visit_number | VARCHAR(50) | YES | | |
| allergies | TEXT | YES | | |
| blood_group | VARCHAR(20) | YES | | |
| primary_diagnosis | TEXT | YES | | |
| high_risk_flags | TEXT | YES | | |
| latest_vitals | JSONB | YES | | |
| active_medications | JSONB | YES | | |
| pending_investigations | JSONB | YES | | |
| critical_results | TEXT | YES | | |
| handover_notes | TEXT | YES | | |
| intake_output_chart | JSONB | YES | | Hourly intake/output chart (n8n Step 9); read by the clinical-summary workflows |
| last_clinical_update_at | TIMESTAMPTZ | YES | | |
| last_synced_at | TIMESTAMPTZ | NO | | |
| created_at | TIMESTAMPTZ | NO | now() | |
| updated_at | TIMESTAMPTZ | NO | now() | |

**Indexes:**
- `bcp_patient_clinical_profile(mrn)`
- `bcp_patient_clinical_profile(encounter_id)`

---

### bcp_patient_pdf_document

Metadata for locally stored PDF documents. Binary content is on the filesystem, not in PostgreSQL.

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | NO | | |
| source_system | VARCHAR(100) | NO | | |
| patient_id | VARCHAR(100) | YES | | |
| mrn | VARCHAR(50) | NO | | |
| uhid | VARCHAR(50) | YES | | |
| encounter_id | VARCHAR(100) | YES | | |
| visit_number | VARCHAR(50) | YES | | |
| document_type | VARCHAR(100) | NO | | See enum below |
| document_name | VARCHAR(255) | YES | | |
| file_path | TEXT | NO | | Path on local filesystem |
| mime_type | VARCHAR(100) | NO | application/pdf | |
| document_datetime | TIMESTAMPTZ | YES | | |
| file_size | BIGINT | YES | | Bytes |
| checksum | VARCHAR(255) | YES | | SHA-256 for dedup |
| is_active | BOOLEAN | NO | true | |
| last_synced_at | TIMESTAMPTZ | NO | | |
| created_at | TIMESTAMPTZ | NO | now() | |

**Document types:** CLINICAL_SUMMARY, LAB_REPORT, RADIOLOGY_REPORT, MAR, NURSING_NOTE, DISCHARGE_SUMMARY, CONSENT, OTHER

**Indexes:**
- `bcp_patient_pdf_document(mrn)`
- `bcp_patient_pdf_document(document_type)`

---

### bcp_patient_investigation_result

Raw investigation results synced from the HIS by n8n Step 7, one row per result payload. Steps 10 and 11 read it by `mrn` to build the clinical summary. The API does not read or write this table.

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | NO | | |
| source_system | VARCHAR(100) | NO | | |
| patient_id | VARCHAR(100) | YES | | |
| mrn | VARCHAR(50) | NO | | |
| uhid | VARCHAR(50) | YES | | |
| encounter_id | VARCHAR(100) | YES | | |
| visit_number | VARCHAR(50) | YES | | |
| category | investigation_category_enum | NO | | LAB, RAD, OTHER |
| result_data | JSONB | NO | | HIS result payload, stored as received |
| last_synced_at | TIMESTAMPTZ | NO | | |
| created_at | TIMESTAMPTZ | NO | now() | |
| updated_at | TIMESTAMPTZ | NO | now() | |

**Indexes:**
- `bcp_patient_investigation_result(tenant_id, mrn)`
- `bcp_patient_investigation_result(encounter_id)`

---

### bcp_discharge_patient

Discharges pulled from the HIS by n8n Step 8. Step 8 then marks the matching `bcp_active_patient` row inactive. Column names follow the HIS payload, so they differ from `bcp_active_patient` (for example `encounter_number`, `unit`, `ward`). The API does not read or write this table.

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | YES | | Not yet set by Step 8 |
| patient_id | VARCHAR(100) | YES | | External patient ID |
| mrn | VARCHAR(50) | YES | | |
| patient_name | VARCHAR(255) | YES | | |
| mobile_number | VARCHAR(30) | YES | | |
| age | INTEGER | YES | | |
| gender | VARCHAR(20) | YES | | |
| birth_date | DATE | YES | | |
| admission_date | TIMESTAMPTZ | YES | | |
| admission_type | VARCHAR(50) | YES | | |
| visit_number | VARCHAR(50) | YES | | |
| visit_date | TIMESTAMPTZ | YES | | |
| consultant_id | VARCHAR(100) | YES | | External consultant ID |
| consultant_name | VARCHAR(255) | YES | | |
| unit | VARCHAR(100) | YES | | |
| ward | VARCHAR(100) | YES | | |
| discharge_date | TIMESTAMPTZ | YES | | |
| encounter_number | VARCHAR(100) | YES | | HIS encounter ID |
| created_at | TIMESTAMPTZ | NO | now() | |

**Indexes:**
- `bcp_discharge_patient(mrn)`
- `bcp_discharge_patient(encounter_number)`

---

### bcp_patient_clinical_summary

Synced, print-ready 24-hour clinical summary per patient. Dedicated demographic/encounter columns back the printed header; `clinical_summary` holds the rest (note summaries, vitals, labs, I/O, investigations, medications) as produced by the HIS sync pipeline.

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | NO | | |
| source_system | VARCHAR(100) | NO | | |
| patient_id | VARCHAR(100) | YES | | |
| mrn | VARCHAR(50) | NO | | |
| encounter_id | VARCHAR(100) | YES | | |
| visit_number | VARCHAR(50) | YES | | |
| patient_name | VARCHAR(255) | NO | | |
| date_of_birth | DATE | YES | | |
| age | VARCHAR(20) | YES | | |
| gender | VARCHAR(20) | YES | | |
| business_date | DATE | NO | | |
| unit_name | VARCHAR(100) | YES | | |
| ward_name | VARCHAR(100) | YES | | |
| bed_number | VARCHAR(50) | YES | | |
| consultant_name | VARCHAR(255) | YES | | |
| admission_datetime | TIMESTAMPTZ | YES | | |
| visit_start_datetime | TIMESTAMPTZ | YES | | |
| clinical_summary | JSONB | YES | | Note summaries, vitals, labs, I/O chart, investigations, medications |
| document_type | VARCHAR(100) | NO | | Reuses `document_type_enum` |
| document_name | VARCHAR(255) | YES | | |
| file_path | TEXT | NO | | |
| mime_type | VARCHAR(100) | NO | application/pdf | |
| document_datetime | TIMESTAMPTZ | YES | | |
| file_size | BIGINT | YES | | |
| checksum | VARCHAR(255) | YES | | |
| last_seen_in_source_at | TIMESTAMPTZ | YES | | |
| last_synced_at | TIMESTAMPTZ | NO | | |
| created_at | TIMESTAMPTZ | NO | now() | |
| updated_at | TIMESTAMPTZ | NO | now() | |

**Indexes:**
- `bcp_patient_clinical_summary(mrn)`
- `bcp_patient_clinical_summary(encounter_id)`
- `bcp_patient_clinical_summary(document_type)`
- `bcp_patient_clinical_summary(business_date)`

---

### bcp_sync_status

Tracks n8n sync health per component.

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | YES | | |
| source_system | VARCHAR(100) | YES | | |
| sync_component | VARCHAR(100) | NO | | See enum below |
| sync_status | VARCHAR(30) | NO | | See enum below |
| last_successful_sync_at | TIMESTAMPTZ | YES | | |
| last_attempt_at | TIMESTAMPTZ | YES | | |
| records_processed | BIGINT | NO | 0 | |
| records_failed | BIGINT | NO | 0 | |
| sync_cursor | VARCHAR(255) | YES | | Bookmark for incremental sync |
| error_message | TEXT | YES | | |
| created_at | TIMESTAMPTZ | NO | now() | |
| updated_at | TIMESTAMPTZ | NO | now() | |

**sync_component values:** ACTIVE_PATIENT, CLINICAL_PROFILE, PDF_DOCUMENT

**sync_status values:** SUCCESS, FAILED, PARTIAL, RUNNING

**Indexes:**
- `bcp_sync_status(sync_component)`

---

### bcp_audit_log

Immutable audit trail for all user activity.

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | NO | | |
| source_system | VARCHAR(100) | YES | | |
| event_type | VARCHAR(100) | NO | | See enum below |
| patient_id | VARCHAR(100) | YES | | |
| mrn | VARCHAR(50) | YES | | |
| encounter_id | VARCHAR(100) | YES | | |
| username | VARCHAR(255) | YES | | |
| user_role | VARCHAR(100) | YES | | |
| device_id | VARCHAR(255) | YES | | |
| ip_address | VARCHAR(100) | YES | | |
| event_timestamp | TIMESTAMPTZ | NO | now() | |
| additional_data | JSONB | YES | | |

**event_type values:** LOGIN_SUCCESS, LOGIN_FAILED, PATIENT_SEARCHED, PATIENT_VIEWED, PDF_VIEWED, LOGOUT

**Indexes:**
- `bcp_audit_log(event_type)`
- `bcp_audit_log(event_timestamp)`

---

### bcp_user

Local login users for the BCP application.

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | NO | | |
| username | VARCHAR(100) | NO | | |
| password_hash | TEXT | NO | | bcrypt hash |
| full_name | VARCHAR(255) | YES | | |
| email | VARCHAR(255) | YES | | |
| mobile_number | VARCHAR(30) | YES | | |
| is_active | BOOLEAN | NO | true | |
| last_login_at | TIMESTAMPTZ | YES | | |
| created_at | TIMESTAMPTZ | NO | now() | |
| updated_at | TIMESTAMPTZ | NO | now() | |

**Constraints:**
- UNIQUE: `(tenant_id, username)`

**Indexes:**
- `bcp_user(tenant_id, username)` — unique index

---

### bcp_role

Role master table.

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | NO | | |
| role_code | VARCHAR(50) | NO | | DOCTOR, NURSE, ADMIN |
| role_name | VARCHAR(100) | NO | | |
| is_active | BOOLEAN | NO | true | |
| created_at | TIMESTAMPTZ | NO | now() | |
| updated_at | TIMESTAMPTZ | NO | now() | |

**Constraints:**
- UNIQUE: `(tenant_id, role_code)`

**Indexes:**
- `bcp_role(tenant_id, role_code)` — unique index

**Seed data:** DOCTOR, NURSE, ADMIN

---

### bcp_user_role

User-role mapping (many-to-many).

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | NO | | |
| user_id | BIGINT | NO | | FK → bcp_user(id) |
| role_id | BIGINT | NO | | FK → bcp_role(id) |
| created_at | TIMESTAMPTZ | NO | now() | |

**Constraints:**
- FK: `user_id` REFERENCES `bcp_user(id)`
- FK: `role_id` REFERENCES `bcp_role(id)`
- UNIQUE: `(tenant_id, user_id, role_id)`

---

### bcp_clinical_note

Append-only clinical notes. BCP notes are written by the API. Notes from the HIS are written by n8n Step 5 and have `source` and `recorded_at` set.

| Column | Type | Nullable | Default | Notes |
|--------|------|----------|---------|-------|
| id | BIGSERIAL | NO | auto | PK |
| tenant_id | VARCHAR(100) | NO | | |
| mrn | VARCHAR(50) | NO | | |
| encounter_id | VARCHAR(100) | YES | | |
| visit_number | VARCHAR(50) | YES | | |
| note_type | bcp_note_type_enum | NO | | ORDER, MEDICATION, INVESTIGATION, PROGRESS, ASSESSMENT, NURSING, HANDOVER, INCIDENT, COMMUNICATION, OTHER |
| content | TEXT | NO | | Free text |
| author_username | VARCHAR(100) | NO | | |
| author_full_name | VARCHAR(255) | YES | | |
| author_role | VARCHAR(50) | NO | | |
| source | VARCHAR(50) | YES | | Set for HIS-synced notes (e.g. `ATHMA`); NULL for BCP notes |
| recorded_at | TIMESTAMPTZ | YES | | When the note was written in the HIS; NULL for BCP notes |
| created_at | TIMESTAMPTZ | NO | now() | |

**Indexes:**
- `bcp_clinical_note(tenant_id, mrn)`
- `bcp_clinical_note(tenant_id, mrn, note_type)`
- `bcp_clinical_note(created_at)`

## Entity Relationships

```
bcp_user ──1:N──▶ bcp_user_role ◀──N:1── bcp_role

bcp_active_patient ──(mrn)──▶ bcp_patient_clinical_profile
bcp_active_patient ──(mrn)──▶ bcp_patient_pdf_document
bcp_active_patient ──(mrn)──▶ bcp_patient_clinical_summary
bcp_active_patient ──(mrn)──▶ bcp_patient_investigation_result
bcp_active_patient ──(mrn)──▶ bcp_clinical_note
bcp_active_patient ──(encounter_id = encounter_number)──▶ bcp_discharge_patient
```

Clinical tables are joined by `mrn` (not FK) because they are independently synced by different n8n workflows.
