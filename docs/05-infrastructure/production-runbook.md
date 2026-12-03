# Runbook de Produção, Rollback e Governança de Spend Caps (Fase 10)

Este documento consolida os procedimentos operacionais de promoção para produção, monitoramento, rollback seguro e travas anti-cobrança surpresa (**Zero GCP**).

---

## 1. Arquitetura Recomendada para Piloto Real e Produção Inicial (`C1`/`C2`)

| Componente | Provedor / Plano | Região | Custo Mensal Est. | Proteção de Custo / Spend Cap |
| :--- | :--- | :---: | :---: | :--- |
| **API Go** | **Render Starter** (Docker, 512MB, sem sleep) | `oregon` | $7/mês | Evitar overage de bandwidth mantendo vídeos exclusivamente no R2; sem autoscale ilimitado. |
| **Banco PostgreSQL 16** | **Supabase Pro** (backups diários automáticos) | `sa-east-1` (São Paulo) | $25/mês | **Spend Cap = ON** obrigatório no painel Supabase (`Billing -> Spend Cap`). |
| **Frontend PWA** | **Cloudflare Pages Free** | Edge Global | $0/mês | Banda estática ilimitada sem cobrança por tráfego. |
| **Vídeos / Mídias** | **Cloudflare R2 Free** (10 GB, $0 egress) | Auto | $0/mês | Limite backend (50 MB vídeo / 10 MB imagem / 15 MB GIF) + alerta manual em **8 GB**. |
| **SMTP Transacional** | **Resend Free** (3.000/mês, 100/dia) | EUA/UE | $0/mês | Sem upgrade automático até volume C3/C4. |
| **Domínio** | Registro.br / Cloudflare Registrar | Brasil/Global | ~$1–$1,50/mês | Renovação anual previsível. |
| **Total Seguro Piloto** | — | — | **~$33–$34/mês** | Custo previsível sem cartão em contas `staging` e Spend Cap em `production`. |

---

## 2. Pré-Requisitos Técnicos Antes do Deploy de Produção

1. **Segredos isolados em ambiente `production`:** Nunca reutilizar chaves de `development` ou `staging` (`AES_KEY`, `CPF_HMAC_SECRET`, `PASSWORD_PEPPER`, `JWT_PRIVATE_KEY_PEM`, `JWT_PUBLIC_KEY_PEM`, `DATABASE_URL`).
2. **Validação automatizada de prontidão:**
   ```bash
   APP_ENV=production ... go run ./scripts/production_readiness.go
   ```
   A workflow [`.github/workflows/deploy-production.yml`](../../.github/workflows/deploy-production.yml) bloqueia o deploy se qualquer item crítico (HTTP sem TLS, `localhost`, `sslmode=disable`, `CORS=*`, `STORAGE_DRIVER=local` ou chaves inválidas) falhar.
3. **Backup lógico pré-deploy obrigatório:**
   ```bash
   export BACKUP_PASSPHRASE="<cofre-producao>"
   DATABASE_URL="<PROD_DATABASE_URL>" ./scripts/backup_db.sh
   ```
   Confirmar existência do arquivo `.dump.enc` e `.sha256` antes de acionar `confirm_backup_taken=true` na workflow de produção.

---

## 3. Procedimento de Deploy e Smoke pós-Deploy

1. Merge aprovado de `develop` → `main` com revisão obrigatória e CI `6/6` + `Backup & Restore` + `OWASP ZAP DAST` verdes.
2. Acionar manualmente `.github/workflows/deploy-production.yml` (`environment: production` exige aprovação manual de revisor no GitHub).
3. A esteira executa em sequência:
   - `production_readiness.go`
   - `migrate.go up` + `migrate.go version` (`migrate.go down` permanece estritamente bloqueado fora de `development`)
   - Deploy Hook do Render + Build/Publish do Cloudflare Pages (`--branch=main`)
   - [`../../scripts/smoke_staging.sh`](../../scripts/smoke_staging.sh) validando `200` em `/v1/health/live`, `200 {"database":"up"}` em `/v1/health`, todos os headers de segurança (`HSTS`, `CSP`, `X-Frame-Options`, `X-Content-Type-Options`, `Permissions-Policy`), `401 + no-store` em `/v1/admin/metrics` e CORS restrito.

---

## 4. Procedimento de Rollback Seguro

| Camada | Procedimento | Regra Crítica |
| :--- | :--- | :--- |
| **API Go (Render)** | Render Dashboard → *Deploys* → selecionar deploy estável anterior → **Rollback to this deploy** | Validar `/v1/health` e `./scripts/smoke_staging.sh` após rollback. |
| **Frontend PWA (Cloudflare Pages)** | Cloudflare Pages → *Deployments* → **Rollback to this deployment** | `web/_headers` garante `no-store` em `/`, `/index.html`, `/flutter_bootstrap.js` e `/sw.js`, evitando cache preso nos clientes. |
| **Banco PostgreSQL (Supabase Pro)** | **NUNCA executar `migrate.go down` em produção.** Preferir *forward-fix* via nova migration incremental (`012+`). Em caso de corrupção grave, restaurar via PITR/backup gerenciado ou `restore_verify.sh` em instância limpa. | Preservar `audit_events` e integridade das versões imutáveis de treino (`workout_versions`). |

---

## 5. Monitoramento Contínuo

- **Probe externo (UptimeRobot / Better Stack Free):** Monitorar `GET /v1/health` a cada 5 minutos esperando `HTTP 200` e `"database":"up"` (separar `GET /v1/health/live` para reinício de processo sem acoplar ao banco).
- **Métricas operacionais (`GET /v1/admin/metrics`):** Consultar latência média (`avg_latency_ms`), `status_5xx` e `in_flight` autenticado como `TRAINER` (zero PII exposta).
- **Verificação periódica de backup e DAST:** Manter agendamento semanal de `.github/workflows/backup-verify.yml` e acionar `.github/workflows/dast-zap.yml` após qualquer mudança de rota HTTP/autenticação ou antes de cada release para `main`.
