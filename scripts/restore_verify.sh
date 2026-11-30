#!/usr/bin/env bash
set -euo pipefail

# Fit Brother 2.0 — Verificação automatizada de restauração e integridade referencial
# Uso:
#   TARGET_DATABASE_URL="postgres://..." BACKUP_PASSPHRASE="..." ./scripts/restore_verify.sh <arquivo.dump|arquivo.dump.enc>

for bin in pg_restore psql; do
  if ! command -v "$bin" >/dev/null 2>&1; then
    echo "ERRO: $bin não encontrado no PATH." >&2
    exit 1
  fi
done

BACKUP_FILE="${1:-${BACKUP_FILE:-}}"
if [ -z "$BACKUP_FILE" ] || [ ! -f "$BACKUP_FILE" ]; then
  echo "ERRO: informe o caminho de um arquivo de backup existente." >&2
  exit 1
fi

TARGET_DATABASE_URL="${TARGET_DATABASE_URL:-${DATABASE_URL:-}}"
if [ -z "$TARGET_DATABASE_URL" ]; then
  echo "ERRO: TARGET_DATABASE_URL (ou DATABASE_URL) é obrigatória." >&2
  exit 1
fi

lower_target="$(printf '%s' "$TARGET_DATABASE_URL" | tr '[:upper:]' '[:lower:]')"
case "$lower_target" in
  *supabase.co*|*supabase.com*|*rds.amazonaws.com*|*render.com*)
    echo "BLOQUEADO: restore_verify.sh executa --clean e deve rodar apenas em instância descartável/isolada." >&2
    exit 1
    ;;
esac

MIN_CATALOG="${MIN_CATALOG:-1}"
MIN_USERS="${MIN_USERS:-0}"
MIN_WORKOUT_ASSIGNMENTS="${MIN_WORKOUT_ASSIGNMENTS:-0}"
MIN_ASSESSMENTS="${MIN_ASSESSMENTS:-0}"

TMP_DUMP=""
cleanup() {
  if [ -n "$TMP_DUMP" ] && [ -f "$TMP_DUMP" ]; then
    rm -f "$TMP_DUMP"
  fi
}
trap cleanup EXIT

START_TS="$(date +%s)"
RESTORE_INPUT="$BACKUP_FILE"

if [ -f "${BACKUP_FILE}.sha256" ]; then
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum -c "${BACKUP_FILE}.sha256"
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 -c "${BACKUP_FILE}.sha256"
  fi
fi

if [[ "$BACKUP_FILE" == *.enc ]]; then
  if [ -z "${BACKUP_PASSPHRASE:-}" ]; then
    echo "ERRO: BACKUP_PASSPHRASE é obrigatória para descriptografar $BACKUP_FILE." >&2
    exit 1
  fi
  if ! command -v openssl >/dev/null 2>&1; then
    echo "ERRO: openssl não encontrado para descriptografar backup." >&2
    exit 1
  fi
  TMP_DUMP="$(mktemp /tmp/fitbrother_restore_XXXXXX.dump)"
  openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 \
    -in "$BACKUP_FILE" \
    -out "$TMP_DUMP" \
    -pass env:BACKUP_PASSPHRASE
  RESTORE_INPUT="$TMP_DUMP"
fi

echo "Validando índice do arquivo dump..."
pg_restore --list "$RESTORE_INPUT" >/dev/null

echo "Executando pg_restore em banco de verificação..."
pg_restore \
  --clean \
  --if-exists \
  --no-owner \
  --no-privileges \
  --single-transaction \
  --dbname="$TARGET_DATABASE_URL" \
  "$RESTORE_INPUT"

echo "Executando verificação de schema e integridade referencial..."
DIRTY_STATE="$(psql "$TARGET_DATABASE_URL" -Atq -v ON_ERROR_STOP=1 -c "SELECT dirty FROM schema_migrations LIMIT 1;")"
SCHEMA_VERSION="$(psql "$TARGET_DATABASE_URL" -Atq -v ON_ERROR_STOP=1 -c "SELECT version FROM schema_migrations LIMIT 1;")"

if [ "$DIRTY_STATE" != "f" ]; then
  echo "ERRO: schema_migrations.dirty=$DIRTY_STATE após restauração." >&2
  exit 1
fi

COUNTS_ROW="$(psql "$TARGET_DATABASE_URL" -Atq -v ON_ERROR_STOP=1 -F '|' -c "
SELECT
  (SELECT COUNT(*) FROM users),
  (SELECT COUNT(*) FROM students),
  (SELECT COUNT(*) FROM exercise_catalog),
  (SELECT COUNT(*) FROM workout_assignments),
  (SELECT COUNT(*) FROM executed_workout_sessions),
  (SELECT COUNT(*) FROM set_logs),
  (SELECT COUNT(*) FROM physical_assessments),
  (SELECT COUNT(*) FROM audit_events);
")"

IFS='|' read -r USERS_CNT STUDENTS_CNT CATALOG_CNT ASSIGNMENTS_CNT EXECUTIONS_CNT SETS_CNT ASSESSMENTS_CNT AUDIT_CNT <<< "$COUNTS_ROW"

echo "Contagens restauradas -> schema_version=${SCHEMA_VERSION}, users=${USERS_CNT}, students=${STUDENTS_CNT}, exercise_catalog=${CATALOG_CNT}, workout_assignments=${ASSIGNMENTS_CNT}, executed_workout_sessions=${EXECUTIONS_CNT}, set_logs=${SETS_CNT}, physical_assessments=${ASSESSMENTS_CNT}, audit_events=${AUDIT_CNT}"

if [ "$CATALOG_CNT" -lt "$MIN_CATALOG" ]; then
  echo "ERRO: exercise_catalog (${CATALOG_CNT}) abaixo do mínimo esperado (${MIN_CATALOG})." >&2
  exit 1
fi
if [ "$USERS_CNT" -lt "$MIN_USERS" ]; then
  echo "ERRO: users (${USERS_CNT}) abaixo do mínimo esperado (${MIN_USERS})." >&2
  exit 1
fi
if [ "$ASSIGNMENTS_CNT" -lt "$MIN_WORKOUT_ASSIGNMENTS" ]; then
  echo "ERRO: workout_assignments (${ASSIGNMENTS_CNT}) abaixo do mínimo esperado (${MIN_WORKOUT_ASSIGNMENTS})." >&2
  exit 1
fi
if [ "$ASSESSMENTS_CNT" -lt "$MIN_ASSESSMENTS" ]; then
  echo "ERRO: physical_assessments (${ASSESSMENTS_CNT}) abaixo do mínimo esperado (${MIN_ASSESSMENTS})." >&2
  exit 1
fi

END_TS="$(date +%s)"
RTO_SECONDS="$((END_TS - START_TS))"

echo "✅ Restauração e integridade verificadas com sucesso."
echo "RTO_SECONDS=${RTO_SECONDS}"
