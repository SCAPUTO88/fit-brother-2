package middleware_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/rs/zerolog"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/SCAPUTO88/fit-brother/internal/adapters/http/middleware"
)

func TestRequestIDGenerationAndSanitization(t *testing.T) {
	gin.SetMode(gin.TestMode)

	r := gin.New()
	r.Use(middleware.RequestID())
	r.GET("/ping", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{"request_id": middleware.GetRequestID(c)})
	})

	t.Run("Gera UUID quando header nao e enviado", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/ping", nil)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)

		assert.Equal(t, http.StatusOK, w.Code)
		headerID := w.Header().Get(middleware.RequestIDHeader)
		assert.NotEmpty(t, headerID)
		assert.Contains(t, w.Body.String(), headerID)
	})

	t.Run("Propaga header X-Request-Id valido", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/ping", nil)
		req.Header.Set(middleware.RequestIDHeader, "trace-staging_01.abc")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)

		assert.Equal(t, http.StatusOK, w.Code)
		assert.Equal(t, "trace-staging_01.abc", w.Header().Get(middleware.RequestIDHeader))
	})

	t.Run("Descarta X-Request-Id com caracteres inseguros contra log injection", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/ping", nil)
		req.Header.Set(middleware.RequestIDHeader, "bad\nid\r\nfake=true")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)

		assert.Equal(t, http.StatusOK, w.Code)
		headerID := w.Header().Get(middleware.RequestIDHeader)
		assert.NotEmpty(t, headerID)
		assert.NotContains(t, headerID, "\n")
		assert.NotContains(t, headerID, "\r")
		assert.NotContains(t, headerID, "bad")
	})
}

func TestRequestLoggerRedactsQuerySecretsAndHeaders(t *testing.T) {
	gin.SetMode(gin.TestMode)

	var buf bytes.Buffer
	testLogger := zerolog.New(&buf)

	r := gin.New()
	r.Use(middleware.RequestID())
	r.Use(middleware.RequestLoggerWithLogger(testLogger))
	r.GET("/v1/storage/local/:key", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{"ok": true})
	})

	req := httptest.NewRequest(http.MethodGet, "/v1/storage/local/video123?sig=super_secret_sig&token=jwt_secret_value&email=aluno@teste.com", nil)
	req.Header.Set("Authorization", "Bearer top_secret_bearer_token")
	req.Header.Set("Cookie", "fitbrother_access_token=secret_cookie_jwt")
	req.Header.Set(middleware.RequestIDHeader, "req-sec-01")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	assert.Equal(t, http.StatusOK, w.Code)
	logged := buf.String()
	assert.NotEmpty(t, logged)
	assert.Contains(t, logged, "req-sec-01")
	assert.Contains(t, logged, "/v1/storage/local/:key")

	// Nenhum segredo, query parameter ou header sensivel pode aparecer no log
	assert.NotContains(t, logged, "super_secret_sig")
	assert.NotContains(t, logged, "jwt_secret_value")
	assert.NotContains(t, logged, "aluno@teste.com")
	assert.NotContains(t, logged, "top_secret_bearer_token")
	assert.NotContains(t, logged, "secret_cookie_jwt")

	var parsed map[string]any
	require.NoError(t, json.Unmarshal([]byte(strings.TrimSpace(logged)), &parsed))
	assert.Equal(t, "http_request", parsed["message"])
	assert.Equal(t, float64(http.StatusOK), parsed["status"])
}

func TestMetricsCollectorConcurrencyAndSnapshot(t *testing.T) {
	gin.SetMode(gin.TestMode)
	collector := middleware.NewMetricsCollector()

	r := gin.New()
	r.Use(collector.Middleware())
	r.GET("/v1/health", func(c *gin.Context) { c.Status(http.StatusOK) })
	r.GET("/v1/fail-client", func(c *gin.Context) { c.Status(http.StatusBadRequest) })
	r.GET("/v1/fail-server", func(c *gin.Context) { c.Status(http.StatusServiceUnavailable) })

	var wg sync.WaitGroup
	for i := 0; i < 20; i++ {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			path := "/v1/health"
			switch idx % 4 {
			case 1:
				path = "/v1/fail-client"
			case 2:
				path = "/v1/fail-server"
			case 3:
				path = "/v1/not-found-" + strings.Repeat("x", idx%3+1)
			}
			req := httptest.NewRequest(http.MethodGet, path, nil)
			w := httptest.NewRecorder()
			r.ServeHTTP(w, req)
		}(i)
	}
	wg.Wait()

	snap := collector.Snapshot("staging", "up")
	assert.Equal(t, "fit-brother-api", snap.Service)
	assert.Equal(t, "staging", snap.Env)
	assert.Equal(t, "up", snap.Database)
	assert.Equal(t, int64(0), snap.InFlight)
	assert.Equal(t, int64(20), snap.RequestsTotal)
	assert.Equal(t, int64(5), snap.Status2xx)
	assert.Equal(t, int64(10), snap.Status4xx)
	assert.Equal(t, int64(5), snap.Status5xx)
	assert.Equal(t, int64(5), snap.Routes["GET /v1/health"])
	assert.Equal(t, int64(5), snap.Routes["UNMATCHED"])
}
