//go:build integration

package integration_test

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/rsa"
	"crypto/x509"
	"encoding/base32"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"
	_ "github.com/jackc/pgx/v5/stdlib"
	"github.com/jmoiron/sqlx"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	apphttp "github.com/SCAPUTO88/fit-brother/internal/adapters/http"
	"github.com/SCAPUTO88/fit-brother/internal/adapters/http/middleware"
	"github.com/SCAPUTO88/fit-brother/internal/adapters/repository/postgres"
	appCatalog "github.com/SCAPUTO88/fit-brother/internal/application/catalog"
	domainMailer "github.com/SCAPUTO88/fit-brother/internal/domain/mailer"
	domainStorage "github.com/SCAPUTO88/fit-brother/internal/domain/storage"
	"github.com/SCAPUTO88/fit-brother/internal/infrastructure/config"
	"github.com/SCAPUTO88/fit-brother/internal/infrastructure/crypto"
	"github.com/SCAPUTO88/fit-brother/internal/infrastructure/totp"
)

type integrationMailer struct {
	mu           sync.Mutex
	inviteTokens []string
	resetTokens  []string
}

func (m *integrationMailer) SendInvitation(_ context.Context, msg domainMailer.InvitationEmail) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.inviteTokens = append(m.inviteTokens, msg.RawToken)
	return nil
}

func (m *integrationMailer) SendPasswordReset(_ context.Context, msg domainMailer.PasswordResetEmail) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.resetTokens = append(m.resetTokens, msg.RawToken)
	return nil
}

type integrationVideoStorage struct {
	mu      sync.Mutex
	objects map[string]domainStorage.ObjectMetadata
}

func newIntegrationVideoStorage() *integrationVideoStorage {
	return &integrationVideoStorage{
		objects: make(map[string]domainStorage.ObjectMetadata),
	}
}

func (s *integrationVideoStorage) GeneratePresignedUploadURL(_ context.Context, key, _ string, _ time.Duration) (string, error) {
	return "https://r2.test.local/upload/" + key, nil
}

func (s *integrationVideoStorage) HeadObject(_ context.Context, key string) (*domainStorage.ObjectMetadata, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	meta, ok := s.objects[key]
	if !ok {
		return nil, domainStorage.ErrObjectNotFound
	}
	return &meta, nil
}

func (s *integrationVideoStorage) GenerateSignedURL(_ context.Context, key string, _ time.Duration) (string, error) {
	return "https://r2.test.local/signed/" + key, nil
}

func (s *integrationVideoStorage) DeleteObject(_ context.Context, key string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	delete(s.objects, key)
	return nil
}

func (s *integrationVideoStorage) putFakeObject(key string, size int64, mimeType string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.objects[key] = domainStorage.ObjectMetadata{
		SizeBytes: size,
		MimeType:  mimeType,
	}
}

func generateTestRSAKeys(t *testing.T) (string, string) {
	t.Helper()
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	require.NoError(t, err)
	privPEM := pem.EncodeToMemory(&pem.Block{
		Type:  "RSA PRIVATE KEY",
		Bytes: x509.MarshalPKCS1PrivateKey(key),
	})
	pubDER, err := x509.MarshalPKIXPublicKey(&key.PublicKey)
	require.NoError(t, err)
	pubPEM := pem.EncodeToMemory(&pem.Block{
		Type:  "PUBLIC KEY",
		Bytes: pubDER,
	})
	return string(privPEM), string(pubPEM)
}

func applyMigrations(t *testing.T, db *sqlx.DB) {
	t.Helper()
	_, err := db.Exec(`
		DROP TABLE IF EXISTS
			weight_entries, body_measurements, physical_assessments,
			workout_feedback, set_logs, executed_workout_sessions,
			workout_assignments, workout_versions, workout_templates,
			exercise_media, exercise_catalog, equipments, muscle_groups,
			audit_events, privacy_requests, consent_records, user_mfa,
			password_reset_tokens, invitations, trainer_student_relationships,
			memberships, organizations,
			videos, exercises, workout_sessions, workout_plans,
			audit_logs, biometric_data, students, refresh_tokens, users CASCADE;
	`)
	require.NoError(t, err)

	files, err := filepath.Glob("../../migrations/*.up.sql")
	require.NoError(t, err)
	require.NotEmpty(t, files)
	sort.Strings(files)

	for _, f := range files {
		sqlBytes, err := os.ReadFile(f)
		require.NoError(t, err, "lendo migration %s", f)
		_, err = db.Exec(string(sqlBytes))
		require.NoError(t, err, "executando migration %s", f)
	}
}

func seedTrainerUser(t *testing.T, db *sqlx.DB, passSvc *crypto.PasswordService, email, name, password string) uuid.UUID {
	t.Helper()
	hash, err := passSvc.Hash(password)
	require.NoError(t, err)
	id := uuid.New()
	_, err = db.Exec(`
		INSERT INTO users (id, email, full_name, password_hash, role, is_active)
		VALUES ($1, $2, $3, $4, 'TRAINER', true)
	`, id, email, name, hash)
	require.NoError(t, err)
	return id
}

func doJSONRequest(t *testing.T, router http.Handler, method, path, token string, body any) *httptest.ResponseRecorder {
	t.Helper()
	var buf bytes.Buffer
	if body != nil {
		require.NoError(t, json.NewEncoder(&buf).Encode(body))
	}
	req := httptest.NewRequest(method, path, &buf)
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	return w
}

func loginAndGetTokens(t *testing.T, router http.Handler, email, password string) (string, string) {
	t.Helper()
	w := doJSONRequest(t, router, http.MethodPost, "/v1/auth/login", "", map[string]string{
		"email":    email,
		"password": password,
	})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var out struct {
		AccessToken  string `json:"access_token"`
		RefreshToken string `json:"refresh_token"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
	return out.AccessToken, out.RefreshToken
}

func findCookie(cookies []*http.Cookie, name string) *http.Cookie {
	for _, c := range cookies {
		if c.Name == name {
			return c
		}
	}
	return nil
}

func TestSecurityBaselinePostgresIntegration(t *testing.T) {
	dbURL := os.Getenv("DATABASE_URL")
	if dbURL == "" {
		t.Skip("DATABASE_URL não configurada; pulando teste de integração PostgreSQL")
	}
	if !strings.Contains(dbURL, "test") {
		t.Skip("DATABASE_URL não aponta para banco de teste; abortando reset de schema por segurança")
	}

	db, err := sqlx.Open("pgx", dbURL)
	require.NoError(t, err)
	defer db.Close()

	pingCtx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	require.NoError(t, db.PingContext(pingCtx))
	t.Log("Postgres conectado; aplicando migrations")

	applyMigrations(t, db)
	t.Log("Migrations aplicadas com sucesso")

	privPEM, pubPEM := generateTestRSAKeys(t)
	pepper := "integration-test-pepper-32-chars!!"
	aesKey := base64.StdEncoding.EncodeToString([]byte("12345678901234567890123456789012"))
	hmacSecret := base64.StdEncoding.EncodeToString([]byte("integration-hmac-secret-32-bytes"))

	cfg := &config.Config{
		App: config.AppConfig{Env: "test", Port: "8080", BaseURL: "http://localhost:8080"},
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
			Driver:       config.StorageDriverLocal,
			LocalDir:     t.TempDir(),
			SignedURLTTL: 5 * time.Minute,
		},
		CORS: config.CORSConfig{AllowedOrigins: "http://localhost:3000"},
		RateLimit: config.RateLimitConfig{
			AuthMaxRequests: 100,
			AuthWindow:      time.Minute,
		},
	}

	fakeStorage := newIntegrationVideoStorage()
	fakeMailer := &integrationMailer{}
	router, err := apphttp.SetupRouterWithDeps(cfg, db, apphttp.RouterDeps{
		VideoStorage: fakeStorage,
		Mailer:       fakeMailer,
	})
	require.NoError(t, err)

	passSvc, err := crypto.NewPasswordService(pepper)
	require.NoError(t, err)

	trainerAEmail := "trainer.a@fit.test"
	trainerBEmail := "trainer.b@fit.test"
	trainerAPass := "TrainerA!2026"
	trainerBPass := "TrainerB!2026"
	trainerAID := seedTrainerUser(t, db, passSvc, trainerAEmail, "Treinador A", trainerAPass)
	_ = seedTrainerUser(t, db, passSvc, trainerBEmail, "Treinador B", trainerBPass)

	trainerAToken, _ := loginAndGetTokens(t, router, trainerAEmail, trainerAPass)
	trainerBToken, _ := loginAndGetTokens(t, router, trainerBEmail, trainerBPass)

	// 1. POST /v1/students exige autenticacao de treinador
	wAnon := doJSONRequest(t, router, http.MethodPost, "/v1/students", "", map[string]string{
		"email": "anon@fit.test", "full_name": "Anonimo", "password": "Password123!", "cpf": "11122233344",
	})
	assert.Equal(t, http.StatusUnauthorized, wAnon.Code)

	// 2. Treinador A cadastra Aluno 1
	wCreateStud := doJSONRequest(t, router, http.MethodPost, "/v1/students", trainerAToken, map[string]string{
		"email":     "aluno1@fit.test",
		"full_name": "Aluno Um",
		"password":  "AlunoPass!2026",
		"cpf":       "123.456.789-01",
	})
	require.Equal(t, http.StatusCreated, wCreateStud.Code, wCreateStud.Body.String())
	var createdStud struct {
		ID string `json:"id"`
	}
	require.NoError(t, json.Unmarshal(wCreateStud.Body.Bytes(), &createdStud))

	var storedTrainerID uuid.UUID
	err = db.Get(&storedTrainerID, `SELECT trainer_id FROM students WHERE id = $1`, createdStud.ID)
	require.NoError(t, err)
	assert.Equal(t, trainerAID, storedTrainerID)

	// 3. Treinador B nao enxerga Aluno 1 na listagem nem nos detalhes
	wListB := doJSONRequest(t, router, http.MethodGet, "/v1/students", trainerBToken, nil)
	require.Equal(t, http.StatusOK, wListB.Code)
	assert.NotContains(t, wListB.Body.String(), createdStud.ID)

	wGetB := doJSONRequest(t, router, http.MethodGet, "/v1/students/"+createdStud.ID, trainerBToken, nil)
	assert.Equal(t, http.StatusForbidden, wGetB.Code)

	// 4. Aluno 1 loga e nao pode listar alunos ou criar novos alunos
	student1Token, student1Refresh := loginAndGetTokens(t, router, "aluno1@fit.test", "AlunoPass!2026")
	wStudList := doJSONRequest(t, router, http.MethodGet, "/v1/students", student1Token, nil)
	assert.Equal(t, http.StatusForbidden, wStudList.Code)

	wStudCreate := doJSONRequest(t, router, http.MethodPost, "/v1/students", student1Token, map[string]string{
		"email": "outro@fit.test", "full_name": "Outro", "password": "Password123!", "cpf": "99988877766",
	})
	assert.Equal(t, http.StatusForbidden, wStudCreate.Code)

	// 5. Treinador B nao cria plano para aluno do Treinador A
	wPlanB := doJSONRequest(t, router, http.MethodPost, "/v1/workouts", trainerBToken, map[string]string{
		"student_id": createdStud.ID,
		"title":      "Plano Indevido",
	})
	assert.Equal(t, http.StatusForbidden, wPlanB.Code)

	// 6. Treinador A cria plano, sessao e exercicio -> Aluno 1 visualiza usando users.id resolvido para students.id
	wPlanA := doJSONRequest(t, router, http.MethodPost, "/v1/workouts", trainerAToken, map[string]string{
		"student_id":  createdStud.ID,
		"title":       "Plano Hipertrofia",
		"description": "Fase 1",
	})
	require.Equal(t, http.StatusCreated, wPlanA.Code, wPlanA.Body.String())
	var planOut struct {
		ID string `json:"id"`
	}
	require.NoError(t, json.Unmarshal(wPlanA.Body.Bytes(), &planOut))

	wSessA := doJSONRequest(t, router, http.MethodPost, "/v1/workouts/"+planOut.ID+"/sessions", trainerAToken, map[string]any{
		"workout_plan_id": planOut.ID,
		"title":           "Treino A",
		"day_of_week":     1,
	})
	require.Equal(t, http.StatusCreated, wSessA.Code, wSessA.Body.String())
	var sessOut struct {
		ID string `json:"id"`
	}
	require.NoError(t, json.Unmarshal(wSessA.Body.Bytes(), &sessOut))

	wExA := doJSONRequest(t, router, http.MethodPost, "/v1/workouts/sessions/"+sessOut.ID+"/exercises", trainerAToken, map[string]any{
		"workout_session_id": sessOut.ID,
		"name":               "Supino Reto",
		"sets":               4,
		"reps":               "10",
		"rest_seconds":       60,
		"position":           1,
	})
	require.Equal(t, http.StatusCreated, wExA.Code, wExA.Body.String())
	var exOut struct {
		ID string `json:"id"`
	}
	require.NoError(t, json.Unmarshal(wExA.Body.Bytes(), &exOut))

	wStudPlans := doJSONRequest(t, router, http.MethodGet, "/v1/workouts", student1Token, nil)
	require.Equal(t, http.StatusOK, wStudPlans.Code)
	assert.Contains(t, wStudPlans.Body.String(), planOut.ID)

	wStudDetail := doJSONRequest(t, router, http.MethodGet, "/v1/workouts/"+planOut.ID, student1Token, nil)
	require.Equal(t, http.StatusOK, wStudDetail.Code)
	assert.Contains(t, wStudDetail.Body.String(), "Supino Reto")

	// 7. Fluxo de video com intencao PENDING -> HeadObject -> CONFIRMED -> Signed URL com ownership
	wUploadURL := doJSONRequest(t, router, http.MethodPost, "/v1/videos/upload-url", trainerAToken, map[string]string{
		"exercise_id": exOut.ID,
		"filename":    "supino.mp4",
		"mime_type":   "video/mp4",
	})
	require.Equal(t, http.StatusOK, wUploadURL.Code, wUploadURL.Body.String())
	var uploadOut struct {
		R2Key string `json:"r2_key"`
	}
	require.NoError(t, json.Unmarshal(wUploadURL.Body.Bytes(), &uploadOut))

	// Confirmacao sem objeto no R2 deve falhar
	wConfirmBeforePut := doJSONRequest(t, router, http.MethodPost, "/v1/videos", trainerAToken, map[string]string{
		"exercise_id": exOut.ID,
		"r2_key":      uploadOut.R2Key,
	})
	assert.Equal(t, http.StatusBadRequest, wConfirmBeforePut.Code)

	// Simula PUT concluido e confirma
	fakeStorage.putFakeObject(uploadOut.R2Key, 1024*512, "video/mp4")
	wConfirmAfterPut := doJSONRequest(t, router, http.MethodPost, "/v1/videos", trainerAToken, map[string]string{
		"exercise_id": exOut.ID,
		"r2_key":      uploadOut.R2Key,
	})
	require.Equal(t, http.StatusCreated, wConfirmAfterPut.Code, wConfirmAfterPut.Body.String())

	wSignedStud := doJSONRequest(t, router, http.MethodGet, "/v1/videos/exercises/"+exOut.ID+"/signed-url", student1Token, nil)
	require.Equal(t, http.StatusOK, wSignedStud.Code)
	assert.Contains(t, wSignedStud.Body.String(), uploadOut.R2Key)

	wSignedB := doJSONRequest(t, router, http.MethodGet, "/v1/videos/exercises/"+exOut.ID+"/signed-url", trainerBToken, nil)
	assert.Equal(t, http.StatusForbidden, wSignedB.Code)

	// 8. Sessao Web com cookies HttpOnly + protecao CSRF (ADR-008) e LocalStorageAdapter ponta-a-ponta (ADR-005)
	t.Run("Fluxo Web Cookie + CSRF e LocalStorage sem Redis/R2", func(t *testing.T) {
		localRouter, err := apphttp.SetupRouter(cfg, db)
		require.NoError(t, err)

		var loginBody bytes.Buffer
		require.NoError(t, json.NewEncoder(&loginBody).Encode(map[string]string{
			"email":    trainerAEmail,
			"password": trainerAPass,
		}))
		reqCookieLogin := httptest.NewRequest(http.MethodPost, "/v1/auth/login", &loginBody)
		reqCookieLogin.Header.Set("Content-Type", "application/json")
		reqCookieLogin.Header.Set(middleware.SessionModeHeaderName, "cookie")
		wCookieLogin := httptest.NewRecorder()
		localRouter.ServeHTTP(wCookieLogin, reqCookieLogin)
		require.Equal(t, http.StatusOK, wCookieLogin.Code, wCookieLogin.Body.String())

		// Nao vaza raw access_token/refresh_token no corpo JSON
		assert.NotContains(t, wCookieLogin.Body.String(), "access_token")
		assert.NotContains(t, wCookieLogin.Body.String(), "refresh_token")

		cookies := wCookieLogin.Result().Cookies()
		accessCookie := findCookie(cookies, middleware.AccessCookieName)
		refreshCookie := findCookie(cookies, middleware.RefreshCookieName)
		csrfCookie := findCookie(cookies, middleware.CSRFCookieName)
		require.NotNil(t, accessCookie)
		require.NotNil(t, refreshCookie)
		require.NotNil(t, csrfCookie)
		assert.True(t, accessCookie.HttpOnly)
		assert.True(t, refreshCookie.HttpOnly)
		assert.False(t, csrfCookie.HttpOnly)

		// GET autenticado via cookie
		reqStudents := httptest.NewRequest(http.MethodGet, "/v1/students", nil)
		reqStudents.AddCookie(accessCookie)
		wStudents := httptest.NewRecorder()
		localRouter.ServeHTTP(wStudents, reqStudents)
		require.Equal(t, http.StatusOK, wStudents.Code)

		// POST via cookie sem X-CSRF-Token deve falhar com 403
		reqNoCSRF := httptest.NewRequest(http.MethodPost, "/v1/videos/upload-url", strings.NewReader(`{"exercise_id":"`+exOut.ID+`","filename":"local.mp4","mime_type":"video/mp4"}`))
		reqNoCSRF.Header.Set("Content-Type", "application/json")
		reqNoCSRF.Header.Set("Origin", "http://localhost:3000")
		reqNoCSRF.AddCookie(accessCookie)
		reqNoCSRF.AddCookie(csrfCookie)
		wNoCSRF := httptest.NewRecorder()
		localRouter.ServeHTTP(wNoCSRF, reqNoCSRF)
		assert.Equal(t, http.StatusForbidden, wNoCSRF.Code)

		// POST via cookie com X-CSRF-Token -> gera URL local assinada -> PUT local -> Confirm -> GET playback
		reqWithCSRF := httptest.NewRequest(http.MethodPost, "/v1/videos/upload-url", strings.NewReader(`{"exercise_id":"`+exOut.ID+`","filename":"local.mp4","mime_type":"video/mp4"}`))
		reqWithCSRF.Header.Set("Content-Type", "application/json")
		reqWithCSRF.Header.Set("Origin", "http://localhost:3000")
		reqWithCSRF.Header.Set(middleware.CSRFHeaderName, csrfCookie.Value)
		reqWithCSRF.AddCookie(accessCookie)
		reqWithCSRF.AddCookie(csrfCookie)
		wWithCSRF := httptest.NewRecorder()
		localRouter.ServeHTTP(wWithCSRF, reqWithCSRF)
		require.Equal(t, http.StatusOK, wWithCSRF.Code, wWithCSRF.Body.String())

		var localUpload struct {
			PresignedURL string `json:"presigned_url"`
			R2Key        string `json:"r2_key"`
		}
		require.NoError(t, json.Unmarshal(wWithCSRF.Body.Bytes(), &localUpload))
		assert.Contains(t, localUpload.PresignedURL, "/v1/storage/local")

		// PUT binario direto para URL local assinada
		reqPut := httptest.NewRequest(http.MethodPut, localUpload.PresignedURL, strings.NewReader("video-bytes-payload"))
		reqPut.Header.Set("Content-Type", "video/mp4")
		wPut := httptest.NewRecorder()
		localRouter.ServeHTTP(wPut, reqPut)
		require.Equal(t, http.StatusOK, wPut.Code, wPut.Body.String())

		// Refresh via cookie rotaciona cookies sem enviar body JSON
		reqCookieRefresh := httptest.NewRequest(http.MethodPost, "/v1/auth/refresh", nil)
		reqCookieRefresh.Header.Set("Origin", "http://localhost:3000")
		reqCookieRefresh.Header.Set(middleware.CSRFHeaderName, csrfCookie.Value)
		reqCookieRefresh.AddCookie(refreshCookie)
		reqCookieRefresh.AddCookie(csrfCookie)
		wCookieRefresh := httptest.NewRecorder()
		localRouter.ServeHTTP(wCookieRefresh, reqCookieRefresh)
		require.Equal(t, http.StatusOK, wCookieRefresh.Code, wCookieRefresh.Body.String())
		rotatedCookies := wCookieRefresh.Result().Cookies()
		require.NotNil(t, findCookie(rotatedCookies, middleware.AccessCookieName))
		rotatedCSRF := findCookie(rotatedCookies, middleware.CSRFCookieName)
		require.NotNil(t, rotatedCSRF)

		// Logout via cookie expira cookies e retorna 204
		reqCookieLogout := httptest.NewRequest(http.MethodPost, "/v1/auth/logout", nil)
		reqCookieLogout.Header.Set("Origin", "http://localhost:3000")
		reqCookieLogout.Header.Set(middleware.CSRFHeaderName, rotatedCSRF.Value)
		reqCookieLogout.AddCookie(findCookie(rotatedCookies, middleware.RefreshCookieName))
		reqCookieLogout.AddCookie(rotatedCSRF)
		wCookieLogout := httptest.NewRecorder()
		localRouter.ServeHTTP(wCookieLogout, reqCookieLogout)
		require.Equal(t, http.StatusNoContent, wCookieLogout.Code)
	})

	// 9. LGPD Anonymize remove PII, revoga tokens e invalida JWT ativo em tempo real
	wDel := doJSONRequest(t, router, http.MethodDelete, "/v1/students/"+createdStud.ID, trainerAToken, nil)
	require.Equal(t, http.StatusOK, wDel.Code, wDel.Body.String())

	wAfterDel := doJSONRequest(t, router, http.MethodGet, "/v1/workouts", student1Token, nil)
	assert.Equal(t, http.StatusUnauthorized, wAfterDel.Code)

	wRefreshAfterDel := doJSONRequest(t, router, http.MethodPost, "/v1/auth/refresh", "", map[string]string{
		"refresh_token": student1Refresh,
	})
	assert.Equal(t, http.StatusUnauthorized, wRefreshAfterDel.Code)

	var anonUser struct {
		Email    string  `db:"email"`
		FullName string  `db:"full_name"`
		IsActive bool    `db:"is_active"`
		Deleted  *string `db:"deleted_at"`
	}
	err = db.Get(&anonUser, `SELECT email, full_name, is_active, deleted_at::text FROM users WHERE full_name = 'Usuário Anonimizado'`)
	require.NoError(t, err)
	assert.False(t, anonUser.IsActive)
	assert.NotNil(t, anonUser.Deleted)
	assert.True(t, strings.HasPrefix(anonUser.Email, "deleted-"))

	// 10. Fase 3 — Multi-tenancy, Convites, CPF opcional, Password Reset, MFA TOTP e Central LGPD
	t.Run("Fase 3 - Identidade Multi-Tenancy Convites MFA Reset e LGPD", func(t *testing.T) {
		// 10.1 Cadastro direto de aluno sem CPF (ADR-006)
		wNoCPFStud := doJSONRequest(t, router, http.MethodPost, "/v1/students", trainerAToken, map[string]string{
			"email":     "nocpf@fit.test",
			"full_name": "Aluno Sem CPF",
			"password":  "NoCPFPass!2026",
		})
		require.Equal(t, http.StatusCreated, wNoCPFStud.Code, wNoCPFStud.Body.String())
		var noCPFStud struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wNoCPFStud.Body.Bytes(), &noCPFStud))

		var cpfEnc *string
		err := db.Get(&cpfEnc, `SELECT cpf_encrypted FROM students WHERE id = $1`, noCPFStud.ID)
		require.NoError(t, err)
		assert.Nil(t, cpfEnc)

		// 10.2 Organizações e Membros multi-tenant
		wMyOrgs := doJSONRequest(t, router, http.MethodGet, "/v1/organizations", trainerAToken, nil)
		require.Equal(t, http.StatusOK, wMyOrgs.Code, wMyOrgs.Body.String())
		var myOrgs []struct {
			OrganizationID string `json:"organization_id"`
		}
		require.NoError(t, json.Unmarshal(wMyOrgs.Body.Bytes(), &myOrgs))
		require.NotEmpty(t, myOrgs)
		defaultOrgID := myOrgs[0].OrganizationID

		wStudio := doJSONRequest(t, router, http.MethodPost, "/v1/organizations", trainerAToken, map[string]string{
			"name": "Fit Studio Integration",
			"type": "STUDIO",
		})
		require.Equal(t, http.StatusCreated, wStudio.Code, wStudio.Body.String())
		var studioOut struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wStudio.Body.Bytes(), &studioOut))

		wAddMem := doJSONRequest(t, router, http.MethodPost, "/v1/organizations/"+studioOut.ID+"/members", trainerAToken, map[string]string{
			"email": trainerBEmail,
			"role":  "TRAINER",
		})
		require.Equal(t, http.StatusCreated, wAddMem.Code, wAddMem.Body.String())

		wListMem := doJSONRequest(t, router, http.MethodGet, "/v1/organizations/"+studioOut.ID+"/members", trainerBToken, nil)
		require.Equal(t, http.StatusOK, wListMem.Code)
		assert.Contains(t, wListMem.Body.String(), trainerAEmail)
		assert.Contains(t, wListMem.Body.String(), trainerBEmail)

		// Encerrar vínculo com Aluno Sem CPF bloqueia acesso do Treinador A
		wEndRel := doJSONRequest(t, router, http.MethodPatch, "/v1/organizations/"+defaultOrgID+"/relationships/"+noCPFStud.ID, trainerAToken, map[string]string{
			"status": "ENDED",
		})
		require.Equal(t, http.StatusOK, wEndRel.Code, wEndRel.Body.String())

		wGetEnded := doJSONRequest(t, router, http.MethodGet, "/v1/students/"+noCPFStud.ID, trainerAToken, nil)
		assert.Equal(t, http.StatusForbidden, wGetEnded.Code)

		wWorkoutEnded := doJSONRequest(t, router, http.MethodPost, "/v1/workouts", trainerAToken, map[string]string{
			"student_id": noCPFStud.ID,
			"title":      "Treino Bloqueado",
		})
		assert.Equal(t, http.StatusForbidden, wWorkoutEnded.Code)

		// 10.3 Convites (criar, revogar, aceitar sem CPF com consentimentos LGPD)
		wRevokeCreate := doJSONRequest(t, router, http.MethodPost, "/v1/invitations", trainerAToken, map[string]string{
			"email":     "revoked.invite@fit.test",
			"full_name": "Convidado Revogado",
		})
		require.Equal(t, http.StatusCreated, wRevokeCreate.Code, wRevokeCreate.Body.String())
		var revokedInv struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wRevokeCreate.Body.Bytes(), &revokedInv))
		revokedToken := fakeMailer.inviteTokens[len(fakeMailer.inviteTokens)-1]

		wDelInv := doJSONRequest(t, router, http.MethodDelete, "/v1/invitations/"+revokedInv.ID, trainerAToken, nil)
		require.Equal(t, http.StatusOK, wDelInv.Code)

		wAcceptRevoked := doJSONRequest(t, router, http.MethodPost, "/v1/auth/invitations/accept", "", map[string]any{
			"token":               revokedToken,
			"password":            "InvitePass!2026",
			"consent_terms":       true,
			"consent_health_data": true,
		})
		assert.Equal(t, http.StatusUnauthorized, wAcceptRevoked.Code)

		wInvite := doJSONRequest(t, router, http.MethodPost, "/v1/invitations", trainerAToken, map[string]string{
			"organization_id": studioOut.ID,
			"email":           "invited.student@fit.test",
			"full_name":       "Aluno Convidado",
		})
		require.Equal(t, http.StatusCreated, wInvite.Code, wInvite.Body.String())
		validInviteToken := fakeMailer.inviteTokens[len(fakeMailer.inviteTokens)-1]

		wAcceptNoConsent := doJSONRequest(t, router, http.MethodPost, "/v1/auth/invitations/accept", "", map[string]any{
			"token":               validInviteToken,
			"password":            "InvitePass!2026",
			"consent_terms":       true,
			"consent_health_data": false,
		})
		assert.Equal(t, http.StatusBadRequest, wAcceptNoConsent.Code)

		wAcceptOK := doJSONRequest(t, router, http.MethodPost, "/v1/auth/invitations/accept", "", map[string]any{
			"token":               validInviteToken,
			"password":            "InvitePass!2026",
			"consent_terms":       true,
			"consent_health_data": true,
		})
		require.Equal(t, http.StatusCreated, wAcceptOK.Code, wAcceptOK.Body.String())
		var acceptOut struct {
			StudentID      string `json:"student_id"`
			OrganizationID string `json:"organization_id"`
			Session        struct {
				AccessToken  string `json:"access_token"`
				RefreshToken string `json:"refresh_token"`
			} `json:"session"`
		}
		require.NoError(t, json.Unmarshal(wAcceptOK.Body.Bytes(), &acceptOut))
		assert.Equal(t, studioOut.ID, acceptOut.OrganizationID)
		require.NotEmpty(t, acceptOut.Session.AccessToken)

		// Reuso do convite é bloqueado
		wReuseInv := doJSONRequest(t, router, http.MethodPost, "/v1/auth/invitations/accept", "", map[string]any{
			"token":               validInviteToken,
			"password":            "InvitePass!2026",
			"consent_terms":       true,
			"consent_health_data": true,
		})
		assert.Equal(t, http.StatusUnauthorized, wReuseInv.Code)

		// 10.4 Redefinição de senha revoga refresh token anterior e bloqueia reuso do token
		wResetUnknown := doJSONRequest(t, router, http.MethodPost, "/v1/auth/password-reset/request", "", map[string]string{
			"email": "nao.existe@fit.test",
		})
		assert.Equal(t, http.StatusOK, wResetUnknown.Code)

		beforeResetCount := len(fakeMailer.resetTokens)
		wResetReq := doJSONRequest(t, router, http.MethodPost, "/v1/auth/password-reset/request", "", map[string]string{
			"email": "invited.student@fit.test",
		})
		require.Equal(t, http.StatusOK, wResetReq.Code)
		require.Equal(t, beforeResetCount+1, len(fakeMailer.resetTokens))
		resetToken := fakeMailer.resetTokens[len(fakeMailer.resetTokens)-1]

		wResetConfirm := doJSONRequest(t, router, http.MethodPost, "/v1/auth/password-reset/confirm", "", map[string]string{
			"token":        resetToken,
			"new_password": "NewInvitePass!2026",
		})
		require.Equal(t, http.StatusOK, wResetConfirm.Code, wResetConfirm.Body.String())

		wOldRefresh := doJSONRequest(t, router, http.MethodPost, "/v1/auth/refresh", "", map[string]string{
			"refresh_token": acceptOut.Session.RefreshToken,
		})
		assert.Equal(t, http.StatusUnauthorized, wOldRefresh.Code)

		wResetReuse := doJSONRequest(t, router, http.MethodPost, "/v1/auth/password-reset/confirm", "", map[string]string{
			"token":        resetToken,
			"new_password": "AnotherPass!2026",
		})
		assert.Equal(t, http.StatusUnauthorized, wResetReuse.Code)

		invitedAccess, _ := loginAndGetTokens(t, router, "invited.student@fit.test", "NewInvitePass!2026")

		// 10.5 Central LGPD (consentimentos, solicitação, exportação segura, audit events e auto-anonimização)
		wConsent := doJSONRequest(t, router, http.MethodPost, "/v1/privacy/consents", invitedAccess, map[string]any{
			"purpose":        "MEDIA_UPLOAD",
			"policy_version": "2026-11",
			"granted":        true,
		})
		require.Equal(t, http.StatusCreated, wConsent.Code, wConsent.Body.String())

		wPrivReq := doJSONRequest(t, router, http.MethodPost, "/v1/privacy/requests", invitedAccess, map[string]string{
			"request_type": "RECTIFY",
			"details":      "Atualizar nome de exibição",
		})
		require.Equal(t, http.StatusCreated, wPrivReq.Code, wPrivReq.Body.String())

		wExport := doJSONRequest(t, router, http.MethodGet, "/v1/privacy/export", invitedAccess, nil)
		require.Equal(t, http.StatusOK, wExport.Code, wExport.Body.String())
		assert.Contains(t, wExport.Body.String(), "invited.student@fit.test")
		assert.NotContains(t, wExport.Body.String(), "password_hash")
		assert.NotContains(t, wExport.Body.String(), "cpf_encrypted")

		wAuditStud := doJSONRequest(t, router, http.MethodGet, "/v1/audit-events", invitedAccess, nil)
		assert.Equal(t, http.StatusForbidden, wAuditStud.Code)

		wAuditTrainer := doJSONRequest(t, router, http.MethodGet, "/v1/audit-events", trainerAToken, nil)
		require.Equal(t, http.StatusOK, wAuditTrainer.Code)
		assert.Contains(t, wAuditTrainer.Body.String(), "INVITATION_CREATED")

		wSelfAnon := doJSONRequest(t, router, http.MethodPost, "/v1/privacy/anonymize", invitedAccess, nil)
		require.Equal(t, http.StatusOK, wSelfAnon.Code, wSelfAnon.Body.String())

		wAfterSelfAnon := doJSONRequest(t, router, http.MethodGet, "/v1/workouts", invitedAccess, nil)
		assert.Equal(t, http.StatusUnauthorized, wAfterSelfAnon.Code)

		// 10.6 MFA TOTP para Treinador (Setup -> Enable step-1 -> Login sem código 401 mfa_required -> Login step -> Replay bloqueado -> Disable step+1)
		trainerCEmail := "trainer.c@fit.test"
		trainerCPass := "TrainerC!2026"
		_ = seedTrainerUser(t, db, passSvc, trainerCEmail, "Treinador C", trainerCPass)
		trainerCToken, _ := loginAndGetTokens(t, router, trainerCEmail, trainerCPass)

		wMFASetup := doJSONRequest(t, router, http.MethodPost, "/v1/auth/mfa/setup", trainerCToken, nil)
		require.Equal(t, http.StatusOK, wMFASetup.Code, wMFASetup.Body.String())
		var setupOut struct {
			Secret     string `json:"secret"`
			OTPAuthURI string `json:"otpauth_uri"`
		}
		require.NoError(t, json.Unmarshal(wMFASetup.Body.Bytes(), &setupOut))
		require.NotEmpty(t, setupOut.Secret)

		totpKey, err := base32.StdEncoding.WithPadding(base32.NoPadding).DecodeString(setupOut.Secret)
		require.NoError(t, err)
		curStep := time.Now().UTC().Unix() / totp.PeriodSeconds
		codePrev := totp.GenerateCodeForStep(totpKey, curStep-1)
		codeCur := totp.GenerateCodeForStep(totpKey, curStep)
		codeNext := totp.GenerateCodeForStep(totpKey, curStep+1)

		wMFAEnable := doJSONRequest(t, router, http.MethodPost, "/v1/auth/mfa/enable", trainerCToken, map[string]string{
			"code": codePrev,
		})
		require.Equal(t, http.StatusOK, wMFAEnable.Code, wMFAEnable.Body.String())

		wLoginNoCode := doJSONRequest(t, router, http.MethodPost, "/v1/auth/login", "", map[string]string{
			"email":    trainerCEmail,
			"password": trainerCPass,
		})
		assert.Equal(t, http.StatusUnauthorized, wLoginNoCode.Code)
		assert.Contains(t, wLoginNoCode.Body.String(), `"mfa_required":true`)

		wLoginWithCode := doJSONRequest(t, router, http.MethodPost, "/v1/auth/login", "", map[string]string{
			"email":     trainerCEmail,
			"password":  trainerCPass,
			"totp_code": codeCur,
		})
		require.Equal(t, http.StatusOK, wLoginWithCode.Code, wLoginWithCode.Body.String())

		wLoginReplay := doJSONRequest(t, router, http.MethodPost, "/v1/auth/login", "", map[string]string{
			"email":     trainerCEmail,
			"password":  trainerCPass,
			"totp_code": codeCur,
		})
		assert.Equal(t, http.StatusUnauthorized, wLoginReplay.Code)

		wMFADisable := doJSONRequest(t, router, http.MethodPost, "/v1/auth/mfa/disable", trainerCToken, map[string]string{
			"password": trainerCPass,
			"code":     codeNext,
		})
		require.Equal(t, http.StatusOK, wMFADisable.Code, wMFADisable.Body.String())

		wMFAStatus := doJSONRequest(t, router, http.MethodGet, "/v1/auth/mfa/status", trainerCToken, nil)
		require.Equal(t, http.StatusOK, wMFAStatus.Code)
		assert.Contains(t, wMFAStatus.Body.String(), `"enabled":false`)
	})

	// 11. Fase 4 — Biblioteca de Exercícios (Catálogo PT-BR, Importador Idempotente, Custom CRUD e Mídia Segura)
	t.Run("Fase 4 - Biblioteca de Exercicios Catalogo PT-BR Importador Idempotente e Midia Segura", func(t *testing.T) {
		// 11.1 Filtros iniciais e exercícios globais PT-BR vindos da migration 008
		wFilters := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/filters", trainerAToken, nil)
		require.Equal(t, http.StatusOK, wFilters.Code, wFilters.Body.String())
		assert.Contains(t, wFilters.Body.String(), "Peitoral")
		assert.Contains(t, wFilters.Body.String(), "Halteres")

		wSearchGlobal := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/exercises?q=Supino+Reto&muscle=chest&equipment=barbell", trainerAToken, nil)
		require.Equal(t, http.StatusOK, wSearchGlobal.Code, wSearchGlobal.Body.String())
		var searchGlobalOut struct {
			Items []struct {
				ID          string `json:"id"`
				NamePT      string `json:"name_pt"`
				LicenseInfo string `json:"license_info"`
				IsCustom    bool   `json:"is_custom"`
			} `json:"items"`
			Total int `json:"total"`
		}
		require.NoError(t, json.Unmarshal(wSearchGlobal.Body.Bytes(), &searchGlobalOut))
		require.GreaterOrEqual(t, searchGlobalOut.Total, 1)
		assert.Equal(t, "Supino Reto com Barra", searchGlobalOut.Items[0].NamePT)
		assert.Contains(t, searchGlobalOut.Items[0].LicenseInfo, "The Unlicense")
		assert.False(t, searchGlobalOut.Items[0].IsCustom)
		globalExerciseID := searchGlobalOut.Items[0].ID

		// Treinador não pode editar ou excluir exercício do catálogo global
		wPatchGlobal := doJSONRequest(t, router, http.MethodPatch, "/v1/catalog/exercises/"+globalExerciseID, trainerAToken, map[string]any{
			"name_pt":        "Tentativa",
			"primary_muscle": "chest",
			"equipment":      "barbell",
			"category":       "strength",
			"level":          "intermediate",
		})
		assert.Equal(t, http.StatusForbidden, wPatchGlobal.Code)

		wDeleteGlobal := doJSONRequest(t, router, http.MethodDelete, "/v1/catalog/exercises/"+globalExerciseID, trainerAToken, nil)
		assert.Equal(t, http.StatusForbidden, wDeleteGlobal.Code)

		// 11.2 Importador idempotente free-exercise-db contra PostgreSQL real
		importer := appCatalog.NewImporter(postgres.NewCatalogRepository(db))
		fixtureJSON := `[
			{
				"id": "Barbell_Bench_Press_-_Medium_Grip",
				"name": "Barbell Bench Press - Medium Grip",
				"force": "push",
				"level": "beginner",
				"mechanic": "compound",
				"equipment": "barbell",
				"primaryMuscles": ["chest"],
				"secondaryMuscles": ["shoulders", "triceps"],
				"instructions": ["Lie back on a flat bench."],
				"category": "strength"
			},
			{
				"id": "Integration_Test_Incline_Dumbbell_Press",
				"name": "Incline Dumbbell Press",
				"force": "push",
				"level": "intermediate",
				"mechanic": "compound",
				"equipment": "dumbbell",
				"primaryMuscles": ["chest"],
				"secondaryMuscles": ["shoulders"],
				"instructions": ["Press the dumbbells overhead with control."],
				"category": "strength"
			}
		]`
		impRun1, err := importer.ImportFreeExerciseDB(context.Background(), strings.NewReader(fixtureJSON))
		require.NoError(t, err)
		assert.Equal(t, 2, impRun1.Processed)
		assert.Equal(t, 1, impRun1.Inserted)
		assert.Equal(t, 1, impRun1.Updated)

		impRun2, err := importer.ImportFreeExerciseDB(context.Background(), strings.NewReader(fixtureJSON))
		require.NoError(t, err)
		assert.Equal(t, 2, impRun2.Processed)
		assert.Equal(t, 0, impRun2.Inserted)
		assert.Equal(t, 2, impRun2.Updated)

		// 11.3 Treinador A cria exercício customizado na sua org pessoal e envia mídia (Imagem PNG)
		wCreateCustom := doJSONRequest(t, router, http.MethodPost, "/v1/catalog/exercises", trainerAToken, map[string]any{
			"name_pt":           "Crucifixo Customizado do Studio",
			"primary_muscle":    "chest",
			"secondary_muscles": []string{"shoulders"},
			"equipment":         "cable",
			"category":          "strength",
			"level":             "intermediate",
			"instructions_pt":   []string{"Mantenha escápulas estabilizadas durante o arco."},
		})
		require.Equal(t, http.StatusCreated, wCreateCustom.Code, wCreateCustom.Body.String())
		var customOut struct {
			ID       string `json:"id"`
			IsCustom bool   `json:"is_custom"`
		}
		require.NoError(t, json.Unmarshal(wCreateCustom.Body.Bytes(), &customOut))
		assert.True(t, customOut.IsCustom)

		wMediaReq := doJSONRequest(t, router, http.MethodPost, "/v1/catalog/exercises/"+customOut.ID+"/media/upload-url", trainerAToken, map[string]string{
			"filename":   "execucao.png",
			"mime_type":  "image/png",
			"media_type": "IMAGE",
		})
		require.Equal(t, http.StatusOK, wMediaReq.Code, wMediaReq.Body.String())
		var mediaReqOut struct {
			MediaID    string `json:"media_id"`
			StorageKey string `json:"storage_key"`
		}
		require.NoError(t, json.Unmarshal(wMediaReq.Body.Bytes(), &mediaReqOut))
		assert.True(t, strings.HasPrefix(mediaReqOut.StorageKey, "catalog/"))

		fakeStorage.putFakeObject(mediaReqOut.StorageKey, 204800, "image/png")
		wMediaConfirm := doJSONRequest(t, router, http.MethodPost, "/v1/catalog/exercises/"+customOut.ID+"/media/confirm", trainerAToken, map[string]any{
			"storage_key": mediaReqOut.StorageKey,
			"filename":    "execucao.png",
			"mime_type":   "image/png",
			"size_bytes":  204800,
		})
		require.Equal(t, http.StatusCreated, wMediaConfirm.Code, wMediaConfirm.Body.String())

		// 11.4 Aluno com vínculo ENDED não acessa customizados; aluno com vínculo ACTIVE vê exercício e obtém URL assinada, mas não pode criar
		noCPFToken, _ := loginAndGetTokens(t, router, "nocpf@fit.test", "NoCPFPass!2026")
		wEndedStudDetail := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/exercises/"+customOut.ID, noCPFToken, nil)
		assert.Equal(t, http.StatusForbidden, wEndedStudDetail.Code)

		wActiveStudCreate := doJSONRequest(t, router, http.MethodPost, "/v1/students", trainerAToken, map[string]string{
			"email":     "aluno.orga@fit.test",
			"full_name": "Aluno Ativo Org A",
			"password":  "OrgAPass!2026",
		})
		require.Equal(t, http.StatusCreated, wActiveStudCreate.Code, wActiveStudCreate.Body.String())
		activeStudToken, _ := loginAndGetTokens(t, router, "aluno.orga@fit.test", "OrgAPass!2026")

		wStudCatalog := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/exercises?scope=custom", activeStudToken, nil)
		require.Equal(t, http.StatusOK, wStudCatalog.Code, wStudCatalog.Body.String())
		assert.Contains(t, wStudCatalog.Body.String(), customOut.ID)

		wStudMedia := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/exercises/"+customOut.ID+"/media/"+mediaReqOut.MediaID+"/signed-url", activeStudToken, nil)
		require.Equal(t, http.StatusOK, wStudMedia.Code, wStudMedia.Body.String())
		assert.Contains(t, wStudMedia.Body.String(), mediaReqOut.StorageKey)

		wStudCreate := doJSONRequest(t, router, http.MethodPost, "/v1/catalog/exercises", activeStudToken, map[string]any{
			"name_pt":        "Proibido para Aluno",
			"primary_muscle": "chest",
			"equipment":      "barbell",
			"category":       "strength",
			"level":          "beginner",
		})
		assert.Equal(t, http.StatusForbidden, wStudCreate.Code)

		// 11.5 Treinador B e aluno de outra org não enxergam nem acessam o exercício customizado do Treinador A
		wTrainerBSearch := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/exercises?scope=custom", trainerBToken, nil)
		require.Equal(t, http.StatusOK, wTrainerBSearch.Code)
		assert.NotContains(t, wTrainerBSearch.Body.String(), customOut.ID)

		wTrainerBDetail := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/exercises/"+customOut.ID, trainerBToken, nil)
		assert.Equal(t, http.StatusForbidden, wTrainerBDetail.Code)

		wTrainerBMedia := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/exercises/"+customOut.ID+"/media/"+mediaReqOut.MediaID+"/signed-url", trainerBToken, nil)
		assert.Equal(t, http.StatusForbidden, wTrainerBMedia.Code)

		wOtherStudCreate := doJSONRequest(t, router, http.MethodPost, "/v1/students", trainerBToken, map[string]string{
			"email":     "aluno.orgb@fit.test",
			"full_name": "Aluno Org B",
			"password":  "OrgBPass!2026",
		})
		require.Equal(t, http.StatusCreated, wOtherStudCreate.Code, wOtherStudCreate.Body.String())
		otherStudToken, _ := loginAndGetTokens(t, router, "aluno.orgb@fit.test", "OrgBPass!2026")

		wOtherStudDetail := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/exercises/"+customOut.ID, otherStudToken, nil)
		assert.Equal(t, http.StatusForbidden, wOtherStudDetail.Code)
	})

	// 12. Fase 5 — Workout Builder (Templates, Clonagem, Snapshots Imutáveis, Atribuição e Contrato de Vídeo)
	t.Run("Fase 5 - Workout Builder Templates Clonagem Versoes Imutaveis e Atribuicao", func(t *testing.T) {
		// 12.1 Contrato legado /v1/workouts/:id agora sinaliza has_video=true quando há vídeo confirmado
		wStudBuilderCreate := doJSONRequest(t, router, http.MethodPost, "/v1/students", trainerAToken, map[string]string{
			"email":     "builder.aluno@fit.test",
			"full_name": "Aluno Builder Org A",
			"password":  "BuilderPass!2026",
		})
		require.Equal(t, http.StatusCreated, wStudBuilderCreate.Code, wStudBuilderCreate.Body.String())
		var builderStud struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wStudBuilderCreate.Body.Bytes(), &builderStud))
		builderStudToken, _ := loginAndGetTokens(t, router, "builder.aluno@fit.test", "BuilderPass!2026")

		wLegacyPlanCreate := doJSONRequest(t, router, http.MethodPost, "/v1/workouts", trainerAToken, map[string]string{
			"student_id":  builderStud.ID,
			"title":       "Plano Legado Com Video",
			"description": "Validacao has_video",
		})
		require.Equal(t, http.StatusCreated, wLegacyPlanCreate.Code, wLegacyPlanCreate.Body.String())
		var legacyPlanCreated struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wLegacyPlanCreate.Body.Bytes(), &legacyPlanCreated))

		wLegacySessCreate := doJSONRequest(t, router, http.MethodPost, "/v1/workouts/"+legacyPlanCreated.ID+"/sessions", trainerAToken, map[string]any{
			"workout_plan_id": legacyPlanCreated.ID,
			"title":           "Sessao Legada A",
			"day_of_week":     1,
		})
		require.Equal(t, http.StatusCreated, wLegacySessCreate.Code, wLegacySessCreate.Body.String())
		var legacySessCreated struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wLegacySessCreate.Body.Bytes(), &legacySessCreated))

		wLegacyExCreate := doJSONRequest(t, router, http.MethodPost, "/v1/workouts/sessions/"+legacySessCreated.ID+"/exercises", trainerAToken, map[string]any{
			"workout_session_id": legacySessCreated.ID,
			"name":               "Supino Legado",
			"sets":               3,
			"reps":               "10",
			"rest_seconds":       60,
			"position":           1,
		})
		require.Equal(t, http.StatusCreated, wLegacyExCreate.Code, wLegacyExCreate.Body.String())
		var legacyExCreated struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wLegacyExCreate.Body.Bytes(), &legacyExCreated))

		wLegacyVidUp := doJSONRequest(t, router, http.MethodPost, "/v1/videos/upload-url", trainerAToken, map[string]string{
			"exercise_id": legacyExCreated.ID,
			"filename":    "supino-legado.mp4",
			"mime_type":   "video/mp4",
		})
		require.Equal(t, http.StatusOK, wLegacyVidUp.Code, wLegacyVidUp.Body.String())
		var legacyVidOut struct {
			R2Key string `json:"r2_key"`
		}
		require.NoError(t, json.Unmarshal(wLegacyVidUp.Body.Bytes(), &legacyVidOut))
		fakeStorage.putFakeObject(legacyVidOut.R2Key, 256000, "video/mp4")
		wLegacyVidConfirm := doJSONRequest(t, router, http.MethodPost, "/v1/videos", trainerAToken, map[string]string{
			"exercise_id": legacyExCreated.ID,
			"r2_key":      legacyVidOut.R2Key,
		})
		require.Equal(t, http.StatusCreated, wLegacyVidConfirm.Code, wLegacyVidConfirm.Body.String())

		wLegacyDetail := doJSONRequest(t, router, http.MethodGet, "/v1/workouts/"+legacyPlanCreated.ID, builderStudToken, nil)
		require.Equal(t, http.StatusOK, wLegacyDetail.Code, wLegacyDetail.Body.String())
		assert.Contains(t, wLegacyDetail.Body.String(), `"has_video":true`)

		// 12.2 Busca exercício global e cria exercício customizado Org B para testar bloqueio cross-tenant
		wSearchGlobal := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/exercises?q=Supino+Reto", trainerAToken, nil)
		require.Equal(t, http.StatusOK, wSearchGlobal.Code)
		var searchOut struct {
			Items []struct {
				ID string `json:"id"`
			} `json:"items"`
		}
		require.NoError(t, json.Unmarshal(wSearchGlobal.Body.Bytes(), &searchOut))
		require.NotEmpty(t, searchOut.Items)
		globalSupinoID := searchOut.Items[0].ID

		wCreateOrgBCustom := doJSONRequest(t, router, http.MethodPost, "/v1/catalog/exercises", trainerBToken, map[string]any{
			"name_pt":        "Exercicio Secreto Org B",
			"primary_muscle": "chest",
			"equipment":      "cable",
			"category":       "strength",
			"level":          "intermediate",
		})
		require.Equal(t, http.StatusCreated, wCreateOrgBCustom.Code, wCreateOrgBCustom.Body.String())
		var orgBCustom struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wCreateOrgBCustom.Body.Bytes(), &orgBCustom))

		wCrossTenantTemplate := doJSONRequest(t, router, http.MethodPost, "/v1/workout-templates", trainerAToken, map[string]any{
			"title": "Tentativa Cross-Tenant",
			"sessions": []map[string]any{
				{
					"title":       "Sessao A",
					"day_of_week": 1,
					"exercises": []map[string]any{
						{"catalog_exercise_id": orgBCustom.ID, "sets": 3, "reps": "10", "rest_seconds": 60},
					},
				},
			},
		})
		assert.Equal(t, http.StatusForbidden, wCrossTenantTemplate.Code)

		// 12.3 Treinador A cria exercício customizado com mídia confirmada e monta template reutilizável
		wCreateOrgACustom := doJSONRequest(t, router, http.MethodPost, "/v1/catalog/exercises", trainerAToken, map[string]any{
			"name_pt":        "Remada Builder Org A",
			"primary_muscle": "lats",
			"equipment":      "cable",
			"category":       "strength",
			"level":          "beginner",
		})
		require.Equal(t, http.StatusCreated, wCreateOrgACustom.Code, wCreateOrgACustom.Body.String())
		var orgACustom struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wCreateOrgACustom.Body.Bytes(), &orgACustom))

		wReqMedia := doJSONRequest(t, router, http.MethodPost, "/v1/catalog/exercises/"+orgACustom.ID+"/media/upload-url", trainerAToken, map[string]string{
			"filename":   "remada.mp4",
			"mime_type":  "video/mp4",
			"media_type": "VIDEO",
		})
		require.Equal(t, http.StatusOK, wReqMedia.Code, wReqMedia.Body.String())
		var mediaReq struct {
			MediaID    string `json:"media_id"`
			StorageKey string `json:"storage_key"`
		}
		require.NoError(t, json.Unmarshal(wReqMedia.Body.Bytes(), &mediaReq))
		fakeStorage.putFakeObject(mediaReq.StorageKey, 512000, "video/mp4")
		wConfirmMedia := doJSONRequest(t, router, http.MethodPost, "/v1/catalog/exercises/"+orgACustom.ID+"/media/confirm", trainerAToken, map[string]any{
			"storage_key": mediaReq.StorageKey,
			"filename":    "remada.mp4",
			"mime_type":   "video/mp4",
			"size_bytes":  512000,
		})
		require.Equal(t, http.StatusCreated, wConfirmMedia.Code, wConfirmMedia.Body.String())

		wCreateTpl := doJSONRequest(t, router, http.MethodPost, "/v1/workout-templates", trainerAToken, map[string]any{
			"title":       "Template Hipertrofia AB",
			"description": "Divisão base superior e dorsais",
			"goal":        "Hipertrofia",
			"sessions": []map[string]any{
				{
					"title":       "Treino A - Peito e Costas",
					"day_of_week": 1,
					"exercises": []map[string]any{
						{
							"catalog_exercise_id": globalSupinoID,
							"sets":                4,
							"reps":                "8-10",
							"rest_seconds":        90,
						},
						{
							"catalog_exercise_id": orgACustom.ID,
							"sets":                3,
							"reps":                "10-12",
							"rest_seconds":        60,
						},
					},
				},
			},
		})
		require.Equal(t, http.StatusCreated, wCreateTpl.Code, wCreateTpl.Body.String())
		var tplOut struct {
			ID             string `json:"id"`
			DraftStructure struct {
				Sessions []struct {
					Exercises []struct {
						Name     string  `json:"name"`
						MediaID  *string `json:"media_id"`
						HasMedia bool    `json:"has_media"`
					} `json:"exercises"`
				} `json:"sessions"`
			} `json:"draft_structure"`
		}
		require.NoError(t, json.Unmarshal(wCreateTpl.Body.Bytes(), &tplOut))
		require.Len(t, tplOut.DraftStructure.Sessions, 1)
		require.Len(t, tplOut.DraftStructure.Sessions[0].Exercises, 2)
		assert.Equal(t, "Supino Reto com Barra", tplOut.DraftStructure.Sessions[0].Exercises[0].Name)
		assert.True(t, tplOut.DraftStructure.Sessions[0].Exercises[1].HasMedia)
		require.NotNil(t, tplOut.DraftStructure.Sessions[0].Exercises[1].MediaID)
		assert.Equal(t, mediaReq.MediaID, *tplOut.DraftStructure.Sessions[0].Exercises[1].MediaID)

		// 12.4 Publica v1 e atribui ao aluno ativo da Org A
		wAssignV1 := doJSONRequest(t, router, http.MethodPost, "/v1/workout-templates/"+tplOut.ID+"/assign", trainerAToken, map[string]any{
			"student_id": builderStud.ID,
			"notes":      "Ciclo 1 - Foco técnico",
		})
		require.Equal(t, http.StatusCreated, wAssignV1.Code, wAssignV1.Body.String())
		var assignOut struct {
			ID               string `json:"id"`
			WorkoutVersionID string `json:"workout_version_id"`
			VersionNumber    int    `json:"version_number"`
		}
		require.NoError(t, json.Unmarshal(wAssignV1.Body.Bytes(), &assignOut))
		assert.Equal(t, 1, assignOut.VersionNumber)

		// 12.5 Editar rascunho e publicar v2 NÃO corrompe a versão v1 nem a atribuição histórica
		wUpdateDraft := doJSONRequest(t, router, http.MethodPatch, "/v1/workout-templates/"+tplOut.ID, trainerAToken, map[string]any{
			"title": "Template Hipertrofia AB v2",
			"goal":  "Força",
			"sessions": []map[string]any{
				{
					"title":       "Treino A - Peito Pesado",
					"day_of_week": 1,
					"exercises": []map[string]any{
						{
							"catalog_exercise_id": globalSupinoID,
							"sets":                5,
							"reps":                "5",
							"rest_seconds":        120,
						},
					},
				},
				{
					"title":       "Treino B - Pernas",
					"day_of_week": 3,
					"exercises": []map[string]any{
						{
							"name":         "Agachamento Livre",
							"sets":         4,
							"reps":         "6-8",
							"rest_seconds": 120,
						},
					},
				},
			},
		})
		require.Equal(t, http.StatusOK, wUpdateDraft.Code, wUpdateDraft.Body.String())

		wPublishV2 := doJSONRequest(t, router, http.MethodPost, "/v1/workout-templates/"+tplOut.ID+"/publish", trainerAToken, nil)
		require.Equal(t, http.StatusCreated, wPublishV2.Code, wPublishV2.Body.String())
		var v2Out struct {
			VersionNumber int `json:"version_number"`
		}
		require.NoError(t, json.Unmarshal(wPublishV2.Body.Bytes(), &v2Out))
		assert.Equal(t, 2, v2Out.VersionNumber)

		// Trigger no Postgres proíbe UPDATE direto em workout_versions
		_, tamperErr := db.Exec(`UPDATE workout_versions SET title = 'Adulterado' WHERE id = $1`, assignOut.WorkoutVersionID)
		require.Error(t, tamperErr)

		// Aluno continua vendo snapshot imutável v1 com título original e 4 séries
		wStudListAssign := doJSONRequest(t, router, http.MethodGet, "/v1/workout-assignments", builderStudToken, nil)
		require.Equal(t, http.StatusOK, wStudListAssign.Code, wStudListAssign.Body.String())
		assert.Contains(t, wStudListAssign.Body.String(), assignOut.ID)

		wStudGetAssign := doJSONRequest(t, router, http.MethodGet, "/v1/workout-assignments/"+assignOut.ID, builderStudToken, nil)
		require.Equal(t, http.StatusOK, wStudGetAssign.Code, wStudGetAssign.Body.String())
		var studAssignDetail struct {
			TemplateTitle     string `json:"template_title"`
			VersionNumber     int    `json:"version_number"`
			SnapshotStructure struct {
				Sessions []struct {
					Exercises []struct {
						Sets int `json:"sets"`
					} `json:"exercises"`
				} `json:"sessions"`
			} `json:"snapshot_structure"`
		}
		require.NoError(t, json.Unmarshal(wStudGetAssign.Body.Bytes(), &studAssignDetail))
		assert.Equal(t, 1, studAssignDetail.VersionNumber)
		assert.Equal(t, "Template Hipertrofia AB", studAssignDetail.TemplateTitle)
		require.Len(t, studAssignDetail.SnapshotStructure.Sessions, 1)
		assert.Equal(t, 4, studAssignDetail.SnapshotStructure.Sessions[0].Exercises[0].Sets)

		// Aluno consegue obter URL assinada de demonstração de mídia do catálogo referenciada na ficha
		wStudSignedMedia := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/exercises/"+orgACustom.ID+"/media/"+mediaReq.MediaID+"/signed-url", builderStudToken, nil)
		require.Equal(t, http.StatusOK, wStudSignedMedia.Code, wStudSignedMedia.Body.String())
		assert.Contains(t, wStudSignedMedia.Body.String(), mediaReq.StorageKey)

		// 12.6 Clonagem cria template independente mantendo sessões e referências
		wClone := doJSONRequest(t, router, http.MethodPost, "/v1/workout-templates/"+tplOut.ID+"/clone", trainerAToken, map[string]string{
			"title": "Hipertrofia AB Feminino",
		})
		require.Equal(t, http.StatusCreated, wClone.Code, wClone.Body.String())
		var clonedOut struct {
			ID                   string  `json:"id"`
			ClonedFromTemplateID *string `json:"cloned_from_template_id"`
			LatestVersionNumber  int     `json:"latest_version_number"`
			SessionCount         int     `json:"session_count"`
		}
		require.NoError(t, json.Unmarshal(wClone.Body.Bytes(), &clonedOut))
		assert.NotEqual(t, tplOut.ID, clonedOut.ID)
		require.NotNil(t, clonedOut.ClonedFromTemplateID)
		assert.Equal(t, tplOut.ID, *clonedOut.ClonedFromTemplateID)
		assert.Equal(t, 0, clonedOut.LatestVersionNumber)
		assert.Equal(t, 2, clonedOut.SessionCount)

		// 12.7 RBAC & Multi-Tenancy: estudante não cria template; Treinador B, aluno ENDED e aluno Org B bloqueados
		wStudCreateTpl := doJSONRequest(t, router, http.MethodPost, "/v1/workout-templates", builderStudToken, map[string]any{
			"title":    "Template Proibido",
			"sessions": []any{},
		})
		assert.Equal(t, http.StatusForbidden, wStudCreateTpl.Code)

		wTrainerBGetTpl := doJSONRequest(t, router, http.MethodGet, "/v1/workout-templates/"+tplOut.ID, trainerBToken, nil)
		assert.Equal(t, http.StatusForbidden, wTrainerBGetTpl.Code)

		wTrainerBGetAssign := doJSONRequest(t, router, http.MethodGet, "/v1/workout-assignments/"+assignOut.ID, trainerBToken, nil)
		assert.Equal(t, http.StatusForbidden, wTrainerBGetAssign.Code)

		noCPFToken, _ := loginAndGetTokens(t, router, "nocpf@fit.test", "NoCPFPass!2026")
		wEndedAssign := doJSONRequest(t, router, http.MethodGet, "/v1/workout-assignments/"+assignOut.ID, noCPFToken, nil)
		assert.Equal(t, http.StatusForbidden, wEndedAssign.Code)

		otherStudToken, _ := loginAndGetTokens(t, router, "aluno.orgb@fit.test", "OrgBPass!2026")
		wOtherStudAssign := doJSONRequest(t, router, http.MethodGet, "/v1/workout-assignments/"+assignOut.ID, otherStudToken, nil)
		assert.Equal(t, http.StatusForbidden, wOtherStudAssign.Code)
	})

	// 13. Fase 6 — Experiência do Aluno (Treino do Dia, Execução Idempotente, Séries, Feedback e Anti-BOLA)
	t.Run("Fase 6 - Experiencia do Aluno Execucao Idempotente Series Feedback e Anti-BOLA", func(t *testing.T) {
		wStudExecCreate := doJSONRequest(t, router, http.MethodPost, "/v1/students", trainerAToken, map[string]string{
			"email":     "exec.aluno@fit.test",
			"full_name": "Aluno Execucao Org A",
			"password":  "ExecPass!2026",
		})
		require.Equal(t, http.StatusCreated, wStudExecCreate.Code, wStudExecCreate.Body.String())
		var execStud struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wStudExecCreate.Body.Bytes(), &execStud))
		execStudToken, _ := loginAndGetTokens(t, router, "exec.aluno@fit.test", "ExecPass!2026")

		wSearchCat := doJSONRequest(t, router, http.MethodGet, "/v1/catalog/exercises?q=Supino+Reto", trainerAToken, nil)
		require.Equal(t, http.StatusOK, wSearchCat.Code)
		var catOut struct {
			Items []struct {
				ID string `json:"id"`
			} `json:"items"`
		}
		require.NoError(t, json.Unmarshal(wSearchCat.Body.Bytes(), &catOut))
		require.NotEmpty(t, catOut.Items)
		supinoID := catOut.Items[0].ID

		todayWeekday := int(time.Now().UTC().Weekday())
		wExecTpl := doJSONRequest(t, router, http.MethodPost, "/v1/workout-templates", trainerAToken, map[string]any{
			"title": "Treino Execucao Diaria",
			"goal":  "Hipertrofia",
			"sessions": []map[string]any{
				{
					"title":       "Treino A do Dia",
					"day_of_week": todayWeekday,
					"exercises": []map[string]any{
						{
							"catalog_exercise_id": supinoID,
							"sets":                3,
							"reps":                "10",
							"rest_seconds":        60,
						},
					},
				},
			},
		})
		require.Equal(t, http.StatusCreated, wExecTpl.Code, wExecTpl.Body.String())
		var tplCreated struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wExecTpl.Body.Bytes(), &tplCreated))

		wAssignExec := doJSONRequest(t, router, http.MethodPost, "/v1/workout-templates/"+tplCreated.ID+"/assign", trainerAToken, map[string]any{
			"student_id": execStud.ID,
			"notes":      "Execucao Fase 6",
		})
		require.Equal(t, http.StatusCreated, wAssignExec.Code, wAssignExec.Body.String())
		var assignExec struct {
			ID string `json:"id"`
		}
		require.NoError(t, json.Unmarshal(wAssignExec.Body.Bytes(), &assignExec))

		// 13.1 Trainer não acessa /v1/student/today; aluno ativo enxerga sugestão do dia
		wTrainerToday := doJSONRequest(t, router, http.MethodGet, "/v1/student/today", trainerAToken, nil)
		assert.Equal(t, http.StatusForbidden, wTrainerToday.Code)

		wStudToday := doJSONRequest(t, router, http.MethodGet, "/v1/student/today", execStudToken, nil)
		require.Equal(t, http.StatusOK, wStudToday.Code, wStudToday.Body.String())
		var todayOut struct {
			StudentID        string `json:"student_id"`
			SuggestedWorkout *struct {
				AssignmentID  string `json:"assignment_id"`
				SessionID     string `json:"session_id"`
				SessionTitle  string `json:"session_title"`
				ExactDayMatch bool   `json:"exact_day_match"`
				Exercises     []struct {
					ID   string `json:"id"`
					Name string `json:"name"`
				} `json:"exercises"`
			} `json:"suggested_workout"`
		}
		require.NoError(t, json.Unmarshal(wStudToday.Body.Bytes(), &todayOut))
		assert.Equal(t, execStud.ID, todayOut.StudentID)
		require.NotNil(t, todayOut.SuggestedWorkout)
		assert.Equal(t, assignExec.ID, todayOut.SuggestedWorkout.AssignmentID)
		assert.Equal(t, "Treino A do Dia", todayOut.SuggestedWorkout.SessionTitle)
		assert.True(t, todayOut.SuggestedWorkout.ExactDayMatch)
		require.Len(t, todayOut.SuggestedWorkout.Exercises, 1)
		sessID := todayOut.SuggestedWorkout.SessionID
		exID := todayOut.SuggestedWorkout.Exercises[0].ID

		// 13.2 Registro de execução idempotente (201 na criação, 200 no replay sem duplicar)
		idemKey := uuid.NewString()
		started := time.Now().UTC().Add(-35 * time.Minute)
		finished := time.Now().UTC()
		execPayload := map[string]any{
			"assignment_id":          assignExec.ID,
			"client_idempotency_key": idemKey,
			"session_id":             sessID,
			"session_title":          "Treino A do Dia",
			"day_index":              todayWeekday,
			"started_at":             started.Format(time.RFC3339),
			"finished_at":            finished.Format(time.RFC3339),
			"rpe":                    8,
			"notes":                  "Boa cadência",
			"set_logs": []map[string]any{
				{
					"exercise_id": exID,
					"set_number":  1,
					"reps_done":   10,
					"load_kg":     60,
					"completed":   true,
				},
				{
					"exercise_id": exID,
					"set_number":  2,
					"reps_done":   8,
					"load_kg":     65,
					"completed":   true,
				},
			},
			"feedback": map[string]any{
				"difficulty_rating": 4,
				"comment":           "Carga adequada",
			},
		}

		wExec1 := doJSONRequest(t, router, http.MethodPost, "/v1/student/executions", execStudToken, execPayload)
		require.Equal(t, http.StatusCreated, wExec1.Code, wExec1.Body.String())
		var recOut1 struct {
			IdempotentReplay bool `json:"idempotent_replay"`
			Execution        struct {
				ID            string  `json:"id"`
				TotalVolumeKg float64 `json:"total_volume_kg"`
			} `json:"execution"`
		}
		require.NoError(t, json.Unmarshal(wExec1.Body.Bytes(), &recOut1))
		assert.False(t, recOut1.IdempotentReplay)
		assert.InDelta(t, 1120.0, recOut1.Execution.TotalVolumeKg, 0.01)

		// Retry com a mesma client_idempotency_key retorna 200 idempotent_replay=true sem duplicar linhas
		wExec2 := doJSONRequest(t, router, http.MethodPost, "/v1/student/executions", execStudToken, execPayload)
		require.Equal(t, http.StatusOK, wExec2.Code, wExec2.Body.String())
		var recOut2 struct {
			IdempotentReplay bool `json:"idempotent_replay"`
			Execution        struct {
				ID string `json:"id"`
			} `json:"execution"`
		}
		require.NoError(t, json.Unmarshal(wExec2.Body.Bytes(), &recOut2))
		assert.True(t, recOut2.IdempotentReplay)
		assert.Equal(t, recOut1.Execution.ID, recOut2.Execution.ID)

		var execCount int
		require.NoError(t, db.QueryRow(`SELECT COUNT(*) FROM executed_workout_sessions WHERE client_idempotency_key = $1`, idemKey).Scan(&execCount))
		assert.Equal(t, 1, execCount)

		var setCount int
		require.NoError(t, db.QueryRow(`SELECT COUNT(*) FROM set_logs WHERE executed_session_id = $1`, recOut1.Execution.ID).Scan(&setCount))
		assert.Equal(t, 2, setCount)

		// 13.3 Atualização de feedback pós-treino
		wFeedback := doJSONRequest(t, router, http.MethodPost, "/v1/student/executions/"+recOut1.Execution.ID+"/feedback", execStudToken, map[string]any{
			"difficulty_rating": 5,
			"comment":           "Última série bem exigente",
		})
		require.Equal(t, http.StatusOK, wFeedback.Code, wFeedback.Body.String())
		assert.Contains(t, wFeedback.Body.String(), `"difficulty_rating":5`)

		// 13.4 Anti-BOLA: outro aluno e vínculo ENDED bloqueados; Treinador A lê histórico do aluno; Treinador B bloqueado
		otherStudToken, _ := loginAndGetTokens(t, router, "aluno.orgb@fit.test", "OrgBPass!2026")
		wOtherSubmit := doJSONRequest(t, router, http.MethodPost, "/v1/student/executions", otherStudToken, map[string]any{
			"assignment_id":          assignExec.ID,
			"client_idempotency_key": uuid.NewString(),
			"day_index":              todayWeekday,
		})
		assert.Equal(t, http.StatusForbidden, wOtherSubmit.Code)

		wOtherRead := doJSONRequest(t, router, http.MethodGet, "/v1/student/executions/"+recOut1.Execution.ID, otherStudToken, nil)
		assert.Equal(t, http.StatusForbidden, wOtherRead.Code)

		noCPFToken, _ := loginAndGetTokens(t, router, "nocpf@fit.test", "NoCPFPass!2026")
		wEndedRead := doJSONRequest(t, router, http.MethodGet, "/v1/student/executions/"+recOut1.Execution.ID, noCPFToken, nil)
		assert.Equal(t, http.StatusForbidden, wEndedRead.Code)

		wTrainerAList := doJSONRequest(t, router, http.MethodGet, "/v1/student/executions?student_id="+execStud.ID, trainerAToken, nil)
		require.Equal(t, http.StatusOK, wTrainerAList.Code, wTrainerAList.Body.String())
		assert.Contains(t, wTrainerAList.Body.String(), recOut1.Execution.ID)
		assert.Contains(t, wTrainerAList.Body.String(), "Última série bem exigente")

		wTrainerBList := doJSONRequest(t, router, http.MethodGet, "/v1/student/executions?student_id="+execStud.ID, trainerBToken, nil)
		assert.Equal(t, http.StatusForbidden, wTrainerBList.Code)

		wTrainerBGet := doJSONRequest(t, router, http.MethodGet, "/v1/student/executions/"+recOut1.Execution.ID, trainerBToken, nil)
		assert.Equal(t, http.StatusForbidden, wTrainerBGet.Code)
	})

	t.Run("14. Fase 7 - Avaliacoes Flexiveis Evolucao PRs Painel do Trainer e Anti-BOLA", func(t *testing.T) {
		trainerAToken, _ := loginAndGetTokens(t, router, "trainera@fit.test", "TrainerPass!2026")
		trainerBToken, _ := loginAndGetTokens(t, router, "trainerb@fit.test", "TrainerBPass!2026")
		execStudToken, _ := loginAndGetTokens(t, router, "aluno.exec@fit.test", "ExecPass!2026")
		otherStudToken, _ := loginAndGetTokens(t, router, "aluno.orgb@fit.test", "OrgBPass!2026")
		noCPFToken, _ := loginAndGetTokens(t, router, "nocpf@fit.test", "NoCPFPass!2026")

		wStudMe := doJSONRequest(t, router, http.MethodGet, "/v1/evolution/me", execStudToken, nil)
		require.Equal(t, http.StatusOK, wStudMe.Code, wStudMe.Body.String())
		var meInitial struct {
			StudentID string `json:"student_id"`
		}
		require.NoError(t, json.Unmarshal(wStudMe.Body.Bytes(), &meInitial))
		require.NotEmpty(t, meInitial.StudentID)

		// 14.1 Avaliação vazia deve falhar com 400
		wEmptyAssess := doJSONRequest(t, router, http.MethodPost, "/v1/students/"+meInitial.StudentID+"/assessments", trainerAToken, map[string]any{
			"method": "TAPE_MEASURE",
		})
		assert.Equal(t, http.StatusBadRequest, wEmptyAssess.Code)

		// 14.2 Avaliação parcial flexível (apenas cintura + % gordura + nota criptografada, sem altura) funciona
		wAssess1 := doJSONRequest(t, router, http.MethodPost, "/v1/students/"+meInitial.StudentID+"/assessments", trainerAToken, map[string]any{
			"assessed_on":  time.Now().UTC().AddDate(0, 0, -7).Format("2006-01-02"),
			"method":       "TAPE_MEASURE",
			"body_fat_pct": 16.4,
			"notes":        "Sem dor lombar; medida inicial de cintura",
			"measurements": []map[string]any{
				{"site": "waist", "value_cm": 86.0},
			},
		})
		require.Equal(t, http.StatusCreated, wAssess1.Code, wAssess1.Body.String())

		// Verifica no banco que notes_encrypted não guarda texto puro
		var rawNotesEnc string
		require.NoError(t, db.QueryRow(`SELECT COALESCE(notes_encrypted, '') FROM physical_assessments WHERE student_id = $1 ORDER BY created_at DESC LIMIT 1`, meInitial.StudentID).Scan(&rawNotesEnc))
		assert.NotEmpty(t, rawNotesEnc)
		assert.NotContains(t, rawNotesEnc, "Sem dor lombar")

		// 14.3 Segunda avaliação parcial (peso + altura) calcula IMC numérico e sincroniza weight_entries
		wAssess2 := doJSONRequest(t, router, http.MethodPost, "/v1/students/"+meInitial.StudentID+"/assessments", trainerAToken, map[string]any{
			"assessed_on": time.Now().UTC().Format("2006-01-02"),
			"method":      "BIOIMPEDANCE",
			"weight_kg":   80.0,
			"height_cm":   180.0,
			"measurements": []map[string]any{
				{"site": "waist", "value_cm": 84.5},
				{"site": "chest", "value_cm": 103.0},
			},
		})
		require.Equal(t, http.StatusCreated, wAssess2.Code, wAssess2.Body.String())
		assert.Contains(t, wAssess2.Body.String(), `"bmi":24.69`)

		// Aluno registra pesagem rápida avulsa
		wSelfWeight := doJSONRequest(t, router, http.MethodPost, "/v1/weight-entries", execStudToken, map[string]any{
			"weight_kg":   79.4,
			"recorded_at": time.Now().UTC().Add(1 * time.Second).Format(time.RFC3339),
		})
		require.Equal(t, http.StatusCreated, wSelfWeight.Code, wSelfWeight.Body.String())

		// 14.4 Evolução completa consolida peso, composição, medidas, frequência/volume semanal, PRs e disclaimer não-clínico
		wEvo := doJSONRequest(t, router, http.MethodGet, "/v1/evolution/me", execStudToken, nil)
		require.Equal(t, http.StatusOK, wEvo.Code, wEvo.Body.String())
		var evoOut struct {
			Disclaimer string `json:"disclaimer"`
			Summary    struct {
				LatestWeightKg   *float64 `json:"latest_weight_kg"`
				WeightDeltaKg    *float64 `json:"weight_delta_kg"`
				LatestBMI        *float64 `json:"latest_bmi"`
				TotalAssessments int      `json:"total_assessments"`
			} `json:"summary"`
			WeightSeries      []any `json:"weight_series"`
			MeasurementSeries []struct {
				Site string `json:"site"`
			} `json:"measurement_series"`
			WeeklyActivity  []any `json:"weekly_activity"`
			PersonalRecords []struct {
				ExerciseName string  `json:"exercise_name"`
				MaxLoadKg    float64 `json:"max_load_kg"`
			} `json:"personal_records"`
		}
		require.NoError(t, json.Unmarshal(wEvo.Body.Bytes(), &evoOut))
		assert.Contains(t, evoOut.Disclaimer, "não constituem diagnóstico clínico")
		assert.Equal(t, 2, evoOut.Summary.TotalAssessments)
		require.NotNil(t, evoOut.Summary.LatestWeightKg)
		assert.InDelta(t, 79.4, *evoOut.Summary.LatestWeightKg, 0.01)
		require.NotNil(t, evoOut.Summary.WeightDeltaKg)
		assert.InDelta(t, -0.6, *evoOut.Summary.WeightDeltaKg, 0.01)
		assert.Len(t, evoOut.WeightSeries, 2)
		assert.NotEmpty(t, evoOut.MeasurementSeries)
		assert.NotEmpty(t, evoOut.WeeklyActivity)
		require.NotEmpty(t, evoOut.PersonalRecords)
		assert.InDelta(t, 65.0, evoOut.PersonalRecords[0].MaxLoadKg, 0.01)

		// 14.5 Painel Operacional do Trainer A exibe KPIs reais e feedbacks; Aluno é bloqueado (403)
		wStudDash := doJSONRequest(t, router, http.MethodGet, "/v1/dashboard/trainer", execStudToken, nil)
		assert.Equal(t, http.StatusForbidden, wStudDash.Code)

		wTrainerADash := doJSONRequest(t, router, http.MethodGet, "/v1/dashboard/trainer", trainerAToken, nil)
		require.Equal(t, http.StatusOK, wTrainerADash.Code, wTrainerADash.Body.String())
		var trainerDash struct {
			TotalStudents     int `json:"total_students"`
			ActiveStudents14d int `json:"active_students_14d"`
			ExecutionsLast7d  int `json:"executions_last_7d"`
			RecentFeedbacks   []struct {
				StudentName string `json:"student_name"`
				Comment     string `json:"comment"`
			} `json:"recent_feedbacks"`
		}
		require.NoError(t, json.Unmarshal(wTrainerADash.Body.Bytes(), &trainerDash))
		assert.GreaterOrEqual(t, trainerDash.TotalStudents, 1)
		assert.GreaterOrEqual(t, trainerDash.ActiveStudents14d, 1)
		assert.GreaterOrEqual(t, trainerDash.ExecutionsLast7d, 1)
		assert.NotEmpty(t, trainerDash.RecentFeedbacks)
		assert.NotContains(t, wTrainerADash.Body.String(), "Aluno Org B")

		// 14.6 Anti-BOLA estrito: outro aluno, aluno ENDED e Treinador B bloqueados
		wOtherEvo := doJSONRequest(t, router, http.MethodGet, "/v1/students/"+meInitial.StudentID+"/evolution", otherStudToken, nil)
		assert.Equal(t, http.StatusForbidden, wOtherEvo.Code)

		wEndedEvo := doJSONRequest(t, router, http.MethodGet, "/v1/students/"+meInitial.StudentID+"/evolution", noCPFToken, nil)
		assert.Equal(t, http.StatusForbidden, wEndedEvo.Code)

		wTrainerBEvo := doJSONRequest(t, router, http.MethodGet, "/v1/students/"+meInitial.StudentID+"/evolution", trainerBToken, nil)
		assert.Equal(t, http.StatusForbidden, wTrainerBEvo.Code)

		wTrainerBAssess := doJSONRequest(t, router, http.MethodPost, "/v1/students/"+meInitial.StudentID+"/assessments", trainerBToken, map[string]any{
			"weight_kg": 77.0,
		})
		assert.Equal(t, http.StatusForbidden, wTrainerBAssess.Code)
	})
}
