# Revisão de Privacidade, LGPD e DPO (Fase 10 — Pré-Produção)

**Status Técnico:** Controles de privacidade implementados, testados em CI (`6/6`) e verificados por DAST (`OWASP ZAP`).  
**Pendência Obrigatória Pré-Lançamento Comercial:** Preenchimento dos dados do Controlador/CNPJ e **assinatura formal de revisão jurídica externa** na minuta [`privacy-policy-draft.md`](privacy-policy-draft.md).  
**Referências:** [`data-inventory.md`](data-inventory.md), [`legal-basis-matrix.md`](legal-basis-matrix.md), [`retention-policy.md`](retention-policy.md), [`vendor-assessment.md`](vendor-assessment.md), [`privacy-policy-draft.md`](privacy-policy-draft.md) e [`../03-security/incident-response.md`](../03-security/incident-response.md).

---

## 1. Matriz de Conformidade Técnica LGPD (Verificada)

| Requisito LGPD | Controle no Sistema | Evidência Objetiva |
| :--- | :--- | :--- |
| **Art. 5º, II e Art. 11 (Dados Sensíveis de Saúde)** | TLS + `Strict-Transport-Security`, notas de avaliação cifradas em **AES-256-GCM** (`notes_encrypted`), isolamento multi-tenant (`organizations` + `trainer_student_relationships`) e ausência de diagnósticos clínicos. | Suítes de integração PostgreSQL 16 (Fases 1, 3 e 7) + smoke/DAST (Fase 10) |
| **Art. 6º, III (Necessidade / Minimização)** | **CPF opcional** (ADR-006); avaliações flexíveis; `RequestLogger` e `/v1/admin/metrics` livres de PII, tokens, query params e bodies. | `observability_test.go`, `health_test.go`, `config_test.go` |
| **Art. 18, I–II (Acesso e Portabilidade)** | `GET /v1/privacy/export` autenticado com `Cache-Control: no-store` exportando dados cadastrais, treinos, avaliações, consentimentos e solicitações em JSON. | Integração Fase 3 + `SecurityHeadersWithConfig` |
| **Art. 18, VI e IX (Revogação e Anonimização)** | `POST /v1/privacy/anonymize` e `DELETE /v1/students/:id` executam anonimização atômica transacional (`deleted_<uuid>@anon.local`, limpeza de PII/biometria, revogação de `refresh_tokens`, limpeza de cookies Web e log em `audit_events`). | Integração Fases 1 e 3 |
| **Art. 37–46 e 48 (Segurança, Cookies, Headers e Incidentes)** | `consent_records`, `privacy_requests`, `audit_events`, cookies `HttpOnly; Secure; SameSite=Lax` + CSRF, `Content-Security-Policy`, Service Worker PWA sem cache de `/v1/*` e runbook SEV-1 com SLA ANPD de 3 dias úteis. | `auth_middleware_test.go`, `phase8_design_pwa_test.dart`, `.github/workflows/dast-zap.yml`, `incident-response.md` |

---

## 2. Subprocessadores, DPA e Transferência Internacional (Art. 33)

| Subprocessador | Região / Localização | DPA / Salvaguarda | Regra de Mitigação no Fit Brother |
| :--- | :--- | :--- | :--- |
| **Supabase** *(Banco Principal)* | `sa-east-1` (São Paulo, Brasil) | DPA padrão disponível no painel Supabase | Mantém banco principal em território brasileiro; backups externos sempre cifrados (`AES-256-CBC + PBKDF2`). |
| **Render** *(API Compute)* | EUA (`oregon`) ou UE | Termos / DPA comercial disponível no painel Render | API stateless sem PII em disco; logs `zerolog` livres de PII e query strings. |
| **Cloudflare** *(Pages + R2 + Edge)* | Edge global com PoPs no Brasil | Cloudflare Customer DPA padrão online | Pages serve apenas assets públicos; vídeos privados via URL assinada TTL 5m. |
| **Resend / Brevo** *(SMTP)* | EUA / UE | DPA padrão online do provedor | E-mails transacionais contêm apenas link/token único de convite ou redefinição de senha. |
| **GCP** *(Descomissionado)* | N/A | Removido | Zero dependências ou serviços ativos no repositório e esteiras CI/CD. |

---

## 3. Enquadramento de Encarregado / DPO (Resolução CD/ANPD nº 2/2022)

- Embora a **Resolução CD/ANPD nº 2/2022** dispense agente de tratamento de pequeno porte da nomeação formal de DPO quando não há alto risco em larga escala, o Fit Brother 2.0 trata **dados sensíveis referentes à saúde/biometria (Art. 11)**.
- **Decisão operacional Fase 10:**
  1. Para **piloto restrito (C1/C2)**: manter canal de atendimento dedicado aos titulares publicado na Política de Privacidade e operado pelo responsável pelo tratamento, somado ao fluxo in-app `/v1/privacy/requests`.
  2. Antes de **expansão comercial multi-estúdio (C3+)** ou caso jurídico recomende: nomear formalmente Encarregado (DPO interno ou *DPO-as-a-Service*) e publicar nome completo e e-mail na Política de Privacidade.

---

## 4. Gate Jurídico Final (Humano / Pré-Piloto Real)

- [x] Controles técnicos LGPD, minimização de CPF, criptografia em repouso/trânsito e portabilidade/anonimização testados em CI.
- [x] Backup lógico cifrado e restauração verificados em PostgreSQL 16 (`backup-verify.yml`, `RTO_SECONDS=1`).
- [x] Scan dinâmico OWASP ZAP DAST integrado em CI (`.github/workflows/dast-zap.yml`).
- [x] Runbook de resposta a incidentes com protocolo ANPD de 3 dias úteis (Res. CD/ANPD nº 15/2024) formalizado.
- [ ] **Preenchimento de Qualificação Jurídica:** Inserir Razão Social/CNPJ (ou CPF do profissional controlador), e-mail de privacidade e foro em [`privacy-policy-draft.md`](privacy-policy-draft.md) antes da publicação no app.
- [ ] **Revisão e Assinatura Jurídica Externa:** Aprovação formal por advogado especialista em LGPD/Direito Digital da Política de Privacidade, Termos de Uso, enquadramento DPO e aceites de DPA dos subprocessadores.
