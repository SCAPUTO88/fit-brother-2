package config

import (
	"crypto/rand"
	"crypto/rsa"
	"crypto/x509"
	"encoding/base64"
	"encoding/pem"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func generateTestRSAPEMPair(t *testing.T) (string, string) {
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

func validProductionConfig(t *testing.T) *Config {
	t.Helper()
	aesKey := base64.StdEncoding.EncodeToString([]byte("12345678901234567890123456789012"))
	privPEM, pubPEM := generateTestRSAPEMPair(t)
	return &Config{
		App: AppConfig{
			Env:         "production",
			Port:        "8080",
			BaseURL:     "https://api.fitbrother.com.br",
			FrontendURL: "https://app.fitbrother.com.br",
		},
		Database: DatabaseConfig{
			URL: "postgres://user:pass@db.supabase.co:5432/postgres?sslmode=require",
		},
		Crypto: CryptoConfig{
			AESKey:         aesKey,
			CPFHMACSecret:  "prod-hmac-secret-minimum-32-characters!",
			PasswordPepper: "prod-password-pepper-minimum-32-chars!",
		},
		JWT: JWTConfig{
			PrivateKeyPEM:   privPEM,
			PublicKeyPEM:    pubPEM,
			AccessTokenTTL:  15 * time.Minute,
			RefreshTokenTTL: 7 * 24 * time.Hour,
		},
		Storage: StorageConfig{
			Driver:       StorageDriverR2,
			SignedURLTTL: 5 * time.Minute,
		},
		R2: R2Config{
			AccountID:       "acc-prod",
			AccessKeyID:     "key-prod",
			SecretAccessKey: "sec-prod",
			Bucket:          "fit-brother-prod",
		},
		CORS: CORSConfig{
			AllowedOrigins: "https://app.fitbrother.com.br",
		},
		RateLimit: RateLimitConfig{
			AuthMaxRequests: 20,
			AuthWindow:      time.Minute,
		},
		SMTP: SMTPConfig{
			Host:     "smtp.resend.com",
			Port:     587,
			Username: "resend",
			Password: "smtp-test-credential",
			From:     "no-reply@fitbrother.com.br",
			StartTLS: true,
		},
	}
}

func TestValidateProductionReadinessPassesForValidConfig(t *testing.T) {
	cfg := validProductionConfig(t)
	report := cfg.ValidateProductionReadiness()

	assert.True(t, report.Ready())
	assert.Empty(t, report.Blockers)
	assert.Empty(t, report.Warnings)
}

func TestValidateProductionReadinessFlagsCriticalBlockers(t *testing.T) {
	cfg := validProductionConfig(t)
	cfg.App.Env = "staging"
	cfg.App.BaseURL = "http://localhost:8080"
	cfg.App.FrontendURL = "http://localhost:5173"
	cfg.Database.URL = "postgres://postgres:postgres@localhost:5432/fit?sslmode=disable"
	cfg.CORS.AllowedOrigins = "*"
	cfg.Storage.Driver = StorageDriverLocal
	cfg.Crypto.AESKey = "too-short"
	cfg.Crypto.PasswordPepper = "short"
	cfg.JWT.PrivateKeyPEM = ""
	cfg.JWT.PublicKeyPEM = ""
	cfg.JWT.AccessTokenTTL = 2 * time.Hour

	report := cfg.ValidateProductionReadiness()
	require.False(t, report.Ready())
	assert.GreaterOrEqual(t, len(report.Blockers), 8)
}

func TestValidateProductionReadinessEmitsWarningsForOptionalServices(t *testing.T) {
	cfg := validProductionConfig(t)
	cfg.Storage.Driver = StorageDriverDisabled
	cfg.R2 = R2Config{}
	cfg.SMTP = SMTPConfig{}

	report := cfg.ValidateProductionReadiness()
	assert.True(t, report.Ready())
	assert.Empty(t, report.Blockers)
	assert.Len(t, report.Warnings, 2)
}
