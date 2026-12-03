# Minuta de Política de Privacidade e Termos de Uso (Fit Brother 2.0 — Fase 10)

> **AVISO OBRIGATÓRIO PRÉ-PUBLICAÇÃO:** Este texto consolida os parâmetros técnicos verificados até a **Fase 10**, porém possui campos de identificação jurídica (`[PREENCHER ...]`) e **só pode ser publicado para usuários reais após preenchimento integral e revisão/aprovação formal de advogado especialista em LGPD e Direito Digital**.

---

## Checklist de Publicação Jurídica (Preenchimento Obrigatório)
- [ ] Substituir `[PREENCHER RAZÃO SOCIAL / NOME COMPLETO E CNPJ/CPF]`
- [ ] Substituir `[PREENCHER E-MAIL DEDICADO]` (canal ativo de atendimento aos titulares / DPO)
- [ ] Confirmar janela de retenção de backups do plano contratado (7 dias no Supabase Pro padrão ou 30 dias em backups cifrados externos)
- [ ] Substituir `[PREENCHER CIDADE/UF]` no foro dos Termos de Uso
- [ ] Registrar data/versão vigente no campo `policy_version` dos registros `consent_records`

---

## PARTE I — MINUTA DE POLÍTICA DE PRIVACIDADE

### 1. Identificação do Controlador / Plataforma
- **Produto:** Fit Brother 2.0
- **Responsável / Razão Social:** `[PREENCHER RAZÃO SOCIAL / NOME COMPLETO E CNPJ/CPF]`
- **Canal de Privacidade / Encarregado (DPO — Res. CD/ANPD nº 2/2022):** `[PREENCHER E-MAIL DEDICADO, ex.: privacidade@seudominio.com]`

### 2. Quais Dados Coletamos e Para Quê
1. **Dados de cadastro e acesso:** Nome, e-mail e credenciais criptografadas (`Argon2id` + `pepper`) para autenticação, envio de convites pelo seu personal trainer e proteção contra fraudes.
2. **Dados de treino:** Fichas prescritas, séries, repetições, cargas, descanso, percepção de esforço (RPE) e comentários enviados durante os treinos.
3. **Dados físicos e biométricos (sensíveis — Art. 11 da LGPD):** Peso, altura, circunferências corporais, percentual de gordura e notas de avaliação física (cifradas em repouso com `AES-256-GCM`) fornecidos voluntariamente ou lançados pelo seu personal trainer com seu consentimento explícito. **A plataforma não realiza diagnósticos clínicos nem presta serviços médicos.**
4. **Dados técnicos e auditoria:** Endereço IP de solicitação, identificadores de correlação técnica (`X-Request-Id`) sem exposição de dados de saúde em logs e registros em `audit_events` para rastreabilidade e prevenção a incidentes.
*Minimização de dados:* O Fit Brother **não exige CPF** para cadastro, convite ou acompanhamento de treinos.

### 3. Compartilhamento e Operadores de Infraestrutura
Seus dados são compartilhados estritamente com:
- O **personal trainer / estúdio** vinculado à sua conta por meio de convite aceito;
- Provedores essenciais de infraestrutura sob contrato e dever de sigilo/segurança: **Supabase** (banco de dados PostgreSQL em São Paulo — `sa-east-1`), **Render** (execução da API), **Cloudflare** (distribuição segura e armazenamento privado de vídeos sob URL assinada temporária) e **Resend/Brevo** (envio de e-mails transacionais de convite e recuperação de senha).
**Nunca comercializamos, alugamos ou cedemos dados pessoais ou de saúde a terceiros para fins publicitários.**

### 4. Transferência Internacional de Dados (Art. 33 da LGPD)
O banco de dados principal opera preferencialmente em região brasileira (`sa-east-1`, São Paulo). Componentes de computação da API, CDN e envio de e-mails transacionais podem trafegar ou ser processados fora do Brasil (ex.: Estados Unidos ou infraestrutura global de edge), mediante cláusulas/DPAs padrão dos operadores, criptografia em trânsito (`TLS + HSTS`) e minimização de payloads.

### 5. Direitos do Titular (Art. 18 da LGPD)
Você pode exercer seus direitos diretamente no aplicativo (**Central de Privacidade**) ou pelo canal informado na Seção 1:
- Confirmação da existência de tratamento e acesso aos dados;
- Correção de dados incompletos, inexatos ou desatualizados;
- **Exportação / Portabilidade** em formato estruturado (`JSON`, via `GET /v1/privacy/export`);
- **Revogação do consentimento** para avaliações físicas;
- **Anonimização ou eliminação definitiva** da conta e dos dados pessoais vinculados (`POST /v1/privacy/anonymize`), ressalvadas as hipóteses legais de guarda mínima de registros de auditoria.

### 6. Retenção, Segurança e Incidentes (Res. CD/ANPD nº 15/2024)
- Adotamos sessões Web protegidas por cookies `HttpOnly; Secure; SameSite=Lax`, proteção CSRF, isolamento multi-tenant no banco, criptografia em trânsito e em repouso.
- Após solicitação de anonimização/exclusão definitiva, os identificadores pessoais em produção são anonimizados imediatamente e cópias em backup cifrado expiram progressivamente conforme o ciclo contratado (padrão recomendado: **até 30 dias**, alinhado à [`retention-policy.md`](retention-policy.md)).
- Em caso de incidente de segurança relevante que possa acarretar risco ou dano aos titulares, adotaremos medidas imediatas de contenção e realizaremos as comunicações cabíveis à **ANPD** e aos titulares nos termos e prazos da legislação vigente (Resolução CD/ANPD nº 15/2024).

---

## PARTE II — MINUTA DE TERMOS DE USO

1. **Objeto:** Plataforma de tecnologia para prescrição, registro e acompanhamento de treinos físicos entre profissionais de educação física e alunos maiores de 18 anos (`[definir regra específica para menores/responsáveis se aplicável]`).
2. **Ausência de Aconselhamento Médico:** O Fit Brother **não presta serviços médicos, fisioterapêuticos, nutricionais ou diagnósticos clínicos**. Gráficos de evolução, recordes pessoais (PRs) e cálculos matemáticos (como IMC) têm caráter exclusivamente informativo. Consulte médico habilitado antes de iniciar programas de atividade física.
3. **Responsabilidades do Personal Trainer / Estúdio:** Manter habilitação profissional regular quando exigida por lei (ex.: registro ativo no sistema CONFEF/CREF no Brasil), obter autorização prévia do aluno antes de registrar avaliações físicas, respeitar a confidencialidade dos dados e utilizar senhas individuais + MFA TOTP.
4. **Responsabilidades do Aluno:** Manter sigilo de suas credenciais, fornecer informações verdadeiras e respeitar seus limites físicos durante a execução dos exercícios.
5. **Disponibilidade e Segurança:** Contas envolvidas em uso abusivo, tentativa de acesso não autorizado a terceiros ou violação destes Termos poderão ser suspensas imediatamente, sem prejuízo das medidas legais cabíveis.
6. **Foro e Legislação Aplicável:** Leis da República Federativa do Brasil, eleito o foro da comarca de `[PREENCHER CIDADE/UF]`, salvo disposição legal mais benéfica aplicável ao consumidor.
