-- migrations/010_execution_and_feedback.down.sql
-- Reverte apenas as tabelas da Fase 6, preservando workout_assignments e legado.

DROP TABLE IF EXISTS workout_feedback;
DROP TABLE IF EXISTS set_logs;
DROP TABLE IF EXISTS executed_workout_sessions;
