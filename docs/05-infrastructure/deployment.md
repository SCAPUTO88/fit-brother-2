# Estratégia de Deploy e Promoção de Ambientes (Fases 9–10)

Este documento define o modelo seguro de promoção entre ambientes após conclusão das Fases 1 a 10 (**Zero GCP**). Consulte os runbooks executáveis em [`staging-setup.md`](staging-setup.md) e [`production-runbook.md`](production-runbook.md).

---

## 1. Fluxo de Promoção

1. **Pull Request → `develop` (Integração & Homologação):**
   - Roda automaticamente:
     - [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml) (`Lint`, `Security Scan / govulncheck`, `DevSecOps / Gitleaks + Semgrep + OSV-Scanner + Trivy + SBOM`, `Test Go + Postgres 16`, `Flutter Analyze/Test/Web Build`, `Build Go & Docker`).
     - [`.github/workflows/backup-verify.yml`](../../.github/workflows/backup-verify.yml) (quando altera migrations/scripts: backup cifrado `AES-256-CBC` + restauração limpa em PostgreSQL 16).
     - [`.github/workflows/dast-zap.yml`](../../.github/workflows/dast-zap.yml) (quando altera camada HTTP/OpenAPI/DAST: smoke headers + scan OWASP ZAP API).
   - Deploy para **Homologação (`staging`)** via [`.github/workflows/deploy-staging.yml`](../../.github/workflows/deploy-staging.yml) (`workflow_dispatch`, `environment: staging`), usando exclusivamente dados sintéticos.
2. **Release PR `develop` → `main` (Produção):**
   - Exige revisão explícita, checklist [`../06-quality/go-no-go-checklist.md`](../06-quality/go-no-go-checklist.md) assinado, backup lógico pré-deploy e aprovação manual de **Environment Protection Rules** (`environment: production`) no GitHub Actions.
   - Aciona [`.github/workflows/deploy-production.yml`](../../.github/workflows/deploy-production.yml), que valida `scripts/production_readiness.go`, aplica `migrate.go up` (com bloqueio estrito de `down`), promove Render + Cloudflare Pages e executa `scripts/smoke_staging.sh`.

---

## 2. Segredos e Parâmetros de Produção

- Gerenciados exclusivamente no cofre de segredos do provedor de destino (Render Environment / Cloudflare Pages / GitHub Environments), **nunca** em arquivos versionados.
- Chaves obrigatórias isoladas por ambiente (`development`, `staging` e `production` nunca compartilham `AES_KEY`, `CPF_HMAC_SECRET`, `PASSWORD_PEPPER`, chaves RSA JWT ou bucket R2).
- Health check `/v1/health` valida conectividade real com PostgreSQL (`PingContext` 2s) retornando payload mínimo sem vazar DSN ou detalhes internos.
