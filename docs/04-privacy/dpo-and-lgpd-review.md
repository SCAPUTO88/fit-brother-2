# Revisão de Privacidade, LGPD e DPO (Pré-Piloto — Fase 9)

**Status:** Checklist técnico de conformidade concluído na Fase 9; itens jurídicos finais permanecem condicionados à aprovação externa na **Fase 10 (Go/No-Go)**.  
**Referências:** [`data-inventory.md`](data-inventory.md), [`legal-basis-matrix.md`](legal-basis-matrix.md), [`retention-policy.md`](retention-policy.md), [`vendor-assessment.md`](vendor-assessment.md) e [`privacy-policy-draft.md`](privacy-policy-draft.md).

---

## 1. Verificação Técnica dos Controles LGPD Implementados

| Requisito LGPD | Controle no Sistema (Implementado & Testado em CI) | Evidência / Status |
| :--- | :--- | :--- |
| **Art. 5º, II e Art. 11 (Dados Sensíveis de Saúde)** | Criptografia em trânsito (TLS + HSTS em `staging`/`production`), notas de avaliação criptografadas com **AES-256-GCM** (`notes_encrypted`), isolamento por organização + vínculo ativo (`trainer_student_relationships`) e zero diagnósticos clínicos na UI/API. | ✅ Validado nas suítes de integração das Fases 1, 3 e 7 |
| **Art. 6º, III (Necessidade / Minimização)** | **CPF opcional** (ADR-006): convite e criação de alunos funcionam sem CPF; campos de avaliação física são flexíveis; logs HTTP (`RequestLogger`) e métricas (`/v1/admin/metrics`) nunca registram PII, tokens, query parameters ou payloads sensíveis. | ✅ Validado em CI (`observability_test.go`, `health_test.go`) |
| **Art. 18, I–II (Confirmação e Acesso / Portabilidade)** | Endpoint autenticado `GET /v1/privacy/export` exporta dados pessoais, consentimentos, solicitações e histórico do titular em JSON estruturado, com `Cache-Control: no-store`. | ✅ Validado na Fase 3 |
| **Art. 18, VI e IX (Revogação, Anonimização e Eliminação)** | `POST /v1/privacy/anonymize` e `DELETE /v1/students/:id` executam anonimização atômica em transação (`deleted_<uuid>@anon.local`, limpeza de nome/telefone/CPF/biometria, `deleted_at`, revogação imediata de `refresh_tokens`, limpeza de cookies Web e evento em `audit_events`). | ✅ Validado nas Fases 1 e 3 |
| **Art. 37–46 (Registro, Segurança e Prevenção)** | `consent_records` com versão da política, `privacy_requests`, `audit_events`, sessões Web via `HttpOnly; Secure; SameSite=Lax` + Double-Submit CSRF, Service Worker PWA bloqueando cache de `/v1/*` e URLs assinadas. | ✅ Validado nas Fases 2, 3 e 8 |

---

## 2. Subprocessadores, DPA e Transferência Internacional (Art. 33)

| Subprocessador | Localização de Dados | DPA / Mecanismo Contratual | Regra de Mitigação no Fit Brother |
| :--- | :--- | :--- | :--- |
| **Supabase** *(Banco Principal)* | `sa-east-1` (São Paulo, Brasil) | DPA padrão disponível no painel Supabase | Mantém banco principal em território brasileiro; backups externos sempre cifrados (`AES-256-CBC + PBKDF2`). |
| **Render** *(API Compute)* | EUA (`oregon`) ou UE | Termos / DPA disponível para planos comerciais | API stateless: não persiste disco com PII; logs `zerolog` livres de PII e query strings. |
| **Cloudflare** *(Pages + R2 + Edge)* | Edge global com PoPs no Brasil | Cloudflare Customer DPA padrão online | Pages serve apenas assets públicos do app; vídeos privados acessados apenas via URLs assinadas de curta duração (TTL 5m). |
| **Resend / Brevo** *(SMTP)* | EUA / UE | DPA padrão online do provedor | E-mails transacionais contêm apenas link de convite/redefinição com token de uso único (sem CPF, avaliações ou dados de saúde). |
| **GCP** *(Descomissionado)* | N/A | Removido | Zero dependências ou serviços ativos no repositório e esteiras CI/CD. |

---

## 3. Enquadramento de Encarregado / DPO (Resolução CD/ANPD nº 2/2022)

- A **Resolução CD/ANPD nº 2/2022** prevê flexibilização da obrigatoriedade de indicação formal de Encarregado (DPO) para **agentes de tratamento de pequeno porte** (microempresas, startups e profissionais autônomos), **desde que** não realizem tratamento de alto risco em larga escala e **mantenham canal de comunicação acessível com os titulares**.
- **Ressalva crítica do Fit Brother 2.0:** O aplicativo processa **dados sensíveis referentes à saúde/biometria (Art. 11)**. Caso um estúdio/operação atinja escala ou combinação de critérios de alto risco (Art. 4º da Res. 2/2022), a dispensa de DPO pode não se aplicar.
- **Decisão recomendada para o Piloto:**
  1. Manter **canal dedicado de privacidade ativo** (ex.: `privacidade@<dominio>`) configurado na Política de Privacidade e no fluxo `privacy_requests` do app.
  2. Nomear formalmente um **responsável de privacidade/encarregado** (interno ou DPO terceirizado *as-a-service*) antes de escalar para além de estúdio piloto (cenários C3–C5), registrando nome e e-mail na versão publicada da Política de Privacidade.

---

## 4. Regras Obrigatórias para Homologação vs Piloto Real (Bloqueios Pré-Fase 10)

- [x] **Regra de Dados Sintéticos em Homologação:** Ambiente `staging` usa exclusivamente personas fictícias (`@synthetic.local` / `@test`) e segredos isolados.
- [x] **Headers & Cache Control:** Rotas `/v1/auth/*`, `/v1/privacy/*` e `/v1/admin/*` respondem `Cache-Control: no-store`; cookies `Secure=true` ativos em `APP_ENV=staging`.
- [x] **Backup & Restauração Validados:** Exportação cifrada + restauração verificada em banco limpo (`backup-verify.yml`).
- [ ] **Preenchimento de Qualificação do Controlador (Fase 10):** Substituir `[PREENCHER RAZÃO SOCIAL / CNPJ]` e `[PREENCHER E-MAIL DEDICADO]` em [`privacy-policy-draft.md`](privacy-policy-draft.md) antes de publicar para usuários reais.
- [ ] **Aprovação Jurídica Formal (Fase 10):** Validação final da Política de Privacidade, Termos de Uso, enquadramento DPO e DPAs com advogado especialista em LGPD.
- [ ] **Plano de Resposta a Incidentes (Fase 10):** Formalizar runbook de notificação à ANPD e titulares (prazo de 3 dias úteis — Res. CD/ANPD nº 15/2024).
