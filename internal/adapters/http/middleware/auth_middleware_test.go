package middleware_test

import (
	"context"
	"crypto/rand"
	"crypto/rsa"
	"crypto/x509"
	"encoding/pem"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/SCAPUTO88/fit-brother/internal/adapters/http/middleware"
	"github.com/SCAPUTO88/fit-brother/internal/infrastructure/jwt"
)

type stubUserStatusChecker struct {
	active bool
	err    error
}

func (s *stubUserStatusChecker) IsUserActive(context.Context, uuid.UUID) (bool, error) {
	return s.active, s.err
}

func newTestJWTService(t *testing.T) *jwt.Service {
	t.Helper()
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	require.NoError(t, err)
	privPEM := pem.EncodeToMemory(&pem.Block{Type: "RSA PRIVATE KEY", Bytes: x509.MarshalPKCS1PrivateKey(key)})
	pubDER, err := x509.MarshalPKIXPublicKey(&key.PublicKey)
	require.NoError(t, err)
	pubPEM := pem.EncodeToMemory(&pem.Block{Type: "PUBLIC KEY", Bytes: pubDER})

	svc, err := jwt.NewServiceFromPEM(string(privPEM), string(pubPEM), "fit-brother-test")
	require.NoError(t, err)
	return svc
}

func TestRequireAuthAndSecurityHeaders(t *testing.T) {
	gin.SetMode(gin.TestMode)
	jwtSvc := newTestJWTService(t)
	userID := uuid.New()
	token, err := jwtSvc.GenerateAccessToken(userID, "TRAINER", uuid.NewString(), 15*time.Minute)
	require.NoError(t, err)

	t.Run("Deve bloquear usuario inativo ou excluido mesmo com JWT valido", func(t *testing.T) {
		r := gin.New()
		r.Use(middleware.SecurityHeaders())
		r.GET("/protected", middleware.RequireAuth(jwtSvc, &stubUserStatusChecker{active: false}), func(c *gin.Context) {
			c.Status(http.StatusOK)
		})

		req := httptest.NewRequest(http.MethodGet, "/protected", nil)
		req.Header.Set("Authorization", "Bearer "+token)
		w := httptest.NewRecorder()

		r.ServeHTTP(w, req)

		assert.Equal(t, http.StatusUnauthorized, w.Code)
		assert.Equal(t, "nosniff", w.Header().Get("X-Content-Type-Options"))
		assert.Equal(t, "DENY", w.Header().Get("X-Frame-Options"))
		assert.Equal(t, "strict-origin-when-cross-origin", w.Header().Get("Referrer-Policy"))
	})

	t.Run("Deve retornar 500 se consulta de status falhar", func(t *testing.T) {
		r := gin.New()
		r.GET("/protected", middleware.RequireAuth(jwtSvc, &stubUserStatusChecker{err: errors.New("db down")}), func(c *gin.Context) {
			c.Status(http.StatusOK)
		})

		req := httptest.NewRequest(http.MethodGet, "/protected", nil)
		req.Header.Set("Authorization", "Bearer "+token)
		w := httptest.NewRecorder()

		r.ServeHTTP(w, req)
		assert.Equal(t, http.StatusInternalServerError, w.Code)
		assert.NotContains(t, w.Body.String(), "db down")
	})

	t.Run("Deve liberar usuario ativo com claims no contexto", func(t *testing.T) {
		r := gin.New()
		r.GET("/protected", middleware.RequireAuth(jwtSvc, &stubUserStatusChecker{active: true}), func(c *gin.Context) {
			claims, ok := middleware.GetClaims(c)
			require.True(t, ok)
			c.JSON(http.StatusOK, gin.H{"user_id": claims.UserID.String()})
		})

		req := httptest.NewRequest(http.MethodGet, "/protected", nil)
		req.Header.Set("Authorization", "Bearer "+token)
		w := httptest.NewRecorder()

		r.ServeHTTP(w, req)
		assert.Equal(t, http.StatusOK, w.Code)
		assert.Contains(t, w.Body.String(), userID.String())
	})

	t.Run("Deve autenticar usuario ativo via cookie HttpOnly", func(t *testing.T) {
		r := gin.New()
		r.GET("/protected", middleware.RequireAuth(jwtSvc, &stubUserStatusChecker{active: true}), func(c *gin.Context) {
			claims, ok := middleware.GetClaims(c)
			require.True(t, ok)
			c.JSON(http.StatusOK, gin.H{"user_id": claims.UserID.String()})
		})

		req := httptest.NewRequest(http.MethodGet, "/protected", nil)
		req.AddCookie(&http.Cookie{Name: middleware.AccessCookieName, Value: token})
		w := httptest.NewRecorder()

		r.ServeHTTP(w, req)
		assert.Equal(t, http.StatusOK, w.Code)
		assert.Contains(t, w.Body.String(), userID.String())
	})
}

func TestSecurityHeadersWithConfigAndRequireRole(t *testing.T) {
	gin.SetMode(gin.TestMode)
	jwtSvc := newTestJWTService(t)
	trainerToken, err := jwtSvc.GenerateAccessToken(uuid.New(), "TRAINER", uuid.NewString(), 15*time.Minute)
	require.NoError(t, err)
	studentToken, err := jwtSvc.GenerateAccessToken(uuid.New(), "STUDENT", uuid.NewString(), 15*time.Minute)
	require.NoError(t, err)

	r := gin.New()
	r.Use(middleware.SecurityHeadersWithConfig(true))
	r.POST("/v1/auth/login", func(c *gin.Context) {
		c.Status(http.StatusOK)
	})
	r.GET("/v1/admin/metrics",
		middleware.RequireAuth(jwtSvc, &stubUserStatusChecker{active: true}),
		middleware.RequireRole("TRAINER"),
		func(c *gin.Context) {
			c.Status(http.StatusOK)
		},
	)

	// Verifica HSTS, Permissions-Policy e Cache-Control: no-store em rota sensivel
	reqLogin := httptest.NewRequest(http.MethodPost, "/v1/auth/login", nil)
	wLogin := httptest.NewRecorder()
	r.ServeHTTP(wLogin, reqLogin)
	assert.Equal(t, http.StatusOK, wLogin.Code)
	assert.Equal(t, "max-age=31536000; includeSubDomains", wLogin.Header().Get("Strict-Transport-Security"))
	assert.Equal(t, "camera=(), microphone=(), geolocation=()", wLogin.Header().Get("Permissions-Policy"))
	assert.Equal(t, "default-src 'none'; frame-ancestors 'none'", wLogin.Header().Get("Content-Security-Policy"))
	assert.Equal(t, "no-store", wLogin.Header().Get("Cache-Control"))
	assert.Equal(t, "no-cache", wLogin.Header().Get("Pragma"))

	// Aluno deve receber 403 em rota restrita a TRAINER
	reqStudent := httptest.NewRequest(http.MethodGet, "/v1/admin/metrics", nil)
	reqStudent.Header.Set("Authorization", "Bearer "+studentToken)
	wStudent := httptest.NewRecorder()
	r.ServeHTTP(wStudent, reqStudent)
	assert.Equal(t, http.StatusForbidden, wStudent.Code)

	// Treinador deve receber 200
	reqTrainer := httptest.NewRequest(http.MethodGet, "/v1/admin/metrics", nil)
	reqTrainer.Header.Set("Authorization", "Bearer "+trainerToken)
	wTrainer := httptest.NewRecorder()
	r.ServeHTTP(wTrainer, reqTrainer)
	assert.Equal(t, http.StatusOK, wTrainer.Code)
}
