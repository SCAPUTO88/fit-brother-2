# Checklist Oficial de Go/No-Go para Produção Comercial (`BL-18` — Fase 10)

**Data de consolidação técnica:** 2026-12-02  
**Branch / Baseline avaliada:** `develop` → `feat/fase-10-production-readiness`  
**Regra de Governança:** O sistema **NÃO** pode abrir para usuários reais/comerciais enquanto qualquer item obrigatório estiver pendente (`NO-GO`).

---

## 1. Critérios Técnicos e Automatizados (Verificáveis em Repositório / CI)

| # | Domínio | Critério de Aceitação (`acceptance-criteria.md`) | Evidência Técnica | Status |
| :---: | :--- | :--- | :--- | :---: |
| 1 | **Segurança / SAST / SCA** | Zero achados Críticos ou Altos em `golangci-lint`, `govulncheck`, `Gitleaks`, `Semgrep`, `OSV-Scanner` e `Trivy` + SBOM CycloneDX gerado | `.github/workflows/ci.yml` (`6/6` verde) | ✅ **GO** |
| 2 | **DAST (OWASP ZAP)** | Varredura dinâmica OWASP ZAP API contra endpoints reais (`PostgreSQL 16` + `APP_ENV=staging`) sem achados High/Critical ou Medium abertos | `.github/workflows/dast-zap.yml` + `openapi-dast.yaml` + `.zap/rules.tsv` | ✅ **GO** |
| 3 | **Autorização Multi-Tenant** | Isolamento estrito Trainer ↔ Aluno, `organizations`, `workout_versions` imutáveis, idempotência e anti-BOLA testados ponta a ponta contra PostgreSQL 16 | `tests/integration/security_baseline_test.go` + `health_test.go` | ✅ **GO** |
| 4 | **Hardening HTTP & PWA** | Headers `X-Content-Type-Options`, `X-Frame-Options`, `Permissions-Policy`, `CSP`, `HSTS`, `Cache-Control: no-store` em `/v1/auth*`/`/v1/privacy*`/`/v1/admin*`; Service Worker sem cache de API privada; cookies `HttpOnly; Secure; SameSite=Lax` + CSRF | `auth_middleware_test.go`, `phase8_design_pwa_test.dart`, `scripts/smoke_staging.sh`, `web/_headers` | ✅ **GO** |
| 5 | **Config & Readiness** | Validação programática de ambiente `production` bloqueando `localhost`, `sslmode=disable`, `CORS=*`, `STORAGE_DRIVER=local` ou chaves fracas | `internal/infrastructure/config/readiness.go` (`readiness_test.go`) + `scripts/production_readiness.go` | ✅ **GO** |
| 6 | **Backup, Guardrails & RTO** | `migrate.go down` bloqueado fora de `development`; dump cifrado `AES-256-CBC + PBKDF2` + restore limpo em PG 16 validados automaticamente | `backup-verify.yml` (`46525008668` em `develop`, `RTO_SECONDS=1`) | ✅ **GO** |
| 7 | **Saída Total do GCP** | Zero serviços, SDKs ou workflows apontando para GCP (`render.yaml`, Cloudflare Pages/R2, Supabase `sa-east-1`, Resend) | `docs/05-infrastructure/gcp-decommission-checklist.md`, `render.yaml`, `staging-setup.md` | ✅ **GO** |
| 8 | **Runbooks & Incidentes** | Runbooks operacionais de staging/produção, rollback, Spend Caps e resposta a incidentes (SLA ANPD 3 dias úteis) versionados | `production-runbook.md`, `staging-setup.md`, `incident-response.md`, `deploy-production.yml` | ✅ **GO** |

---

## 2. Portões Humanos, Jurídicos e Operacionais (Obrigatórios Antes de Abrir a Usuários Reais)

Estes itens dependem de ação externa ao repositório (provisionamento de contas do proprietário, testes em dispositivos físicos/navegadores no ambiente `staging` publicado e validação jurídica formal):

| # | Portão Pré-Lançamento | Responsável | Ação Exigida | Status |
| :---: | :--- | :--- | :--- | :---: |
| H1 | **Homologação Viva & Teste Cross-Browser** | Engenharia / Produto | Provisionar segredos de `staging` (`staging-setup.md`), executar `deploy-staging.yml`, rodar `dast-zap.yml` apontando para `target_url` de staging e validar login/CSRF cookies em navegador real (**Desktop, Android Chrome e iOS Safari**). | ⏳ **Pendente execução externa** |
| H2 | **Contas Pagas com Spend Caps** | Infra / Operações | Contratar **Supabase Pro ($25/mês, `sa-east-1`) com `Spend Cap = ON`**, **Render Starter ($7/mês)** sem autoscale ilimitado, e alerta de **8 GB** no Cloudflare R2 (caso vídeos ativados). | ⏳ **Pendente provisionamento** |
| H3 | **Aprovação Jurídica LGPD & DPO** | Jurídico / Controlador | Preencher Razão Social/CNPJ, canal de privacidade/DPO e foro em `docs/04-privacy/privacy-policy-draft.md`, validar DPAs dos provedores e obter **parecer/aprovação formal de advogado especialista em LGPD**. | ⏳ **Pendente revisão jurídica** |
| H4 | **Promoção Controlada `develop` → `main`** | Tech Lead / Proprietário | Após H1–H3 concluídos, executar backup pré-deploy, abrir release PR `develop -> main` e aprovar `environment: production` em `deploy-production.yml`. | ⏳ **Aguardando H1–H3** |

---

## 3. Termo de Decisão

- **Decisão Técnica de Engenharia (Fases 1–10):** **APROVADO PARA HOMOLOGAÇÃO E PRÉ-PRODUÇÃO (`TECHNICAL GO`)** — código, segurança, testes, DAST e runbooks 100% atendidos.
- **Decisão de Abertura Comercial em Produção (`COMMERCIAL GO/NO-GO`):** Permanece **`NO-GO` condicionado à conclusão dos portões H1, H2, H3 e H4 acima**, mediante assinatura abaixo:

- **Responsável Técnico (Engenharia):** `_______________________` — Data: `____/____/____`
- **Responsável pelo Produto / Controlador:** `_______________________` — Data: `____/____/____`
- **Aprovação Jurídica (LGPD / Termos / DPO):** `_______________________` — Data: `____/____/____`
