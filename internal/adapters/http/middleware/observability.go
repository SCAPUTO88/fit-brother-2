package middleware

import (
	"maps"
	"net/http"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/rs/zerolog"
	"github.com/rs/zerolog/log"
)

const (
	RequestIDHeader     = "X-Request-Id"
	requestIDContextKey = "x-request-id"
	maxTrackedRoutes    = 128
)

// RequestID garante que toda requisição receba um identificador de correlação seguro
// (reutilizando apenas IDs ASCII curtos livres de quebras de linha para evitar log injection).
func RequestID() gin.HandlerFunc {
	return func(c *gin.Context) {
		reqID := sanitizeRequestID(c.GetHeader(RequestIDHeader))
		if reqID == "" {
			reqID = uuid.NewString()
		}

		c.Set(requestIDContextKey, reqID)
		c.Writer.Header().Set(RequestIDHeader, reqID)
		c.Next()
	}
}

func GetRequestID(c *gin.Context) string {
	if val, exists := c.Get(requestIDContextKey); exists {
		if reqID, ok := val.(string); ok && reqID != "" {
			return reqID
		}
	}
	return ""
}

func sanitizeRequestID(raw string) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" || len(trimmed) > 64 {
		return ""
	}
	for i := 0; i < len(trimmed); i++ {
		ch := trimmed[i]
		isAlphaNum := (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9')
		if !isAlphaNum && ch != '-' && ch != '_' && ch != '.' {
			return ""
		}
	}
	return trimmed
}

func sanitizeLogPath(raw string) string {
	cleaned := strings.NewReplacer("\r", "", "\n", "", "\t", "").Replace(raw)
	if len(cleaned) > 160 {
		return cleaned[:160]
	}
	return cleaned
}

// RequestLogger registra eventos HTTP estruturados via zerolog sem PII, query strings,
// headers de autorização, cookies ou corpos de requisição.
func RequestLogger() gin.HandlerFunc {
	return requestLoggerWithSupplier(func() zerolog.Logger {
		return log.Logger
	})
}

// RequestLoggerWithLogger permite injetar um logger dedicado em testes automatizados.
func RequestLoggerWithLogger(l zerolog.Logger) gin.HandlerFunc {
	return requestLoggerWithSupplier(func() zerolog.Logger {
		return l
	})
}

func requestLoggerWithSupplier(loggerSupplier func() zerolog.Logger) gin.HandlerFunc {
	return func(c *gin.Context) {
		start := time.Now()
		c.Next()

		latencyMS := time.Since(start).Milliseconds()
		status := c.Writer.Status()
		bytesOut := c.Writer.Size()
		if bytesOut < 0 {
			bytesOut = 0
		}

		route := c.FullPath()
		if route == "" {
			route = sanitizeLogPath(c.Request.URL.Path)
		}

		reqID := GetRequestID(c)
		clientIP := strings.TrimSpace(c.ClientIP())
		if clientIP == "::1" {
			clientIP = "127.0.0.1"
		}

		l := loggerSupplier()
		var event *zerolog.Event
		switch {
		case status >= http.StatusInternalServerError:
			event = l.Error()
		case status >= http.StatusBadRequest:
			event = l.Warn()
		default:
			event = l.Info()
		}

		event.
			Str("request_id", reqID).
			Str("method", c.Request.Method).
			Str("route", route).
			Int("status", status).
			Int64("latency_ms", latencyMS).
			Int("bytes_out", bytesOut).
			Str("client_ip", clientIP).
			Msg("http_request")
	}
}

type MetricsSnapshot struct {
	Service       string           `json:"service"`
	Env           string           `json:"env"`
	Database      string           `json:"database"`
	UptimeSeconds int64            `json:"uptime_seconds"`
	InFlight      int64            `json:"in_flight"`
	RequestsTotal int64            `json:"requests_total"`
	Status2xx     int64            `json:"status_2xx"`
	Status4xx     int64            `json:"status_4xx"`
	Status5xx     int64            `json:"status_5xx"`
	AvgLatencyMS  float64          `json:"avg_latency_ms"`
	Routes        map[string]int64 `json:"routes"`
}

// MetricsCollector coleta métricas operacionais em memória sem expor PII nem exigir Redis/Prometheus externo.
type MetricsCollector struct {
	startedAt      time.Time
	inFlight       atomic.Int64
	requestsTotal  atomic.Int64
	status2xx      atomic.Int64
	status4xx      atomic.Int64
	status5xx      atomic.Int64
	totalLatencyMS atomic.Int64

	mu          sync.RWMutex
	routeCounts map[string]int64
}

func NewMetricsCollector() *MetricsCollector {
	return &MetricsCollector{
		startedAt:   time.Now().UTC(),
		routeCounts: make(map[string]int64),
	}
}

func (m *MetricsCollector) Middleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		m.inFlight.Add(1)
		start := time.Now()
		defer m.inFlight.Add(-1)

		c.Next()

		latencyMS := time.Since(start).Milliseconds()
		status := c.Writer.Status()

		m.requestsTotal.Add(1)
		m.totalLatencyMS.Add(latencyMS)

		switch {
		case status >= 200 && status < 300:
			m.status2xx.Add(1)
		case status >= 400 && status < 500:
			m.status4xx.Add(1)
		case status >= 500:
			m.status5xx.Add(1)
		}

		routeKey := c.FullPath()
		if routeKey == "" {
			routeKey = "UNMATCHED"
		} else {
			routeKey = c.Request.Method + " " + routeKey
		}

		m.mu.Lock()
		if _, exists := m.routeCounts[routeKey]; exists || len(m.routeCounts) < maxTrackedRoutes {
			m.routeCounts[routeKey]++
		} else {
			m.routeCounts["OTHER"]++
		}
		m.mu.Unlock()
	}
}

func (m *MetricsCollector) Snapshot(env string, dbStatus string) MetricsSnapshot {
	total := m.requestsTotal.Load()
	totalLat := m.totalLatencyMS.Load()
	var avg float64
	if total > 0 {
		avg = float64(totalLat) / float64(total)
	}

	m.mu.RLock()
	routesCopy := make(map[string]int64, len(m.routeCounts))
	maps.Copy(routesCopy, m.routeCounts)
	m.mu.RUnlock()

	uptime := max(int64(time.Since(m.startedAt).Seconds()), 0)

	return MetricsSnapshot{
		Service:       "fit-brother-api",
		Env:           env,
		Database:      dbStatus,
		UptimeSeconds: uptime,
		InFlight:      m.inFlight.Load(),
		RequestsTotal: total,
		Status2xx:     m.status2xx.Load(),
		Status4xx:     m.status4xx.Load(),
		Status5xx:     m.status5xx.Load(),
		AvgLatencyMS:  avg,
		Routes:        routesCopy,
	}
}
