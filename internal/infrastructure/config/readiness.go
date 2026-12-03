package config

import (
	"encoding/base64"
	"strings"
	"time"
)

type ProductionReadinessReport struct {
	Blockers []string
	Warnings []string
}

func (r ProductionReadinessReport) Ready() bool {
	return len(r.Blockers) == 0
}

// ValidateProductionReadiness avalia os requisitos técnicos obrigatórios antes de
// promover uma configuração para produção comercial (Fase 10 Go/No-Go).
func (c *Config) ValidateProductionReadiness() ProductionReadinessReport {
	var report ProductionReadinessReport
	if c == nil {
		report.Blockers = append(report.Blockers, "configuração nula")
		return report
	}

	if !c.App.IsProduction() {
		report.Blockers = append(report.Blockers, "APP_ENV deve ser 'production'")
	}

	checkHTTPSURL := func(label, raw string) {
		trimmed := strings.TrimSpace(raw)
		lower := strings.ToLower(trimmed)
		if !strings.HasPrefix(lower, "https://") {
			report.Blockers = append(report.Blockers, label+" deve usar https:// em produção")
		}
		if strings.Contains(lower, "localhost") || strings.Contains(lower, "127.0.0.1") {
			report.Blockers = append(report.Blockers, label+" não pode apontar para localhost/127.0.0.1 em produção")
		}
	}

	checkHTTPSURL("APP_BASE_URL", c.App.BaseURL)
	checkHTTPSURL("APP_FRONTEND_URL", c.App.FrontendURL)

	dbLower := strings.ToLower(strings.TrimSpace(c.Database.URL))
	if dbLower == "" {
		report.Blockers = append(report.Blockers, "DATABASE_URL obrigatório")
	} else {
		if strings.Contains(dbLower, "sslmode=disable") {
			report.Blockers = append(report.Blockers, "DATABASE_URL não pode usar sslmode=disable em produção")
		}
		if strings.Contains(dbLower, "localhost") || strings.Contains(dbLower, "127.0.0.1") {
			report.Blockers = append(report.Blockers, "DATABASE_URL não pode apontar para banco local em produção")
		}
	}

	origins := strings.Split(c.CORS.AllowedOrigins, ",")
	validOrigins := 0
	for _, raw := range origins {
		o := strings.TrimSpace(raw)
		if o == "" {
			continue
		}
		validOrigins++
		lower := strings.ToLower(o)
		if o == "*" {
			report.Blockers = append(report.Blockers, "CORS_ALLOWED_ORIGINS não pode conter wildcard '*'")
		} else if !strings.HasPrefix(lower, "https://") {
			report.Blockers = append(report.Blockers, "CORS_ALLOWED_ORIGINS deve conter apenas origens https:// em produção")
		}
		if strings.Contains(lower, "localhost") || strings.Contains(lower, "127.0.0.1") {
			report.Blockers = append(report.Blockers, "CORS_ALLOWED_ORIGINS não pode conter localhost em produção")
		}
	}
	if validOrigins == 0 {
		report.Blockers = append(report.Blockers, "CORS_ALLOWED_ORIGINS deve definir ao menos uma origem HTTPS")
	}

	aesDecoded, err := base64.StdEncoding.DecodeString(strings.TrimSpace(c.Crypto.AESKey))
	if err != nil || len(aesDecoded) != 32 {
		report.Blockers = append(report.Blockers, "AES_KEY deve ser Base64 válido com exatamente 32 bytes")
	}
	if len(strings.TrimSpace(c.Crypto.PasswordPepper)) < 32 {
		report.Blockers = append(report.Blockers, "PASSWORD_PEPPER deve ter ao menos 32 caracteres")
	}
	if len(strings.TrimSpace(c.Crypto.CPFHMACSecret)) < 32 {
		report.Blockers = append(report.Blockers, "CPF_HMAC_SECRET deve ter ao menos 32 caracteres")
	}

	hasPEM := strings.TrimSpace(c.JWT.PrivateKeyPEM) != "" && strings.TrimSpace(c.JWT.PublicKeyPEM) != ""
	hasPath := strings.TrimSpace(c.JWT.PrivateKeyPath) != "" && strings.TrimSpace(c.JWT.PublicKeyPath) != ""
	if !hasPEM && !hasPath {
		report.Blockers = append(report.Blockers, "Chaves RSA JWT (PEM ou Path) devem estar configuradas")
	}
	if c.JWT.AccessTokenTTL <= 0 || c.JWT.AccessTokenTTL > 30*time.Minute {
		report.Blockers = append(report.Blockers, "JWT_ACCESS_TOKEN_TTL em produção deve estar entre 1m e 30m")
	}

	switch strings.ToLower(strings.TrimSpace(c.Storage.Driver)) {
	case StorageDriverLocal:
		report.Blockers = append(report.Blockers, "STORAGE_DRIVER=local não é durável em produção; utilize r2 ou disabled")
	case StorageDriverDisabled, "":
		report.Warnings = append(report.Warnings, "Upload de vídeos desabilitado (STORAGE_DRIVER=disabled sem R2 configurado)")
	case StorageDriverR2:
		if !c.R2.HasCredentials() {
			report.Blockers = append(report.Blockers, "STORAGE_DRIVER=r2 exige credenciais R2 completas")
		}
	}

	if !c.SMTP.Enabled() {
		report.Warnings = append(report.Warnings, "SMTP_HOST não configurado: convites e redefinição de senha estarão em modo NoopMailer")
	}

	if c.RateLimit.AuthMaxRequests <= 0 || c.RateLimit.AuthMaxRequests > 60 {
		report.Blockers = append(report.Blockers, "AUTH_RATE_LIMIT_MAX deve estar entre 1 e 60 requisições por janela em produção")
	}

	return report
}
