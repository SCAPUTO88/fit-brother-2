#!/usr/bin/env bash
set -euo pipefail

if [ $# -ge 1 ]; then
  BASE_URL="$1"
elif [ -n "${API_BASE_URL:-}" ]; then
  BASE_URL="${API_BASE_URL}"
else
  echo "Uso: API_BASE_URL=https://api.exemplo.com $0" >&2
  exit 1
fi

BASE_URL="${BASE_URL%/}"
case "$BASE_URL" in
  */v1) V1_BASE="${BASE_URL}" ;;
  *) V1_BASE="${BASE_URL}/v1" ;;
esac

REQUIRE_HSTS="${REQUIRE_HSTS:-true}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "🔎 Executando smoke & security header check em: ${V1_BASE}"

# 1. Liveness probe
LIVE_CODE="$(curl -sS -o "$TMP_DIR/live.json" -w "%{http_code}" "${V1_BASE}/health/live")"
if [ "$LIVE_CODE" != "200" ]; then
  echo "❌ /v1/health/live retornou HTTP ${LIVE_CODE}" >&2
  exit 1
fi
grep -q '"status":"ok"' "$TMP_DIR/live.json"
echo "✅ Liveness OK (200)"

# 2. Readiness probe + Headers de segurança
HEALTH_CODE="$(curl -sS -D "$TMP_DIR/health.headers" -o "$TMP_DIR/health.json" -w "%{http_code}" -H "X-Request-Id: smoke-check-10" "${V1_BASE}/health")"
if [ "$HEALTH_CODE" != "200" ]; then
  echo "❌ /v1/health retornou HTTP ${HEALTH_CODE}" >&2
  exit 1
fi
grep -q '"database":"up"' "$TMP_DIR/health.json"

check_header() {
  local name="$1"
  if ! grep -qi "^${name}:" "$TMP_DIR/health.headers"; then
    echo "❌ Header de segurança ausente: ${name}" >&2
    exit 1
  fi
}

check_header "X-Content-Type-Options"
check_header "X-Frame-Options"
check_header "Referrer-Policy"
check_header "Permissions-Policy"
check_header "Content-Security-Policy"
check_header "X-Request-Id"

if [ "${REQUIRE_HSTS}" = "true" ]; then
  check_header "Strict-Transport-Security"
fi
echo "✅ Readiness & Security Headers OK (200)"

# 3. Rota administrativa protegida (deve retornar 401 e Cache-Control: no-store)
METRICS_CODE="$(curl -sS -D "$TMP_DIR/metrics.headers" -o "$TMP_DIR/metrics.json" -w "%{http_code}" "${V1_BASE}/admin/metrics")"
if [ "$METRICS_CODE" != "401" ]; then
  echo "❌ /v1/admin/metrics anônimo retornou HTTP ${METRICS_CODE} (esperado 401)" >&2
  exit 1
fi
if ! grep -qi "^Cache-Control:.*no-store" "$TMP_DIR/metrics.headers"; then
  echo "❌ /v1/admin/metrics sem Cache-Control: no-store" >&2
  exit 1
fi
echo "✅ Proteção RBAC/Auth em /v1/admin/metrics OK (401 + no-store)"

# 4. Bloqueio de CORS para origem não autorizada
curl -sS -D "$TMP_DIR/cors.headers" -o /dev/null -X OPTIONS \
  -H "Origin: https://evil.invalid" \
  -H "Access-Control-Request-Method: GET" \
  "${V1_BASE}/health" || true
if grep -qi "^Access-Control-Allow-Origin:.*evil\.invalid\|^Access-Control-Allow-Origin:.*\*" "$TMP_DIR/cors.headers"; then
  echo "❌ CORS aceitou origem maliciosa ou wildcard '*'" >&2
  exit 1
fi
echo "✅ Política CORS restritiva OK"

echo "✅ Smoke test de homologação/produção aprovado."
