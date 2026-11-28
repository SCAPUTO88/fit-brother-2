-- migrations/010_execution_and_feedback.up.sql
-- Fase 6: Experiência do Aluno (BL-15)
-- Registro idempotente de execuções de treino, séries/cargas/reps e feedback pós-treino.

CREATE TABLE IF NOT EXISTS executed_workout_sessions (
    id                      UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    assignment_id           UUID         NOT NULL REFERENCES workout_assignments(id) ON DELETE CASCADE,
    student_id              UUID         NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    client_idempotency_key  VARCHAR(128) NOT NULL UNIQUE,
    session_id              UUID,
    session_title           VARCHAR(255) NOT NULL DEFAULT '',
    day_index               INT          NOT NULL CHECK (day_index >= 0 AND day_index <= 6),
    started_at              TIMESTAMPTZ  NOT NULL,
    finished_at             TIMESTAMPTZ  NOT NULL,
    rpe                     SMALLINT     CHECK (rpe IS NULL OR (rpe >= 1 AND rpe <= 10)),
    notes                   TEXT         NOT NULL DEFAULT '',
    created_at              TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_executed_sessions_student_finished
    ON executed_workout_sessions (student_id, finished_at DESC);

CREATE INDEX IF NOT EXISTS idx_executed_sessions_assignment
    ON executed_workout_sessions (assignment_id, finished_at DESC);

CREATE TABLE IF NOT EXISTS set_logs (
    id                   UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    executed_session_id  UUID         NOT NULL REFERENCES executed_workout_sessions(id) ON DELETE CASCADE,
    exercise_id          UUID,
    catalog_exercise_id  UUID         REFERENCES exercise_catalog(id) ON DELETE SET NULL,
    exercise_name        VARCHAR(255) NOT NULL DEFAULT '',
    set_number           SMALLINT     NOT NULL CHECK (set_number >= 1),
    reps_done            SMALLINT     NOT NULL DEFAULT 0 CHECK (reps_done >= 0),
    load_kg              NUMERIC(7,2) NOT NULL DEFAULT 0 CHECK (load_kg >= 0),
    completed            BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at           TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_set_logs_session
    ON set_logs (executed_session_id, exercise_id, set_number ASC);

CREATE TABLE IF NOT EXISTS workout_feedback (
    id                   UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    executed_session_id  UUID        NOT NULL UNIQUE REFERENCES executed_workout_sessions(id) ON DELETE CASCADE,
    student_id           UUID        NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    difficulty_rating    SMALLINT    NOT NULL CHECK (difficulty_rating >= 1 AND difficulty_rating <= 5),
    comment              TEXT        NOT NULL DEFAULT '',
    created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_workout_feedback_student
    ON workout_feedback (student_id, created_at DESC);
