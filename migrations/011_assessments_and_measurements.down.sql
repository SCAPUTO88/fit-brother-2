-- migrations/011_assessments_and_measurements.down.sql
-- Reverte tabelas da Fase 7 preservando biometric_data legado.

DROP TABLE IF EXISTS weight_entries;
DROP TABLE IF EXISTS body_measurements;
DROP TABLE IF EXISTS physical_assessments;
