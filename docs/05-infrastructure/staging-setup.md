# Runbook de Provisionamento & Homologação (Zero GCP)

Este guia descreve a configuração reproduzível do ambiente de **Homologação (`staging`)** do Fit Brother 2.0 **100% fora do Google Cloud Platform**, utilizando exclusivamente provedores com faixa gratuita e sem cobrança automática por padrão.

---

## 1. Arquitetura de Homologação (Custo $0/mês)

| Componente | Provedor / Artefato | Região / Plano | Observação Crítica |
| :--- | :--- | :--- | :--- |
| **API Go** | **Render Web Service (Docker)** via [`render.yaml`](../../render.yaml) | `oregon` / **Free** | `healthCheckPath: /v1/health`, `APP_ENV=staging`, cold start ~50s após 15m ocioso. |
| **PostgreSQL 16** | **Supabase** | **`sa-east-1` (São Paulo)** / **Free** | Sem backups automáticos nem PITR no Free; pausa após 7 dias sem uso. Exige [`backup_db.sh`](../../scripts/backup_db.sh) diário. |
| **Frontend PWA** | **Cloudflare Pages** + [`web/_headers`](../../fit_brother_app/web/_headers) | Edge Global / **Free** | Banda estática ilimitada; cache proibido em `/sw.js`, `/flutter_bootstrap.js`, `/manifest.json` e `/index.html`. |
| **Vídeos / Mídias** | **Cloudflare R2** *(opcional em staging)* | Auto / **Free (10 GB)** | Se `R2_*` não estiverem preenchidos, a API usa `StorageDriverDisabled` com segurança em `staging`. |
| **SMTP Transacional** | **Resend Free** *(ou Brevo Free)* | EUA/UE / **Free (3k/mês)** | Se `SMTP_HOST` estiver vazio, a API usa `NoopMailer`. |

---

## 2. Política de Dados e Governança de Custos (Obrigatório)

1. **Dados 100% sintéticos em homologação:** É **proibido** cadastrar alunos reais, e-mails reais de terceiros, CPFs reais ou avaliações físicas verídicas no banco de homologação.
2. **Zero cartão em homologação:** Não cadastrar cartão de crédito no Render Free, Supabase Free, Cloudflare Pages Free ou Resend Free durante homologação para impedir cobranças automáticas por overage.
3. **Trava de R2 quando ativado:** A API já bloqueia uploads individuais acima de **50 MB** (`MaxVideoSizeBytes` / `MaxVideoMediaBytes`), **10 MB** para imagens e **15 MB** para GIFs, além de validar tamanho e MIME via `HeadObject`. Ao ativar R2 no painel Cloudflare, configurar alerta manual ao atingir **8 GB** (margem de segurança sobre os 10 GB gratuitos).
4. **Supabase Pro no Piloto Comercial:** Antes de abrir piloto com alunos reais (dados sensíveis de saúde — Art. 11 LGPD), migrar o banco para **Supabase Pro ($25/mês)** com **Spend Cap = ON** e backups gerenciados diários somados ao dump cifrado externo.

---

## 3. Passo a Passo de Provisionamento Inicial

### 3.1. Banco de Dados (Supabase Free — `sa-east-1`)
1. Criar projeto dedicado `fit-brother-staging` na região **South America (São Paulo) — `sa-east-1`**.
2. Copiar a **Connection String** (Session Pooler ou Direct PostgreSQL com `?sslmode=require`) para o segredo `DATABASE_URL` no Render e `STAGING_DATABASE_URL` no Environment `staging` do GitHub Actions.
3. **Nunca** rodar `migrate.go down` neste banco (bloqueado por padrão em [`scripts/migrate.go`](../../scripts/migrate.go)).

### 3.2. Geração de Chaves Isoladas para Staging
Gerar chaves **exclusivas** (nunca reutilizar chaves de `development` ou `production`):

```bash
openssl rand -base64 32   # AES_KEY (exatamente 32 bytes em base64)
openssl rand -base64 32   # CPF_HMAC_SECRET
openssl rand -base64 32   # PASSWORD_PEPPER
openssl genrsa -out staging_jwt.pem 2048
openssl rsa -in staging_jwt.pem -pubout -out staging_jwt.pub.pem
```

### 3.3. Backend Go no Render (`render.yaml`)
1. Conectar o repositório no Render via **Blueprint (`render.yaml`)** apontando para a branch `develop` (`autoDeploy: false`).
2. Preencher manualmente os env vars marcados com `sync: false`:
   - `DATABASE_URL`
   - `APP_BASE_URL` (ex.: `https://fit-brother-api-staging.onrender.com`)
   - `APP_FRONTEND_URL` (URL do Cloudflare Pages preview/staging)
   - `CORS_ALLOWED_ORIGINS` (origem exata do Cloudflare Pages, sem wildcard `*`)
   - `AES_KEY`, `CPF_HMAC_SECRET`, `PASSWORD_PEPPER`
   - `JWT_PRIVATE_KEY_PEM` e `JWT_PUBLIC_KEY_PEM` (conteúdo PEM completo)
   - Opcionais: `R2_*` e `SMTP_*` (Resend Free em `smtp.resend.com:587`).
3. Confirmar que `APP_ENV=staging` está ativo:
   - `config.IsSecureCookieEnv()` habilita cookies `Secure` + `HttpOnly` + `SameSite=Lax`.
   - Middleware `SecurityHeadersWithConfig(true)` envia `Strict-Transport-Security`, `Permissions-Policy` e `Cache-Control: no-store` em `/v1/auth/*`, `/v1/privacy/*` e `/v1/admin/*`.

### 3.4. Frontend Flutter Web no Cloudflare Pages
1. O arquivo [`fit_brother_app/web/_headers`](../../fit_brother_app/web/_headers) é copiado automaticamente para `build/web/_headers` durante `flutter build web --release`.
2. Configurar os segredos no Environment `staging` do GitHub (`Settings -> Environments -> staging`):
   - `STAGING_DATABASE_URL`
   - `STAGING_API_BASE_URL` (incluindo `/v1`, ex.: `https://fit-brother-api-staging.onrender.com/v1`)
   - `RENDER_DEPLOY_HOOK_URL` (opcional)
   - `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` e `CLOUDFLARE_PAGES_PROJECT` (opcionais para publicação automática).
3. Acionar manualmente a workflow [`Deploy Staging (Zero GCP)`](../../.github/workflows/deploy-staging.yml) via `workflow_dispatch`.

---

## 4. Observabilidade, Readiness e Backups

### 4.1. Endpoints de Saúde e Métricas
- **`GET /v1/health/live`:** Liveness probe leve (`200 {"status":"ok"}`) sem tocar no banco.
- **`GET /v1/health`:** Readiness probe com `PingContext` de 2s no PostgreSQL (`200 {"status":"ok","database":"up"}` ou `503 {"status":"degraded","database":"down"}`), sem vazar DSN nem erros internos.
- **`GET /v1/admin/metrics`:** Autenticado (`RequireAuth` + role `TRAINER`). Expõe contadores em memória (`requests_total`, `status_2xx/4xx/5xx`, `avg_latency_ms`, `in_flight`, rotas normalizadas) e status do banco sem armazenar nem expor PII.
- **Logs Estruturados (`zerolog`) e Correlação:** Todas as requisições recebem `X-Request-Id` sanitizado (protegido contra *log injection*) e são registradas em JSON sem query strings, tokens, cookies, e-mails ou corpos de requisição.

### 4.2. Backup Lógico e Teste de Restauração (RTO)
Execução local/manual ou automatizada diariamente via [`.github/workflows/backup-verify.yml`](../../.github/workflows/backup-verify.yml):

```bash
export BACKUP_PASSPHRASE="chave-forte-armazenada-no-cofre"
DATABASE_URL="postgres://..." ./scripts/backup_db.sh

# Validar restauração em instância limpa descartável (nunca em produção/Supabase):
TARGET_DATABASE_URL="postgres://fitbrother:secret@localhost:5432/fitbrother_restore_target?sslmode=disable" \
  ./scripts/restore_verify.sh ./tmp/backups/fitbrother_backup_YYYYMMDD_HHMMSS.dump.enc
```
