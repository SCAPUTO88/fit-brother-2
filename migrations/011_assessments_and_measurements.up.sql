-- migrations/011_assessments_and_measurements.up.sql
-- Fase 7: Avaliações Físicas, Medidas Corporais e Histórico de Peso (BL-16 / RF-08 / RF-09)

CREATE TABLE IF NOT EXISTS physical_assessments (
    id               UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    organization_id  UUID        NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    student_id       UUID        NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    assessor_user_id UUID        NOT NULL REFERENCES users(id),
    assessed_on      DATE        NOT NULL DEFAULT CURRENT_DATE,
    method           VARCHAR(64) NOT NULL DEFAULT 'GENERAL',
    weight_kg        NUMERIC(6,2) CHECK (weight_kg IS NULL OR (weight_kg > 0 AND weight_kg <= 500)),
    height_cm        NUMERIC(6,2) CHECK (height_cm IS NULL OR (height_cm > 0 AND height_cm <= 300)),
    bmi              NUMERIC(5,2),
    body_fat_pct     NUMERIC(5,2) CHECK (body_fat_pct IS NULL OR (body_fat_pct >= 0 AND body_fat_pct <= 100)),
    lean_mass_kg     NUMERIC(6,2) CHECK (lean_mass_kg IS NULL OR (lean_mass_kg > 0 AND lean_mass_kg <= 500)),
    notes_encrypted  TEXT,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_physical_assessments_student_date
    ON physical_assessments (student_id, assessed_on DESC, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_physical_assessments_org_date
    ON physical_assessments (organization_id, assessed_on DESC);

CREATE TABLE IF NOT EXISTS body_measurements (
    id             UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    assessment_id  UUID        NOT NULL REFERENCES physical_assessments(id) ON DELETE CASCADE,
    site           VARCHAR(64) NOT NULL,
    value_cm       NUMERIC(6,2) NOT NULL CHECK (value_cm > 0 AND value_cm <= 400),
    UNIQUE (assessment_id, site)
);

CREATE INDEX IF NOT EXISTS idx_body_measurements_assessment
    ON body_measurements (assessment_id);

CREATE TABLE IF NOT EXISTS weight_entries (
    id                  UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    organization_id     UUID         NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    student_id          UUID         NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    recorded_by_user_id UUID         NOT NULL REFERENCES users(id),
    assessment_id       UUID         REFERENCES physical_assessments(id) ON DELETE CASCADE,
    weight_kg           NUMERIC(6,2) NOT NULL CHECK (weight_kg > 0 AND weight_kg <= 500),
    recorded_at         TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_weight_entries_student_recorded
    ON weight_entries (student_id, recorded_at DESC);

CREATE INDEX IF NOT EXISTS idx_weight_entries_assessment
    ON weight_entries (assessment_id);

-- Backfill idempotente de eventuais registros legados de biometric_data
INSERT INTO physical_assessments (
    id,
    organization_id,
    student_id,
    assessor_user_id,
    assessed_on,
    method,
    weight_kg,
    height_cm,
    bmi,
    body_fat_pct,
    lean_mass_kg,
    notes_encrypted,
    created_at,
    updated_at
)
SELECT
    b.id,
    COALESCE(
        (
            SELECT r.organization_id
            FROM trainer_student_relationships r
            WHERE r.student_id = b.student_id
            ORDER BY CASE WHEN r.status = 'ACTIVE' THEN 0 ELSE 1 END, r.started_at DESC
            LIMIT 1
        ),
        (
            SELECT m.organization_id
            FROM memberships m
            WHERE m.user_id = b.recorded_by AND m.status = 'ACTIVE'
            ORDER BY m.created_at ASC
            LIMIT 1
        ),
        (
            SELECT o.id
            FROM organizations o
            ORDER BY o.created_at ASC
            LIMIT 1
        )
    ) AS organization_id,
    b.student_id,
    b.recorded_by,
    (b.recorded_at AT TIME ZONE 'UTC')::date,
    'LEGACY_BIOMETRIC',
    NULLIF(b.weight_kg, 0),
    NULLIF(b.height_cm, 0),
    b.bmi,
    b.body_fat_percentage,
    CASE
        WHEN b.muscle_mass_kg IS NOT NULL AND b.muscle_mass_kg > 0 THEN b.muscle_mass_kg
        ELSE NULL
    END,
    b.notes_encrypted,
    b.recorded_at,
    b.recorded_at
FROM biometric_data b
WHERE EXISTS (SELECT 1 FROM organizations)
ON CONFLICT (id) DO NOTHING;

INSERT INTO weight_entries (
    organization_id,
    student_id,
    recorded_by_user_id,
    assessment_id,
    weight_kg,
    recorded_at
)
SELECT
    pa.organization_id,
    pa.student_id,
    pa.assessor_user_id,
    pa.id,
    pa.weight_kg,
    pa.created_at
FROM physical_assessments pa
WHERE pa.weight_kg IS NOT NULL
  AND pa.method = 'LEGACY_BIOMETRIC'
  AND NOT EXISTS (
      SELECT 1 FROM weight_entries we WHERE we.assessment_id = pa.id
  );
