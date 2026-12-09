# Runbook Operacional de Resposta a Incidentes (Fase 10)

**Status:** Runbook operacional oficial de resposta a incidentes (conectado ao checklist Go/No-Go da Fase 10; revisão jurídica final dos modelos de comunicação ANPD ocorre antes do piloto comercial).  
**Referências:** [`threat-model.md`](threat-model.md), [`../04-privacy/dpo-and-lgpd-review.md`](../04-privacy/dpo-and-lgpd-review.md), [`../05-infrastructure/production-runbook.md`](../05-infrastructure/production-runbook.md).

---

## 1. Classificação de Severidade e SLAs

| Nível | Critério | Exemplos no Fit Brother | Contenção Inicial | Comunicação Interna / DPO |
| :--- | :--- | :--- | :---: | :---: |
| **SEV-1 (Crítico)** | Exposição ou comprometimento de dados pessoais/sensíveis (Art. 11 LGPD), segredos criptográficos (`AES_KEY`, `JWT` privada, `DATABASE_URL`) ou acesso não autorizado multi-tenant | Vazamento de banco/avaliações, exploração de IDOR/BOLA em produção, chave privada ou PEPPER vazado em commit/log | **< 1 hora** | Imediata (até 2h) + avaliação ANPD (prazo legal **3 dias úteis**) |
| **SEV-2 (Alto)** | Falha de autenticação/autorização sem evidência de extração em massa, indisponibilidade total da API ou falha de restore | Queda prolongada do backend/banco, bypass parcial de papel em homologação, erro 503 contínuo em `/v1/health` | **< 4 horas** | Até 4 horas |
| **SEV-3 (Médio/Baixo)** | Vulnerabilidade em dependência sem exploração ativa, erro funcional sem exposição de dados | CVE moderado em pacote Go/Flutter sem vetor exposto, alerta Low/Info de DAST | **Próximo ciclo / 5 dias úteis** | Registro semanal |

---

## 2. Procedimento Padrão de Resposta (6 Etapas Executáveis)

### Etapa 1 — Detecção, Triagem e Preservação de Evidências
1. Registrar horário UTC inicial, `X-Request-Id` das requisições suspeitas e endpoint/usuário afetado.
2. Coletar snapshot de métricas e logs **antes** de reiniciar instâncias:
   - `GET /v1/admin/metrics` (autenticado como `TRAINER`).
   - Logs estruturados `zerolog` no painel do **Render** (filtrar por `request_id`, `status >= 400`, `path`).
   - Logs de auditoria no PostgreSQL:
     ```sql
     SELECT id, actor_user_id, action, target_type, target_id, created_at
     FROM audit_events
     ORDER BY created_at DESC
     LIMIT 100;
     ```

### Etapa 2 — Contenção Imediata (Playbooks por Vetor)
1. **Revogação global de sessões ativas (comprometimento de token / conta):**
   ```sql
   UPDATE refresh_tokens
   SET revoked_at = NOW()
   WHERE revoked_at IS NULL;
   ```
   *(Para revogar apenas um usuário suspeito, adicionar `AND user_id = '<USER_UUID>'` e opcionalmente `UPDATE users SET is_active = false WHERE id = '<USER_UUID>'`.)*
2. **Rotação de chaves criptográficas e segredos (`Render -> Environment`):**
   - **JWT RSA (`JWT_PRIVATE_KEY_PEM` / `JWT_PUBLIC_KEY_PEM`):** Gerar novo par RSA-2048 (`openssl genrsa` / `openssl rsa -pubout`), atualizar variáveis no Render e reiniciar o serviço; todos os access tokens antigos serão rejeitados imediatamente após redeploy + revogação de `refresh_tokens`.
   - **`PASSWORD_PEPPER` / `CPF_HMAC_SECRET` / `DATABASE_URL` / `R2_*` / `SMTP_PASS`:** Rotacionar no cofre do provedor (Supabase / Cloudflare R2 / Resend / Render) e reiniciar serviço.
   - **`AES_KEY`:** Caso suspeita de vazamento de `AES_KEY`, acionar plano de re-cifragem controlada dos registros (`notes_encrypted`, segredos TOTP e campos cifrados legados) com nova chave de 32 bytes Base64.
3. **Contenção de borda / rollback de deploy:**
   - Ativar modo de manutenção ou regra WAF no **Cloudflare** bloqueando tráfego anômalo/IP abusivo.
   - Reverter deploy no Render (`Manual Deploy -> Rollback to previous version`) ou no Cloudflare Pages (`Manage deployment -> Rollback`).

### Etapa 3 — Investigação e Escopo LGPD
- Correlacionar `audit_events`, `privacy_requests`, `refresh_tokens` e logs HTTP `zerolog` para determinar:
  1. Quais categorias de dados foram atingidas (cadastrais vs sensíveis de saúde/avaliações).
  2. Quantidade estimada de titulares afetados.
  3. Se havia proteção criptográfica ativa (`AES-256-GCM`, Argon2id, HTTPS/TLS) reduzindo legibilidade do dado.

### Etapa 4 — Erradicação e Recuperação
1. Reproduzir a falha com teste automatizado (RED/GREEN em `./internal/...` ou `./tests/integration/...`).
2. Validar integridade dos dados; caso haja corrupção de banco, executar restauração via [`../../scripts/restore_verify.sh`](../../scripts/restore_verify.sh) em instância limpa antes do cutover (nunca executar `migrate.go down` em produção).
3. Validar retorno completo via [`../../scripts/smoke_staging.sh`](../../scripts/smoke_staging.sh) e esteira OWASP ZAP DAST (`.github/workflows/dast-zap.yml`).

### Etapa 5 — Comunicação LGPD (Art. 48 e Resolução CD/ANPD nº 15/2024)
Quando houver **risco ou dano relevante aos titulares** (ex.: acesso não autorizado a avaliações físicas/dados de saúde):
1. Acionar o **Encarregado (DPO) / Canal de Privacidade** e **Assessoria Jurídica** imediatamente na triagem SEV-1.
2. Preparar comunicação formal à **ANPD** e aos **titulares afetados** dentro do prazo regulamentar da **Resolução CD/ANPD nº 15/2024: 3 (três) dias úteis** contados do conhecimento do incidente:
   - Descrição da natureza dos dados afetados;
   - Informações sobre os titulares envolvidos;
   - Medidas técnicas e de segurança utilizadas para proteção dos dados;
   - Riscos relacionados ao incidente;
   - Motivos de eventual atraso (se aplicável);
   - Medidas adotadas para reverter ou mitigar os efeitos do prejuízo.

### Etapa 6 — Pós-Incidente (Post-Mortem em até 5 dias úteis)
- Registrar causa raiz, linha do tempo UTC, controles falhos e ações corretivas definitivas; atualizar [`threat-model.md`](threat-model.md) e suíte de regressão CI.
