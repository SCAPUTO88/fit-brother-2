//go:build integration

package integration_test

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	_ "github.com/jackc/pgx/v5/stdlib"
	"github.com/jmoiron/sqlx"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	apphttp "github.com/SCAPUTO88/fit-brother/internal/adapters/http"
	"github.com/SCAPUTO88/fit-brother/internal/adapters/http/middleware"
	"github.com/SCAPUTO88/fit-brother/internal/infrastructure/config"
	"github.com/SCAPUTO88/fit-brother/internal/infrastructure/crypto"
)

func TestIntegrationSetup(t *testing.T) {
	// Esse teste serve apenas para sinalizar a inicialização correta
	// dos containers de PostgreSQL na CI/CD do GitHub Actions.
	t.Log("Ambiente de Integração Configurado e Operacional")
}

func TestHealthObservabilityAndStagingHardeningIntegration(t *testing.T) {
	dbURL := os.Getenv("DATABASE_URL")
	if dbURL == "" {
		t.Skip("DATABASE_URL não configurada; pulando teste de integração PostgreSQL")
	}
	if !strings.Contains(dbURL, "test") {
		t.Skip("DATABASE_URL não aponta para banco de teste; abortando por segurança")
	}

	db, err := sqlx.Open("pgx", dbURL)
	require.NoError(t, err)
	defer db.Close()

	pingCtx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	require.NoError(t, db.PingContext(pingCtx))

	applyMigrations(t, db)

	privPEM, pubPEM := generateTestRSAKeys(t)
	pepper := "integration-test-pepper-32-chars!!"
	aesKey := base64.StdEncoding.EncodeToString([]byte("12345678901234567890123456789012"))
	hmacSecret := base64.StdEncoding.EncodeToString([]byte("integration-hmac-secret-32-bytes"))

	cfg := &config.Config{
		App: config.AppConfig{
			Env:         "staging",
			Port:        "8080",
			BaseURL:     "https://api-staging.fitbrother.local",
			FrontendURL: "https://app-staging.fitbrother.local",
		},
		Crypto: config.CryptoConfig{
			AESKey:         aesKey,
			CPFHMACSecret:  hmacSecret,
			PasswordPepper: pepper,
		},
		JWT: config.JWTConfig{
			PrivateKeyPEM:   privPEM,
			PublicKeyPEM:    pubPEM,
			AccessTokenTTL:  15 * time.Minute,
			RefreshTokenTTL: 24 * time.Hour,
		},
		Storage: config.StorageConfig{
			Driver:       config.StorageDriverDisabled,
			SignedURLTTL: 5 * time.Minute,
		},
		CORS: config.CORSConfig{
			AllowedOrigins: "https://app-staging.fitbrother.local",
		},
		RateLimit: config.RateLimitConfig{
			AuthMaxRequests: 50,
			AuthWindow:      time.Minute,
		},
	}

	router, err := apphttp.SetupRouterWithDeps(cfg, db, apphttp.RouterDeps{})
	require.NoError(t, err)

	passSvc, err := crypto.NewPasswordService(pepper)
	require.NoError(t, err)

	trainerEmail := "trainer-obs@staging.test"
	trainerPass := "TrainerObs#2026"
	seedTrainerUser(t, db, passSvc, trainerEmail, "Trainer Observability", trainerPass)

	// 1. Liveness & Readiness com banco saudável + Headers de Segurança + X-Request-Id
	wLive := doJSONRequest(t, router, http.MethodGet, "/v1/health/live", "", nil)
	require.Equal(t, http.StatusOK, wLive.Code)
	assert.NotEmpty(t, wLive.Header().Get(middleware.RequestIDHeader))
	assert.Equal(t, "max-age=31536000; includeSubDomains", wLive.Header().Get("Strict-Transport-Security"))
	assert.Equal(t, "camera=(), microphone=(), geolocation=()", wLive.Header().Get("Permissions-Policy"))

	reqHealth := httptest.NewRequest(http.MethodGet, "/v1/health", nil)
	reqHealth.Header.Set(middleware.RequestIDHeader, "smoke-health-01")
	wHealth := httptest.NewRecorder()
	router.ServeHTTP(wHealth, reqHealth)
	require.Equal(t, http.StatusOK, wHealth.Code)
	assert.Equal(t, "smoke-health-01", wHealth.Header().Get(middleware.RequestIDHeader))

	var healthBody map[string]any
	require.NoError(t, json.Unmarshal(wHealth.Body.Bytes(), &healthBody))
	assert.Equal(t, "ok", healthBody["status"])
	assert.Equal(t, "up", healthBody["database"])
	assert.Equal(t, "staging", healthBody["env"])

	// 2. Staging cookie Secure=true + Cache-Control: no-store no login web
	reqLogin := httptest.NewRequest(http.MethodPost, "/v1/auth/login", strings.NewReader(`{"email":"`+trainerEmail+`","password":"`+trainerPass+`"}`))
	reqLogin.Header.Set("Content-Type", "application/json")
	reqLogin.Header.Set(middleware.SessionModeHeaderName, "cookie")
	wLogin := httptest.NewRecorder()
	router.ServeHTTP(wLogin, reqLogin)
	require.Equal(t, http.StatusOK, wLogin.Code)
	assert.Equal(t, "no-store", wLogin.Header().Get("Cache-Control"))
	loginRes := wLogin.Result()
	defer loginRes.Body.Close()
	accessCookie := findCookie(loginRes.Cookies(), middleware.AccessCookieName)
	require.NotNil(t, accessCookie)
	assert.True(t, accessCookie.Secure, "Staging HTTPS deve emitir cookies Secure=true")
	assert.True(t, accessCookie.HttpOnly)

	// 3. /v1/admin/metrics protegido: anônimo 401, aluno 403, trainer 200
	wAnonMetrics := doJSONRequest(t, router, http.MethodGet, "/v1/admin/metrics", "", nil)
	assert.Equal(t, http.StatusUnauthorized, wAnonMetrics.Code)

	trainerToken, _ := loginAndGetTokens(t, router, trainerEmail, trainerPass)
	// Cria aluno para testar 403 em /v1/admin/metrics
	wCreateStu := doJSONRequest(t, router, http.MethodPost, "/v1/students", trainerToken, map[string]any{
		"email":     "student-obs@staging.test",
		"full_name": "Aluno Observability",
		"password":  "StudentObs#2026",
	})
	require.Equal(t, http.StatusCreated, wCreateStu.Code, wCreateStu.Body.String())
	studentToken, _ := loginAndGetTokens(t, router, "student-obs@staging.test", "StudentObs#2026")

	wStuMetrics := doJSONRequest(t, router, http.MethodGet, "/v1/admin/metrics", studentToken, nil)
	assert.Equal(t, http.StatusForbidden, wStuMetrics.Code)

	wTrainerMetrics := doJSONRequest(t, router, http.MethodGet, "/v1/admin/metrics", trainerToken, nil)
	require.Equal(t, http.StatusOK, wTrainerMetrics.Code)
	assert.Equal(t, "no-store", wTrainerMetrics.Header().Get("Cache-Control"))

	var snap middleware.MetricsSnapshot
	require.NoError(t, json.Unmarshal(wTrainerMetrics.Body.Bytes(), &snap))
	assert.Equal(t, "fit-brother-api", snap.Service)
	assert.Equal(t, "staging", snap.Env)
	assert.Equal(t, "up", snap.Database)
	assert.GreaterOrEqual(t, snap.RequestsTotal, int64(5))
	assert.GreaterOrEqual(t, snap.Routes["GET /v1/health"], int64(1))

	// 4. Readiness 503 quando DB está indisponível sem vazar string de conexão
	downDB, err := sqlx.Open("pgx", dbURL)
	require.NoError(t, err)
	require.NoError(t, downDB.Close())

	downRouter, err := apphttp.SetupRouterWithDeps(cfg, downDB, apphttp.RouterDeps{})
	require.NoError(t, err)

	wDegraded := doJSONRequest(t, downRouter, http.MethodGet, "/v1/health", "", nil)
	require.Equal(t, http.StatusServiceUnavailable, wDegraded.Code)
	assert.NotContains(t, wDegraded.Body.String(), "postgres://")
	assert.NotContains(t, wDegraded.Body.String(), "secret")

	var degradedBody map[string]any
	require.NoError(t, json.Unmarshal(wDegraded.Body.Bytes(), &degradedBody))
	assert.Equal(t, "degraded", degradedBody["status"])
	assert.Equal(t, "down", degradedBody["database"])
}
