#!/usr/bin/env bash
set -euo pipefail

# Fit Brother 2.0 — Backup lógico criptografado (pg_dump custom + OpenSSL AES-256-CBC/PBKDF2)
# Uso:
#   DATABASE_URL="postgres://..." BACKUP_PASSPHRASE="..." ./scripts/backup_db.sh

if ! command -v pg_dump >/dev/null 2>&1; then
  echo "ERRO: pg_dump não encontrado no PATH." >&2
  exit 1
fi

if [ -z "${DATABASE_URL:-}" ]; then
  echo "ERRO: DATABASE_URL é obrigatória para gerar backup." >&2
  exit 1
fi

BACKUP_DIR="${BACKUP_DIR:-./tmp/backups}"
mkdir -p "$BACKUP_DIR"

TIMESTAMP="$(date -u +%Y%m%d_%H%M%S)"
DUMP_FILE="${BACKUP_DIR}/fitbrother_backup_${TIMESTAMP}.dump"
START_TS="$(date +%s)"

echo "Iniciando pg_dump lógico (formato custom)..."
pg_dump \
  --format=custom \
  --no-owner \
  --no-privileges \
  --dbname="$DATABASE_URL" \
  --file="$DUMP_FILE"

ARTIFACT_PATH="$DUMP_FILE"

if [ -n "${BACKUP_PASSPHRASE:-}" ]; then
  if ! command -v openssl >/dev/null 2>&1; then
    echo "ERRO: openssl não encontrado para cifrar o backup." >&2
    rm -f "$DUMP_FILE"
    exit 1
  fi
  ENC_FILE="${DUMP_FILE}.enc"
  openssl enc -aes-256-cbc -pbkdf2 -iter 100000 -salt \
    -in "$DUMP_FILE" \
    -out "$ENC_FILE" \
    -pass env:BACKUP_PASSPHRASE
  rm -f "$DUMP_FILE"
  ARTIFACT_PATH="$ENC_FILE"
else
  echo "AVISO: BACKUP_PASSPHRASE não definida; dump gerado sem camada extra de criptografia." >&2
fi

if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "$ARTIFACT_PATH" > "${ARTIFACT_PATH}.sha256"
elif command -v shasum >/dev/null 2>&1; then
  shasum -a 256 "$ARTIFACT_PATH" > "${ARTIFACT_PATH}.sha256"
fi

END_TS="$(date +%s)"
ELAPSED="$((END_TS - START_TS))"
SIZE_BYTES="$(wc -c < "$ARTIFACT_PATH" | tr -d ' ')"

echo "✅ Backup concluído com sucesso."
echo "BACKUP_FILE=${ARTIFACT_PATH}"
echo "BACKUP_SIZE_BYTES=${SIZE_BYTES}"
echo "BACKUP_DURATION_SECONDS=${ELAPSED}"
