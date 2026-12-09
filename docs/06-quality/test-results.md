# Registro Contínuo de Resultados de Testes

Este arquivo registra os resultados executados ao longo das fases.

---

## Fase 0 — Baseline Inicial (2026-11-23)

- **Ambiente:** Contêiner isolado de auditoria (sem `go`, `flutter`, `dart`, `docker`, `psql`).
- **Status de execução:** Nenhum comando Go/Flutter/Docker pôde ser executado localmente neste contêiner. Detalhes completos em [`../00-discovery/baseline-test-results.md`](../00-discovery/baseline-test-results.md).

---

## Fase 1 — Security Baseline (`fix/fase-1-security-baseline`, 2026-11-24)

- **Ambiente de execução real:** GitHub Actions (`ubuntu-latest`) no repositório `SCAPUTO88/fit-brother-2` (PR `#1`, commit `785e7f9`, workflow run [`45461877292`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/45461877292)).
- **Resultados verificados na esteira CI (`5/5` jobs aprovados):**
  1. **`Lint (Go)` (`success`):** `golangci-lint` sem issues (`0`) e `gofmt -l .` limpo.
  2. **`Security Scan (Go)` (`success`):** `govulncheck ./...` com Go `1.26.11` e módulos `golang.org/x/{crypto@v0.57.0, net@v0.60.0, sync@v0.23.0, sys@v0.48.0, text@v0.42.0}` sem vulnerabilidades reportadas.
  3. **`Test (Go + Postgres)` (`success`):**
     - `go test -v -race -count=1 ./internal/...` aprovado em todos os pacotes testáveis (`application/{auth,student,video,workout}`, `domain/{student,workout}`, `adapters/http/{middleware,handler}`, `adapters/repository/postgres`, `infrastructure/{config,crypto,jwt}`).
     - `go test -v -race -count=1 -timeout 3m -tags integration ./tests/integration/...` aprovado com PostgreSQL 16 (`TestIntegrationSetup` e `TestSecurityBaselinePostgresIntegration` em `15.52s`, aplicando migrations `001`–`006` e validando isolamento de dados, treinos de aluno, upload/playback de vídeo e anonimização LGPD).
     - **Cobertura unitária (`go tool cover`):** `39.7%` total de statements (`domain/student` `93.8%`, `domain/workout` `86.4%`, `infrastructure/jwt` `79.3%`, `infrastructure/crypto` `79.2%`, `adapters/http/middleware` `75.7%`, `application/video` `74.2%`, `application/student` `72.0%`, `application/workout` `64.0%`, `application/auth` `51.9%`).
  4. **`Flutter (Analyze, Test & Web Build)` (`success`):** `flutter analyze --no-fatal-infos` (sem warnings/errors; apenas 10 `info` do SDK Flutter 3.50.1 sobre `material.dart`), `flutter test` (`widget_test.dart`) aprovado e `flutter build web --release` (`✓ Built build/web`).
  5. **`Build (Go & Docker)` (`success`):** compilação estática de `./cmd/api` e build da imagem `docker/Dockerfile` (`golang:1.26.11-alpine` → `distroless`).
- **Observação de correção capturada pelo CI:** O teste de integração com PostgreSQL detectou e permitiu corrigir um deadlock de lock `FOR UPDATE` em `RefreshUseCase.Execute` (a revogação da família comprometida passou a ocorrer após o rollback da transação).

---

## Fase 2 — Simplificação & Modernização (`feat/fase-2-simplificacao-modernizacao`, 2026-11-25)

- **Ambiente de execução real:** GitHub Actions (`ubuntu-latest`) no repositório `SCAPUTO88/fit-brother-2` (PR `#2`, commit `fc0f6db`, workflow run [`45715307808`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/45715307808)).
- **Resultados verificados na esteira CI (`6/6` jobs aprovados):**
  1. **`Lint (Go)` (`success`):** `golangci-lint` (`v1.64.8`) sem issues (`0`) e `gofmt -l .` limpo.
  2. **`Security Scan (Go)` (`success`):** `govulncheck` (`v1.2.0`) com Go `1.26.11` sem vulnerabilidades reportadas após atualização de `golang.org/x/net` para `v0.62.0` (e alinhamento MVS de `crypto@v0.58.0`, `sync@v0.24.0`, `sys@v0.49.0`, `text@v0.43.0`).
  3. **`DevSecOps (Secrets, SAST, SCA & SBOM)` (`success`):**
     - `Gitleaks` (`8.30.1`): `no leaks found`.
     - `Semgrep` (`1.186.0`): `0` findings (`0` blocking).
     - `OSV-Scanner` (`2.7.1`): `70` pacotes Go (`go.mod`) e `118` pacotes Dart/Flutter (`fit_brother_app/pubspec.lock`) analisados sem vulnerabilidades.
     - `Trivy`: SBOM CycloneDX gerado e publicado como artefato `fit-brother-sbom-cdx` (`9643 bytes`); Trivy FS (`HIGH`/`CRITICAL`) com `0` vulnerabilidades em `go.mod` e `fit_brother_app/pubspec.lock`.
  4. **`Test (Go + Postgres)` (`success`):**
     - `go test -v -race -count=1 ./internal/...` aprovado em todos os 14 pacotes testáveis (incluindo `adapters/storage` com `LocalStorage`, `adapters/http/middleware` com `RateLimiter` e `CSRFProtection`, `adapters/http` CORS e `infrastructure/config`).
     - `go test -v -race -count=1 -timeout 3m -tags integration ./tests/integration/...` aprovado com PostgreSQL 16 sem Redis nem R2 (`STORAGE_DRIVER=local`): `TestSecurityBaselinePostgresIntegration` em `17.85s` (`18.871s` pacote), incluindo o subteste `Fluxo_Web_Cookie_+_CSRF_e_LocalStorage_sem_Redis/R2` (`2.51s`).
     - **Cobertura unitária (`go tool cover`):** `42.4%` total de statements (`domain/student` `93.8%`, `domain/workout` `86.4%`, `infrastructure/jwt` `79.3%`, `infrastructure/crypto` `79.2%`, `adapters/http/middleware` `73.2%`, `application/video` `73.0%`, `application/student` `72.0%`, `infrastructure/config` `70.0%`, `application/workout` `64.0%`, `adapters/storage` `59.6%`, `application/auth` `51.9%`, `adapters/http/handler` `12.2%`, `adapters/http` `8.8%`, `adapters/repository/postgres` `6.8%`).
  5. **`Flutter (Analyze, Test & Web Build)` (`success`):** `flutter analyze --no-fatal-infos` (sem warnings/errors; apenas 10 `info` do SDK sobre `material.dart`), `flutter test` (`6` testes aprovados em `test/dio_client_test.dart`, `test/core/api/dio_client_test.dart` e `test/widget_test.dart`) e `flutter build web --release` (`✓ Built build/web`).
  6. **`Build (Go & Docker)` (`success`):** compilação estática de `./cmd/api` e build da imagem `docker/Dockerfile`.

---

## Fase 3 — Identidade, Multi-Tenancy & LGPD (`feat/fase-3-identidade-multitenancy-lgpd`, 2026-11-26)

- **Ambiente de execução real:** GitHub Actions (`ubuntu-latest`) no repositório `SCAPUTO88/fit-brother-2` (PR `#3`, commit `e41c7de`, workflow run [`45735271644`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/45735271644)).
- **Resultados verificados na esteira CI (`6/6` jobs aprovados):**
  1. **`Lint (Go)` (`success`):** `golangci-lint` (`v1.64.8`) sem issues (`0`) e `gofmt -l .` limpo.
  2. **`Security Scan (Go)` (`success`):** `govulncheck` (`v1.2.0`) com Go `1.26.11` sem vulnerabilidades reportadas.
  3. **`DevSecOps (Secrets, SAST, SCA & SBOM)` (`success`):**
     - `Gitleaks` (`8.30.1`): `no leaks found`.
     - `Semgrep` (`1.186.0`): `0` findings em `221` arquivos (`80` regras executadas).
     - `OSV-Scanner` (`2.7.1`): `70` pacotes Go (`go.mod`) e `118` pacotes Dart/Flutter (`fit_brother_app/pubspec.lock`) analisados sem vulnerabilidades conhecidas.
     - `Trivy`: SBOM CycloneDX gerado e publicado como artefato `fit-brother-sbom-cdx` (`9638 bytes`); Trivy FS (`HIGH`/`CRITICAL`) limpo em `go.mod` e `fit_brother_app/pubspec.lock`.
  4. **`Test (Go + Postgres)` (`success`):**
     - `go test -v -race -count=1 ./internal/...` aprovado em todos os `19` pacotes testáveis (incluindo `application/{auth,invitation,organization,privacy,student,video,workout}`, `infrastructure/totp` e `adapters/mailer`).
     - `go test -v -race -count=1 -timeout 3m -tags integration ./tests/integration/...` aprovado com PostgreSQL 16 (`52.377s` pacote): `TestSecurityBaselinePostgresIntegration` (`51.36s`), cobrindo `Fluxo_Web_Cookie_+_CSRF_e_LocalStorage_sem_Redis/R2` (`2.52s`) e `Fase_3_-_Identidade_Multi-Tenancy_Convites_MFA_Reset_e_LGPD` (`33.28s`, aplicando migrations `001`–`007` e validando criação sem CPF, organizações/membros, encerramento de vínculo, convite/revogação/aceite, reset de senha com revogação de sessões, consentimentos/exportação/auto-anonimização LGPD e fluxo completo de MFA TOTP com anti-replay).
     - **Cobertura unitária (`go tool cover`):** `36.9%` total de statements (`domain/student` `93.8%`, `infrastructure/totp` `91.9%`, `domain/workout` `86.4%`, `infrastructure/jwt` `79.3%`, `infrastructure/crypto` `79.2%`, `adapters/http/middleware` `73.4%`, `application/video` `73.0%`, `infrastructure/config` `67.6%`, `application/privacy` `67.5%`, `application/organization` `61.4%`, `adapters/storage` `59.6%`, `application/student` `58.7%`, `application/workout` `56.7%`, `application/invitation` `55.6%`, `application/auth` `55.3%`, `adapters/mailer` `18.2%`, `adapters/http` `7.2%`, `adapters/http/handler` `6.6%`, `adapters/repository/postgres` `3.6%`).
  5. **`Flutter (Analyze, Test & Web Build)` (`success`):** `flutter analyze --no-fatal-infos` (sem warnings/errors; apenas `14` `info`s), `flutter test` (`8` testes aprovados em `test/core/api/dio_client_test.dart`, `test/dio_client_test.dart` e `test/widget_test.dart`) e `flutter build web --release` (`✓ Built build/web`).
  6. **`Build (Go & Docker)` (`success`):** compilação estática de `./cmd/api` e build da imagem `docker/Dockerfile`.

---

## Fase 4 — Biblioteca de Exercícios (`feat/fase-4-biblioteca-exercicios`, 2026-11-26)

- **Ambiente de execução real:** GitHub Actions (`ubuntu-latest`) no repositório `SCAPUTO88/fit-brother-2` (PR `#4`, commit `fed5545`, workflow run [`45840454506`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/45840454506)).
- **Resultados verificados na esteira CI (`6/6` jobs aprovados):**
  1. **`Lint (Go)` (`success`):** `golangci-lint` (`v1.64.8`) sem issues (`0`) e `gofmt -l .` limpo.
  2. **`Security Scan (Go)` (`success`):** `govulncheck` (`v1.2.0`) com Go `1.26.11` sem vulnerabilidades reportadas.
  3. **`DevSecOps (Secrets, SAST, SCA & SBOM)` (`success`):**
     - `Gitleaks` (`8.30.1`): `no leaks found` (~`1.07 MB` analisados).
     - `Semgrep` (`1.186.0`): `0` findings em `236` arquivos (`80` regras executadas).
     - `OSV-Scanner` (`2.7.1`): `70` pacotes Go (`go.mod`) e `118` pacotes Dart/Flutter (`fit_brother_app/pubspec.lock`) analisados sem vulnerabilidades conhecidas.
     - `Trivy`: SBOM CycloneDX gerado e publicado como artefato `fit-brother-sbom-cdx` (`9631` bytes); Trivy FS (`CRITICAL,HIGH`) limpo em `go.mod` e `fit_brother_app/pubspec.lock`.
  4. **`Test (Go + Postgres)` (`success`):**
     - `go test -v -race -count=1 ./internal/...` aprovado em todos os `20` pacotes testáveis (incluindo `internal/application/catalog`, com `importer_test.go` e `usecases_test.go`).
     - `go test -v -race -count=1 -timeout 3m -tags integration ./tests/integration/...` aprovado com PostgreSQL 16 (`64.877s` pacote): `TestSecurityBaselinePostgresIntegration` (`63.86s`), cobrindo `Fluxo_Web_Cookie_+_CSRF_e_LocalStorage_sem_Redis/R2` (`2.55s`), `Fase_3_-_Identidade_Multi-Tenancy_Convites_MFA_Reset_e_LGPD` (`32.83s`) e `Fase_4_-_Biblioteca_de_Exercicios_Catalogo_PT-BR_Importador_Idempotente_e_Midia_Segura` (`12.66s`, aplicando migrations `001`–`008` e validando filtros PT-BR, seed `The Unlicense`, importador idempotente em 2 rodadas contra PostgreSQL, criação/bloqueio multi-tenant por organização e vínculo ativo vs. `ENDED`, e upload/confirmação/URL assinada de mídia).
     - **Cobertura unitária (`go tool cover`):** `36.1%` total de statements (`internal/domain/student` `93.8%`, `internal/infrastructure/totp` `91.9%`, `internal/domain/workout` `86.4%`, `internal/infrastructure/jwt` `79.3%`, `internal/infrastructure/crypto` `79.2%`, `internal/adapters/http/middleware` `73.4%`, `internal/application/video` `73.0%`, `internal/infrastructure/config` `67.6%`, `internal/application/privacy` `67.5%`, `internal/application/catalog` `67.4%`, `internal/application/organization` `61.4%`, `internal/adapters/storage` `59.6%`, `internal/application/student` `58.7%`, `internal/application/workout` `56.7%`, `internal/application/invitation` `55.6%`, `internal/application/auth` `55.3%`, `internal/adapters/mailer` `18.2%`, `internal/adapters/http` `7.0%`, `internal/adapters/http/handler` `5.3%`, `internal/adapters/repository/postgres` `2.4%`).
  5. **`Flutter (Analyze, Test & Web Build)` (`success`):** `flutter analyze --no-fatal-infos` (sem warnings/errors; apenas `17` `info`s do SDK sobre `material.dart`), `flutter test` (`10 tests passed`, incluindo os widget tests da `ExerciseCatalogScreen` para Treinador e Aluno) e `flutter build web --release` (`✓ Built build/web`).
  6. **`Build (Go & Docker)` (`success`):** compilação estática de `./cmd/api` e build da imagem `docker/Dockerfile`.

---

## Fase 5 — Workout Builder (`feat/fase-5-workout-builder`, 2026-11-27)

- **Ambiente de execução real:** GitHub Actions (`ubuntu-latest`) no repositório `SCAPUTO88/fit-brother-2` (PR `#5`, commit `8d86a43`, workflow run [`46015141865`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/46015141865)).
- **Resultados verificados na esteira CI (`6/6` jobs aprovados):**
  1. **`Lint (Go)` (`success`):** `golangci-lint` (`v1.64.8`) sem issues (`0`) e `gofmt -l .` limpo.
  2. **`Security Scan (Go)` (`success`):** `govulncheck` (`v1.2.0`) com Go `1.26.11` sem vulnerabilidades reportadas.
  3. **`DevSecOps (Secrets, SAST, SCA & SBOM)` (`success`):**
     - `Gitleaks` (`8.30.1`): `no leaks found` (~`1.29 MB` analisados).
     - `Semgrep` (`1.186.0`): `0` findings (`0` blocking) em `248` targets (`80` regras executadas).
     - `OSV-Scanner` (`2.7.1`): `70` pacotes Go (`go.mod`) e `118` pacotes Dart/Flutter (`fit_brother_app/pubspec.lock`) analisados sem vulnerabilidades exploráveis.
     - `Trivy`: SBOM CycloneDX gerado e publicado como artefato `fit-brother-sbom-cdx` (`9629` bytes); Trivy FS (`CRITICAL,HIGH`) limpo em `go.mod` e `fit_brother_app/pubspec.lock`.
  4. **`Test (Go + Postgres)` (`success`):**
     - `go test -v -race -count=1 ./internal/...` aprovado em todos os `20` pacotes testáveis (incluindo `internal/domain/workout` com `builder_test.go` e `internal/application/workout` com `builder_usecases_test.go`).
     - `go test -v -race -count=1 -timeout 3m -tags integration ./tests/integration/...` aprovado com PostgreSQL 16 (`94.131s` pacote): `TestSecurityBaselinePostgresIntegration` (`93.11s`), cobrindo `Fluxo_Web_Cookie_+_CSRF_e_LocalStorage_sem_Redis/R2` (`3.21s`), `Fase_3_-_Identidade_Multi-Tenancy_Convites_MFA_Reset_e_LGPD` (`41.71s`), `Fase_4_-_Biblioteca_de_Exercicios_Catalogo_PT-BR_Importador_Idempotente_e_Midia_Segura` (`16.01s`) e `Fase_5_-_Workout_Builder_Templates_Clonagem_Versoes_Imutaveis_e_Atribuicao` (`12.83s`, aplicando migrations `001`–`009` e validando `has_video:true`, bloqueio de exercício customizado cross-tenant, criação de template com mídia confirmada, atribuição de versão `v1`, edição de rascunho + publicação `v2` sem corromper `v1`, trigger SQL de imutabilidade em `workout_versions`, clonagem independente, URL assinada de demonstração e bloqueio multi-tenant/RBAC).
     - **Cobertura unitária (`go tool cover`):** `35.0%` total de statements (`internal/domain/student` `93.8%`, `internal/infrastructure/totp` `91.9%`, `internal/domain/workout` `89.5%`, `internal/infrastructure/jwt` `79.3%`, `internal/infrastructure/crypto` `79.2%`, `internal/adapters/http/middleware` `73.4%`, `internal/application/video` `73.0%`, `internal/infrastructure/config` `67.6%`, `internal/application/privacy` `67.5%`, `internal/application/catalog` `67.4%`, `internal/application/organization` `61.4%`, `internal/adapters/storage` `59.6%`, `internal/application/student` `58.7%`, `internal/application/invitation` `55.6%`, `internal/application/auth` `55.3%`, `internal/application/workout` `51.7%`, `internal/adapters/mailer` `18.2%`, `internal/adapters/http` `6.8%`, `internal/adapters/http/handler` `4.2%`, `internal/adapters/repository/postgres` `1.9%`).
  5. **`Flutter (Analyze, Test & Web Build)` (`success`):** `flutter analyze --no-fatal-infos` (sem warnings/errors; `22` `info`s do SDK sobre `material.dart`), `flutter test` (`12 tests passed`, incluindo widget tests de `WorkoutTemplatesScreen` e `PlanDetailScreen` validando abertura de mídia assinada via `hasVideo=true`) e `flutter build web --release` (`✓ Built build/web`).
  6. **`Build (Go & Docker)` (`success`):** compilação estática de `./cmd/api` e build da imagem `docker/Dockerfile`.

---

## Fase 6 — Experiência do Aluno (`feat/fase-6-experiencia-aluno`, 2026-11-28)

- **Ambiente de execução real:** GitHub Actions (`ubuntu-latest`) no repositório `SCAPUTO88/fit-brother-2` (PR `#6`, commit `d7c8922`, workflow run [`46183832057`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/46183832057)).
- **Resultados verificados na esteira CI (`6/6` jobs aprovados):**
  1. **`Lint (Go)` (`success`):** `golangci-lint` (`v1.64.8`) sem issues (`0`) e `gofmt -l .` limpo.
  2. **`Security Scan (Go)` (`success`):** `govulncheck` (`v1.2.0`) com Go `1.26.11` sem vulnerabilidades reportadas (`0 vulnerabilities`).
  3. **`DevSecOps (Secrets, SAST, SCA & SBOM)` (`success`):**
     - `Gitleaks` (`8.30.1`): `no leaks found` (~`1.45 MB` analisados).
     - `Semgrep` (`1.186.0`): `0` findings (`0` blocking) em `260` targets (`80` regras executadas).
     - `OSV-Scanner` (`2.7.1`): `70` pacotes Go (`go.mod`) e `118` pacotes Dart/Flutter (`fit_brother_app/pubspec.lock`) analisados sem vulnerabilidades conhecidas.
     - `Trivy`: SBOM CycloneDX gerado e publicado como artefato `fit-brother-sbom-cdx` (`9637` bytes); Trivy FS (`CRITICAL,HIGH`) limpo em `go.mod` e `fit_brother_app/pubspec.lock`.
  4. **`Test (Go + Postgres)` (`success`):**
     - `go test -v -race -count=1 ./internal/...` aprovado em todos os `22` pacotes testáveis (incluindo `internal/domain/execution` e `internal/application/execution`).
     - `go test -v -race -count=1 -timeout 3m -tags integration ./tests/integration/...` aprovado com PostgreSQL 16 (`107.219s` pacote): `TestSecurityBaselinePostgresIntegration` (`106.19s`), cobrindo `Fluxo_Web_Cookie_+_CSRF_e_LocalStorage_sem_Redis/R2` (`3.21s`), `Fase_3_-_Identidade_Multi-Tenancy_Convites_MFA_Reset_e_LGPD` (`41.64s`), `Fase_4_-_Biblioteca_de_Exercicios_Catalogo_PT-BR_Importador_Idempotente_e_Midia_Segura` (`16.01s`), `Fase_5_-_Workout_Builder_Templates_Clonagem_Versoes_Imutaveis_e_Atribuicao` (`12.89s`) e `Fase_6_-_Experiencia_do_Aluno_Execucao_Idempotente_Series_Feedback_e_Anti-BOLA` (`12.82s`, aplicando migrations `001`–`010` e validando `/v1/student/today`, execução idempotente `201 Created` → replay `200 OK` com `idempotent_replay: true`, registro de séries/carga/RPE, feedback pós-treino, histórico/detalhe e bloqueio anti-BOLA cross-student).
     - **Cobertura unitária (`go tool cover`):** `35.5%` total de statements (`internal/domain/student` `93.8%`, `internal/infrastructure/totp` `91.9%`, `internal/domain/workout` `89.5%`, `internal/domain/execution` `85.1%`, `internal/infrastructure/jwt` `79.3%`, `internal/infrastructure/crypto` `79.2%`, `internal/adapters/http/middleware` `73.4%`, `internal/application/video` `73.0%`, `internal/infrastructure/config` `67.6%`, `internal/application/privacy` `67.5%`, `internal/application/catalog` `67.4%`, `internal/application/organization` `61.4%`, `internal/adapters/storage` `59.6%`, `internal/application/execution` `58.7%`, `internal/application/student` `58.7%`, `internal/application/invitation` `55.6%`, `internal/application/auth` `55.3%`, `internal/application/workout` `51.7%`, `internal/adapters/mailer` `18.2%`, `internal/adapters/http` `6.7%`, `internal/adapters/http/handler` `4.0%`, `internal/adapters/repository/postgres` `1.7%`).
  5. **`Flutter (Analyze, Test & Web Build)` (`success`):** `flutter analyze --no-fatal-infos` (sem warnings/errors; `25` `info`s), `flutter test` (`14 tests passed`, incluindo widget tests de `StudentShellScreen` e `WorkoutExecutionScreen` validando timer de descanso, fila offline preservando `client_idempotency_key` e replay idempotente) e `flutter build web --release` (`✓ Built build/web`).
  6. **`Build (Go & Docker)` (`success`):** compilação estática de `./cmd/api` e build da imagem `docker/Dockerfile`.

---

## Fase 7 — Avaliações e Evolução (`feat/fase-7-avaliacoes-evolucao`, 2026-11-29)

- **Ambiente de execução real:** GitHub Actions (`ubuntu-latest`) no repositório `SCAPUTO88/fit-brother-2` (PR `#7`, commit `6cdc4f9`, workflow run [`46316803869`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/46316803869)).
- **Resultados verificados na esteira CI (`6/6` jobs aprovados):**
  1. **`Lint (Go)` (`success`):** `golangci-lint` (`v1.64.8`) sem issues (`0`) e `gofmt -l .` limpo.
  2. **`Security Scan (Go)` (`success`):** `govulncheck` (`v1.2.0`) com Go `1.26.11` sem vulnerabilidades exploráveis reportadas.
  3. **`DevSecOps (Secrets, SAST, SCA & SBOM)` (`success`):**
     - `Gitleaks` (`8.30.1`): `no leaks found` (~`1.62 MB` analisados).
     - `Semgrep` (`1.186.0`): `0` findings (`0` blocking) em `271` targets (`80` regras executadas).
     - `OSV-Scanner` (`2.7.1`): `70` pacotes Go (`go.mod`) e `118` pacotes Dart/Flutter (`fit_brother_app/pubspec.lock`) analisados sem vulnerabilidades acionáveis.
     - `Trivy`: SBOM CycloneDX gerado e publicado como artefato `fit-brother-sbom-cdx` (`9634` bytes); Trivy FS (`CRITICAL,HIGH`) limpo em `go.mod` e `fit_brother_app/pubspec.lock`.
  4. **`Test (Go + Postgres)` (`success`):**
     - `go test -v -race -count=1 ./internal/...` aprovado em todos os `24` pacotes testáveis (incluindo `internal/domain/assessment` e `internal/application/assessment`).
     - `go test -v -race -count=1 -timeout 3m -tags integration ./tests/integration/...` aprovado com PostgreSQL 16 (`83.983s` pacote): `TestSecurityBaselinePostgresIntegration` (`82.96s`), cobrindo `Fluxo_Web_Cookie_+_CSRF_e_LocalStorage_sem_Redis/R2` (`2.31s`), `Fase_3_-_Identidade_Multi-Tenancy_Convites_MFA_Reset_e_LGPD` (`29.73s`), `Fase_4_-_Biblioteca_de_Exercicios_Catalogo_PT-BR_Importador_Idempotente_e_Midia_Segura` (`11.68s`), `Fase_5_-_Workout_Builder_Templates_Clonagem_Versoes_Imutaveis_e_Atribuicao` (`9.49s`), `Fase_6_-_Experiencia_do_Aluno_Execucao_Idempotente_Series_Feedback_e_Anti-BOLA` (`9.07s`) e `14._Fase_7_-_Avaliacoes_Flexiveis_Evolucao_PRs_Painel_do_Trainer_e_Anti-BOLA` (`6.87s`, aplicando migrations `001`–`011` e validando rejeição `400` de avaliação vazia, avaliação parcial flexível com criptografia AES-256-GCM em `notes_encrypted`, cálculo numérico de IMC sem diagnóstico clínico, sincronização em `weight_entries` + pesagem rápida `/v1/weight-entries`, evolução consolidada com séries/PRs/disclaimer não-clínico, painel operacional `/v1/dashboard/trainer` e bloqueio anti-BOLA estrito).
     - **Cobertura unitária (`go tool cover`):** `35.8%` total de statements (`internal/domain/student` `93.8%`, `internal/infrastructure/totp` `91.9%`, `internal/domain/workout` `89.5%`, `internal/domain/execution` `85.1%`, `internal/domain/assessment` `84.5%`, `internal/infrastructure/jwt` `79.3%`, `internal/infrastructure/crypto` `79.2%`, `internal/adapters/http/middleware` `73.4%`, `internal/application/video` `73.0%`, `internal/infrastructure/config` `67.6%`, `internal/application/privacy` `67.5%`, `internal/application/catalog` `67.4%`, `internal/application/organization` `61.4%`, `internal/adapters/storage` `59.6%`, `internal/application/execution` `58.7%`, `internal/application/student` `58.7%`, `internal/application/invitation` `55.6%`, `internal/application/auth` `55.3%`, `internal/application/workout` `51.7%`, `internal/application/assessment` `51.5%`, `internal/adapters/mailer` `18.2%`, `internal/adapters/http` `6.5%`, `internal/adapters/http/handler` `3.6%`, `internal/adapters/repository/postgres` `1.5%`).
  5. **`Flutter (Analyze, Test & Web Build)` (`success`):** `flutter analyze --no-fatal-infos` (sem warnings/errors; `31` `info`s), `flutter test` (`16 tests passed`, incluindo widget tests da `StudentEvolutionScreen` e do `DashboardScreen` operacional do Personal Trainer) e `flutter build web --release` (`✓ Built build/web`).
  6. **`Build (Go & Docker)` (`success`):** compilação estática de `./cmd/api` e build da imagem `docker/Dockerfile`.

---

## Fase 8 — Modernização Visual & PWA (`feat/fase-8-modernizacao-visual-pwa`, 2026-11-30)

- **Ambiente de execução real:** GitHub Actions (`ubuntu-latest`) no repositório `SCAPUTO88/fit-brother-2` (PR `#8`, commit `1f97afd`, workflow run [`46347543612`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/46347543612)).
- **Resultados verificados na esteira CI (`6/6` jobs aprovados):**
  1. **`Lint (Go)` (`success`):** `golangci-lint` (`v1.64.8`) e `gofmt -l .` limpos.
  2. **`Security Scan (Go)` (`success`):** `govulncheck` (`v1.2.0`) com Go `1.26.11` sem vulnerabilidades reportadas.
  3. **`DevSecOps (Secrets, SAST, SCA & SBOM)` (`success`):**
     - `Gitleaks` (`8.30.1`): `no leaks found` (~`1.72 MB` analisados).
     - `Semgrep` (`1.186.0`): `0 findings` em `275` arquivos (`85` regras executadas).
     - `OSV-Scanner` (`2.7.1`): `0` pacotes vulneráveis conhecidos.
     - `Trivy`: SBOM CycloneDX publicado como artefato `fit-brother-sbom-cdx` (`9636` bytes); Trivy FS (`CRITICAL,HIGH`) limpo em `gomod` e `pub`.
  4. **`Test (Go + Postgres)` (`success`):**
     - `go test -v -race -count=1 ./internal/...` aprovado nos `24` pacotes testáveis (cobertura total de `35.8%` statements).
     - `go test -v -race -count=1 -timeout 3m -tags integration ./tests/integration/...` aprovado com PostgreSQL 16 (`119.162s` pacote; `TestSecurityBaselinePostgresIntegration` em `118.13s`).
  5. **`Flutter (Analyze, Test & Web Build)` (`success`):**
     - `flutter analyze --no-fatal-infos`: sem warnings/errors (`36` `info`s de deprecação SDK).
     - `flutter test`: `21 tests passed`, incluindo os 5 novos testes de `test/phase8_design_pwa_test.dart` (conformidade WCAG 2.2 AA para Dark/Light tokens incluindo `onStatus`, alternância dinâmica via `ThemeModeToggleButton`, layout desktop sidebar vs mobile drawer no `TrainerScaffold`, layout desktop `NavigationRail` vs mobile `NavigationBar` no `StudentShellScreen` e validações de `web/manifest.json`, `web/index.html`, `web/flutter_bootstrap.js` e `web/sw.js`).
     - `flutter build web --release`: `✓ Built build/web`.
  6. **`Build (Go & Docker)` (`success`):** compilação estática de `./cmd/api` e build da imagem `docker/Dockerfile`.

---

## Fase 9 — Infraestrutura & Homologação (`feat/fase-9-infraestrutura-homologacao`, 2026-11-30)

- **Ambiente de execução real:** GitHub Actions (`ubuntu-latest`) no repositório `SCAPUTO88/fit-brother-2` (PR `#9`, commit `85480fa`, workflow runs [`46521756427`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/46521756427) e [`46521756407`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/46521756407)).
- **Resultados verificados na esteira CI (`6/6` jobs aprovados em [`46521756427`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/46521756427)):**
  1. **`Lint (Go)` (`success`):** `golangci-lint` e `gofmt -l .` limpos.
  2. **`Security Scan (Go)` (`success`):** `govulncheck` (`v1.2.0`) sem vulnerabilidades reportadas (`No vulnerabilities found.`).
  3. **`DevSecOps (Secrets, SAST, SCA & SBOM)` (`success`):**
     - `Gitleaks` (`8.30.1`): `no leaks found`.
     - `Semgrep` (`1.186.0`): `0 findings` em `284` arquivos (`85` regras executadas).
     - `OSV-Scanner` (`2.7.1`): limpo em Go e Dart/Flutter.
     - `Trivy` (`v0.36.0`): `Clean (no security findings detected)` e SBOM CycloneDX publicado como artefato `fit-brother-sbom-cdx` (`9637` bytes).
  4. **`Test (Go + Postgres)` (`success`):**
     - `go test -v -race -count=1 ./internal/...` aprovado (`36.6%` total de statements, incluindo os novos testes unitários de `internal/infrastructure/config` e `internal/adapters/http/middleware`).
     - `go test -v -race -count=1 -timeout 3m -tags integration ./tests/integration/...` aprovado com PostgreSQL 16 (`TestHealthObservabilityAndStagingHardeningIntegration` em `17.14s` cobrindo `/v1/health/live`, `/v1/health` UP/DOWN sem vazamento de DSN, `X-Request-Id`, cookies `Secure`, `HSTS`, `Cache-Control: no-store` e RBAC em `/v1/admin/metrics`; e `TestSecurityBaselinePostgresIntegration` em `122.24s`).
  5. **`Flutter (Analyze, Test & Web Build)` (`success`):** `flutter analyze --no-fatal-infos` sem warnings/errors, `flutter test` (`21 tests passed`) e `flutter build web --release` (`✓ Built build/web`).
  6. **`Build (Go & Docker)` (`success`):** compilação estática de `./cmd/api` e build da imagem `docker/Dockerfile`.
- **Resultados verificados em `Backup & Restore Verification` ([`46521756407`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/46521756407)):**
  - Ferramentas `pg_dump` / `pg_restore` `16.16` alinhadas via `/usr/lib/postgresql/16/bin` contra `postgres:16-alpine`.
  - Migrations `001`–`011` aplicadas (`versão=11, dirty=false`) e guardrails de `scripts/migrate.go down` validados (saída `1` quando `APP_ENV=staging` e quando `--i-know-this-wipes-data` é omitido).
  - Backup custom cifrado com OpenSSL `AES-256-CBC` + `PBKDF2` (`102064` bytes, `.sha256` validado) restaurado em `fitbrother_restore_target` (`schema_version=11, users=2, students=1, exercise_catalog=32, workout_assignments=1, executed_workout_sessions=1, set_logs=1, physical_assessments=1`) com **`RTO_SECONDS=1`**.

---

## Fase 10 — Production Readiness (`feat/fase-10-production-readiness`, 2026-12-03)

- **Ambiente de execução real:** GitHub Actions (`ubuntu-latest`) no repositório `SCAPUTO88/fit-brother-2` (PR `#10`, commit `be260f9`, workflow runs [`47049595576`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/47049595576) e [`47049595564`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/47049595564)).
- **Resultados verificados na esteira CI (`6/6` jobs aprovados em [`47049595576`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/47049595576)):**
  1. **`Lint (Go)` (`success`):** `golangci-lint` e `gofmt -l .` limpos.
  2. **`Security Scan (Go)` (`success`):** `govulncheck` (`v1.2.0`) sem vulnerabilidades reportadas (`No vulnerabilities found.`).
  3. **`DevSecOps (Secrets, SAST, SCA & SBOM)` (`success`):**
     - `Gitleaks` (`8.30.1`): `no leaks found`.
     - `Semgrep` (`1.186.0`): `0 findings` em `293` arquivos (`85` regras executadas).
     - `OSV-Scanner` (`2.7.1`): limpo em Go e Dart/Flutter.
     - `Trivy` (`v0.36.0`): `Clean (no security findings detected)` e SBOM CycloneDX publicado como artefato `fit-brother-sbom-cdx` (`9644` bytes).
  4. **`Test (Go + Postgres)` (`success`):**
     - `go test -v -race -count=1 ./internal/...` aprovado (`37.1%` total de statements, incluindo `TestValidateProductionReadinessPassesForValidConfig`, `TestValidateProductionReadinessFlagsCriticalBlockers`, `TestValidateProductionReadinessEmitsWarningsForOptionalServices` em `internal/infrastructure/config/readiness_test.go` e `TestSecurityHeadersWithConfigAndRequireRole` validando `Content-Security-Policy` em `internal/adapters/http/middleware/auth_middleware_test.go`).
     - `go test -v -race -count=1 -timeout 3m -tags integration ./tests/integration/...` aprovado com PostgreSQL 16 (`TestHealthObservabilityAndStagingHardeningIntegration` em `13.69s` e `TestSecurityBaselinePostgresIntegration` em `93.57s`).
  5. **`Flutter (Analyze, Test & Web Build)` (`success`):** `flutter analyze --no-fatal-infos` sem warnings/errors, `flutter test` (`21 tests passed`) e `flutter build web --release` (`✓ Built build/web`).
  6. **`Build (Go & Docker)` (`success`):** compilação estática de `./cmd/api` e build da imagem `docker/Dockerfile`.
- **Resultados verificados em `OWASP ZAP DAST` ([`47049595564`](https://github.com/SCAPUTO88/fit-brother-2/actions/runs/47049595564)):**
  - Smoke & Security Headers (`scripts/smoke_staging.sh`): Liveness `200`, Readiness + Security Headers `200`, `/v1/admin/metrics` anônimo `401` + `Cache-Control: no-store`, e bloqueio de CORS para origem inválida aprovados.
  - `OWASP ZAP API Scan` (`ghcr.io/zaproxy/zaproxy:stable`, `openapi-dast.yaml`, `266` URLs, `PASS: 119`): **`High=0, Medium=0, Low=1` (`90004` Cross-Origin-Resource-Policy, 4 ocorrências), `Info=4`**, artefato `fit-brother-zap-dast-report` (`38087` bytes).
