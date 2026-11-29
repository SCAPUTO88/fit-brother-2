package assessment

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"slices"
	"sort"
	"strings"
	"time"

	"github.com/google/uuid"

	domain "github.com/SCAPUTO88/fit-brother/internal/domain/assessment"
	"github.com/SCAPUTO88/fit-brother/internal/domain/errs"
	domainPrivacy "github.com/SCAPUTO88/fit-brother/internal/domain/privacy"
	domainS "github.com/SCAPUTO88/fit-brother/internal/domain/student"
	"github.com/SCAPUTO88/fit-brother/internal/domain/tx"
	domainU "github.com/SCAPUTO88/fit-brother/internal/domain/user"
)

type OrgAccessPort interface {
	ListActiveOrgIDsForUser(ctx context.Context, userID uuid.UUID, role string) ([]uuid.UUID, error)
	HasActiveRelationship(ctx context.Context, trainerUserID, studentID uuid.UUID) (bool, error)
}

type TextEncryptor interface {
	Encrypt(plaintext string, aad []byte) (string, error)
	Decrypt(encoded string, aad []byte) (string, error)
}

type UseCase struct {
	repo        domain.Repository
	studRepo    domainS.Repository
	orgPort     OrgAccessPort
	privacyRepo domainPrivacy.Repository
	txManager   tx.Manager
	encryptor   TextEncryptor
}

func NewUseCase(
	repo domain.Repository,
	studRepo domainS.Repository,
	orgPort OrgAccessPort,
	privacyRepo domainPrivacy.Repository,
	txManager tx.Manager,
	encryptor TextEncryptor,
) *UseCase {
	return &UseCase{
		repo:        repo,
		studRepo:    studRepo,
		orgPort:     orgPort,
		privacyRepo: privacyRepo,
		txManager:   txManager,
		encryptor:   encryptor,
	}
}

func (u *UseCase) CreateAssessment(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	studentIDStr string,
	input CreateAssessmentInput,
) (*AssessmentOutput, error) {
	stu, orgID, err := u.authorizeStudentMutation(ctx, requesterID, role, studentIDStr)
	if err != nil {
		return nil, err
	}

	method, err := domain.NormalizeMethod(input.Method)
	if err != nil {
		return nil, err
	}
	if role == domainU.RoleStudent && strings.TrimSpace(input.Method) == "" {
		method = domain.MethodSelfReport
	}

	if err := domain.ValidateOptionalMetrics(input.WeightKg, input.HeightCm, input.BodyFatPct, input.LeanMassKg); err != nil {
		return nil, err
	}

	now := time.Now().UTC()
	assessedOn := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, time.UTC)
	if trimmed := strings.TrimSpace(input.AssessedOn); trimmed != "" {
		parsed, parseErr := time.Parse("2006-01-02", trimmed)
		if parseErr != nil {
			return nil, fmt.Errorf("%w: assessed_on deve usar o formato YYYY-MM-DD", errs.ErrInvalidInput)
		}
		assessedOn = time.Date(parsed.Year(), parsed.Month(), parsed.Day(), 0, 0, 0, 0, time.UTC)
	}

	assessmentID := uuid.New()
	rawMeas := make([]domain.BodyMeasurement, 0, len(input.Measurements))
	for _, m := range input.Measurements {
		rawMeas = append(rawMeas, domain.BodyMeasurement{
			Site:    m.Site,
			ValueCm: m.ValueCm,
		})
	}
	measurements, err := domain.NormalizeMeasurements(assessmentID, rawMeas)
	if err != nil {
		return nil, err
	}
	if !domain.HasAnyAssessmentData(input.WeightKg, input.HeightCm, input.BodyFatPct, input.LeanMassKg, measurements) {
		return nil, fmt.Errorf("%w: informe ao menos uma métrica (peso, altura, %% gordura, massa magra) ou medida corporal", errs.ErrInvalidInput)
	}

	var notesEnc *string
	cleanNotes := strings.TrimSpace(input.Notes)
	if cleanNotes != "" {
		if u.encryptor == nil {
			return nil, errors.New("serviço de criptografia não configurado")
		}
		enc, encErr := u.encryptor.Encrypt(cleanNotes, assessmentAAD(assessmentID))
		if encErr != nil {
			return nil, errors.New("falha ao criptografar anotações da avaliação")
		}
		notesEnc = &enc
	}

	entity := &domain.PhysicalAssessment{
		ID:             assessmentID,
		OrganizationID: orgID,
		StudentID:      stu.ID,
		AssessorUserID: requesterID,
		AssessedOn:     assessedOn,
		Method:         method,
		WeightKg:       roundOptional(input.WeightKg),
		HeightCm:       roundOptional(input.HeightCm),
		BMI:            domain.CalculateOptionalBMI(input.WeightKg, input.HeightCm),
		BodyFatPct:     roundOptional(input.BodyFatPct),
		LeanMassKg:     roundOptional(input.LeanMassKg),
		NotesEncrypted: notesEnc,
		Measurements:   measurements,
		CreatedAt:      now,
		UpdatedAt:      now,
	}

	err = u.runInTx(ctx, func(txCtx context.Context) error {
		if createErr := u.repo.CreateAssessment(txCtx, entity); createErr != nil {
			return errors.New("falha ao salvar avaliação física")
		}
		if entity.WeightKg != nil {
			recordedAt := time.Date(
				assessedOn.Year(), assessedOn.Month(), assessedOn.Day(),
				now.Hour(), now.Minute(), now.Second(), 0, time.UTC,
			)
			wEntry := &domain.WeightEntry{
				ID:               uuid.New(),
				OrganizationID:   orgID,
				StudentID:        stu.ID,
				RecordedByUserID: requesterID,
				AssessmentID:     &entity.ID,
				WeightKg:         *entity.WeightKg,
				RecordedAt:       recordedAt,
			}
			if wErr := u.repo.CreateWeightEntry(txCtx, wEntry); wErr != nil {
				return errors.New("falha ao sincronizar histórico de peso")
			}
		}
		return nil
	})
	if err != nil {
		return nil, err
	}

	u.recordAudit(ctx, &requesterID, &orgID, "ASSESSMENT_CREATED", "physical_assessment", &entity.ID, map[string]any{
		"student_id":         stu.ID.String(),
		"method":             entity.Method,
		"measurements_count": len(entity.Measurements),
	}, input.ClientIP)

	out := u.toAssessmentOutput(entity, cleanNotes)
	return &out, nil
}

func (u *UseCase) ListAssessments(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	studentIDFilter string,
	limit int,
) ([]AssessmentOutput, error) {
	if limit <= 0 || limit > 100 {
		limit = 50
	}

	stu, activeOrgIDs, err := u.authorizeStudentRead(ctx, requesterID, role, studentIDFilter)
	if err != nil {
		return nil, err
	}

	items, err := u.repo.ListAssessmentsByStudent(ctx, stu.ID, limit)
	if err != nil {
		return nil, errors.New("falha ao listar avaliações físicas")
	}

	out := make([]AssessmentOutput, 0, len(items))
	for _, a := range items {
		if !slices.Contains(activeOrgIDs, a.OrganizationID) {
			continue
		}
		notes := u.decryptNotes(a)
		out = append(out, u.toAssessmentOutput(a, notes))
	}
	return out, nil
}

func (u *UseCase) GetAssessment(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	assessmentID uuid.UUID,
) (*AssessmentOutput, error) {
	a, err := u.repo.GetAssessmentByID(ctx, assessmentID)
	if err != nil {
		return nil, errors.New("falha ao consultar avaliação física")
	}
	if a == nil {
		return nil, fmt.Errorf("%w: avaliação física não encontrada", errs.ErrNotFound)
	}

	if role == domainU.RoleStudent {
		stu, activeOrgIDs, err := u.resolveActiveStudent(ctx, requesterID)
		if err != nil {
			return nil, err
		}
		if a.StudentID != stu.ID || !slices.Contains(activeOrgIDs, a.OrganizationID) {
			return nil, fmt.Errorf("%w: acesso negado a esta avaliação", errs.ErrForbidden)
		}
		out := u.toAssessmentOutput(a, u.decryptNotes(a))
		return &out, nil
	}

	if role != domainU.RoleTrainer && role != domainU.RoleAdmin {
		return nil, fmt.Errorf("%w: perfil sem permissão", errs.ErrForbidden)
	}

	hasRel, err := u.orgPort.HasActiveRelationship(ctx, requesterID, a.StudentID)
	if err != nil {
		return nil, errors.New("falha ao validar vínculo com o aluno")
	}
	activeOrgIDs, err := u.orgPort.ListActiveOrgIDsForUser(ctx, requesterID, role)
	if err != nil {
		return nil, errors.New("falha ao validar organizações do treinador")
	}
	if !hasRel || !slices.Contains(activeOrgIDs, a.OrganizationID) {
		return nil, fmt.Errorf("%w: acesso negado a esta avaliação", errs.ErrForbidden)
	}

	out := u.toAssessmentOutput(a, u.decryptNotes(a))
	return &out, nil
}

func (u *UseCase) DeleteAssessment(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	assessmentID uuid.UUID,
	clientIP string,
) error {
	a, err := u.repo.GetAssessmentByID(ctx, assessmentID)
	if err != nil {
		return errors.New("falha ao consultar avaliação física")
	}
	if a == nil {
		return fmt.Errorf("%w: avaliação física não encontrada", errs.ErrNotFound)
	}

	if role == domainU.RoleStudent {
		stu, activeOrgIDs, err := u.resolveActiveStudent(ctx, requesterID)
		if err != nil {
			return err
		}
		if a.StudentID != stu.ID || a.AssessorUserID != requesterID || !slices.Contains(activeOrgIDs, a.OrganizationID) {
			return fmt.Errorf("%w: você só pode excluir registros criados por você", errs.ErrForbidden)
		}
	} else if role == domainU.RoleTrainer || role == domainU.RoleAdmin {
		hasRel, relErr := u.orgPort.HasActiveRelationship(ctx, requesterID, a.StudentID)
		if relErr != nil {
			return errors.New("falha ao validar vínculo com o aluno")
		}
		activeOrgIDs, orgErr := u.orgPort.ListActiveOrgIDsForUser(ctx, requesterID, role)
		if orgErr != nil {
			return errors.New("falha ao validar organizações")
		}
		if !hasRel || !slices.Contains(activeOrgIDs, a.OrganizationID) {
			return fmt.Errorf("%w: acesso negado para remover esta avaliação", errs.ErrForbidden)
		}
	} else {
		return fmt.Errorf("%w: perfil sem permissão", errs.ErrForbidden)
	}

	if err := u.repo.DeleteAssessment(ctx, a.ID); err != nil {
		return errors.New("falha ao remover avaliação física")
	}

	u.recordAudit(ctx, &requesterID, &a.OrganizationID, "ASSESSMENT_DELETED", "physical_assessment", &a.ID, map[string]any{
		"student_id": a.StudentID.String(),
	}, clientIP)
	return nil
}

func (u *UseCase) RecordWeightEntry(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	studentIDStr string,
	input RecordWeightInput,
) (*WeightEntryOutput, error) {
	stu, orgID, err := u.authorizeStudentMutation(ctx, requesterID, role, studentIDStr)
	if err != nil {
		return nil, err
	}
	if err := domain.ValidateWeightKg(input.WeightKg); err != nil {
		return nil, err
	}

	recordedAt := time.Now().UTC()
	if trimmed := strings.TrimSpace(input.RecordedAt); trimmed != "" {
		parsed, parseErr := time.Parse(time.RFC3339, trimmed)
		if parseErr != nil {
			parsedDate, dateErr := time.Parse("2006-01-02", trimmed)
			if dateErr != nil {
				return nil, fmt.Errorf("%w: recorded_at inválido (use RFC3339 ou YYYY-MM-DD)", errs.ErrInvalidInput)
			}
			recordedAt = parsedDate.UTC()
		} else {
			recordedAt = parsed.UTC()
		}
	}

	entry := &domain.WeightEntry{
		ID:               uuid.New(),
		OrganizationID:   orgID,
		StudentID:        stu.ID,
		RecordedByUserID: requesterID,
		WeightKg:         math.Round(input.WeightKg*100) / 100,
		RecordedAt:       recordedAt,
	}
	if err := u.repo.CreateWeightEntry(ctx, entry); err != nil {
		return nil, errors.New("falha ao registrar entrada de peso")
	}

	u.recordAudit(ctx, &requesterID, &orgID, "WEIGHT_ENTRY_RECORDED", "weight_entry", &entry.ID, map[string]any{
		"student_id": stu.ID.String(),
		"weight_kg":  entry.WeightKg,
	}, input.ClientIP)

	return &WeightEntryOutput{
		ID:             entry.ID.String(),
		OrganizationID: entry.OrganizationID.String(),
		StudentID:      entry.StudentID.String(),
		WeightKg:       entry.WeightKg,
		RecordedAt:     entry.RecordedAt,
	}, nil
}

func (u *UseCase) GetStudentEvolution(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	studentIDStr string,
) (*StudentEvolutionOutput, error) {
	stu, activeOrgIDs, err := u.authorizeStudentRead(ctx, requesterID, role, studentIDStr)
	if err != nil {
		return nil, err
	}

	weightsRaw, err := u.repo.ListWeightEntriesByStudent(ctx, stu.ID, 200)
	if err != nil {
		return nil, errors.New("falha ao consultar histórico de peso")
	}
	assessmentsRaw, err := u.repo.ListAssessmentsByStudent(ctx, stu.ID, 50)
	if err != nil {
		return nil, errors.New("falha ao consultar histórico de avaliações")
	}

	now := time.Now().UTC()
	eightWeeksAgo := now.AddDate(0, 0, -56)
	weeklyRaw, err := u.repo.GetStudentWeeklyExecutionStats(ctx, stu.ID, activeOrgIDs, eightWeeksAgo)
	if err != nil {
		return nil, errors.New("falha ao consultar frequência e volume semanal")
	}
	setHistory, err := u.repo.GetStudentSetHistory(ctx, stu.ID, activeOrgIDs)
	if err != nil {
		return nil, errors.New("falha ao consultar histórico de cargas")
	}

	weightSeries := make([]WeightSeriesPoint, 0, len(weightsRaw))
	for _, w := range weightsRaw {
		if !slices.Contains(activeOrgIDs, w.OrganizationID) {
			continue
		}
		weightSeries = append(weightSeries, WeightSeriesPoint{
			Date:     w.RecordedAt.UTC().Format("2006-01-02"),
			WeightKg: w.WeightKg,
		})
	}

	scopedAssessments := make([]*domain.PhysicalAssessment, 0, len(assessmentsRaw))
	for _, a := range assessmentsRaw {
		if slices.Contains(activeOrgIDs, a.OrganizationID) {
			scopedAssessments = append(scopedAssessments, a)
		}
	}

	// Ordem cronológica para gráficos de composição e medidas
	chronoAssessments := make([]*domain.PhysicalAssessment, len(scopedAssessments))
	copy(chronoAssessments, scopedAssessments)
	sort.Slice(chronoAssessments, func(i, j int) bool {
		if !chronoAssessments[i].AssessedOn.Equal(chronoAssessments[j].AssessedOn) {
			return chronoAssessments[i].AssessedOn.Before(chronoAssessments[j].AssessedOn)
		}
		return chronoAssessments[i].CreatedAt.Before(chronoAssessments[j].CreatedAt)
	})

	compSeries := make([]BodyCompositionPoint, 0, len(chronoAssessments))
	measBySite := make(map[string][]MeasurementPoint)
	for _, a := range chronoAssessments {
		dateStr := a.AssessedOn.UTC().Format("2006-01-02")
		compSeries = append(compSeries, BodyCompositionPoint{
			Date:       dateStr,
			WeightKg:   a.WeightKg,
			BMI:        a.BMI,
			BodyFatPct: a.BodyFatPct,
			LeanMassKg: a.LeanMassKg,
		})
		for _, m := range a.Measurements {
			measBySite[m.Site] = append(measBySite[m.Site], MeasurementPoint{
				Date:    dateStr,
				ValueCm: m.ValueCm,
			})
		}
	}

	siteKeys := make([]string, 0, len(measBySite))
	for k := range measBySite {
		siteKeys = append(siteKeys, k)
	}
	sort.Strings(siteKeys)
	measurementSeries := make([]MeasurementSiteSeries, 0, len(siteKeys))
	for _, site := range siteKeys {
		label := domain.MeasurementSiteLabels[site]
		if label == "" {
			label = site
		}
		measurementSeries = append(measurementSeries, MeasurementSiteSeries{
			Site:    site,
			LabelPT: label,
			Points:  measBySite[site],
		})
	}

	weeklyOut := make([]WeeklyEvolutionPoint, 0, len(weeklyRaw))
	var sessions8w int
	var volume8w float64
	for _, wk := range weeklyRaw {
		vol := math.Round(wk.TotalVolumeKg*100) / 100
		weeklyOut = append(weeklyOut, WeeklyEvolutionPoint{
			WeekStart:     wk.WeekStart.UTC().Format("2006-01-02"),
			SessionsCount: wk.SessionsCount,
			TotalVolumeKg: vol,
			TotalSets:     wk.TotalSets,
		})
		sessions8w += wk.SessionsCount
		volume8w += vol
	}

	prsRaw := domain.BuildExercisePRs(setHistory, 8)
	prsOut := make([]ExercisePROutput, 0, len(prsRaw))
	for _, pr := range prsRaw {
		trend := make([]ExerciseTrendOutput, 0, len(pr.Trend))
		for _, pt := range pr.Trend {
			trend = append(trend, ExerciseTrendOutput{
				Date:          pt.Date,
				MaxLoadKg:     pt.MaxLoadKg,
				TotalVolumeKg: pt.TotalVolumeKg,
			})
		}
		prsOut = append(prsOut, ExercisePROutput{
			ExerciseName:   pr.ExerciseName,
			MaxLoadKg:      pr.MaxLoadKg,
			RepsAtMaxLoad:  pr.RepsAtMaxLoad,
			MaxSetVolumeKg: pr.MaxSetVolumeKg,
			AchievedAt:     pr.AchievedAt,
			Trend:          trend,
		})
	}

	assessmentsOut := make([]AssessmentOutput, 0, len(scopedAssessments))
	for _, a := range scopedAssessments {
		assessmentsOut = append(assessmentsOut, u.toAssessmentOutput(a, u.decryptNotes(a)))
	}

	summary := StudentEvolutionSummary{
		TotalAssessments:      len(assessmentsOut),
		SessionsLast8Weeks:    sessions8w,
		TotalVolumeLast8Weeks: math.Round(volume8w*100) / 100,
	}
	if len(weightSeries) > 0 {
		latest := weightSeries[len(weightSeries)-1].WeightKg
		summary.LatestWeightKg = &latest
		if len(weightSeries) > 1 {
			delta := math.Round((latest-weightSeries[0].WeightKg)*100) / 100
			summary.WeightDeltaKg = &delta
		}
	}
	for _, a := range scopedAssessments {
		if summary.LatestBMI == nil && a.BMI != nil {
			summary.LatestBMI = a.BMI
		}
		if summary.LatestBodyFatPct == nil && a.BodyFatPct != nil {
			summary.LatestBodyFatPct = a.BodyFatPct
		}
	}

	return &StudentEvolutionOutput{
		StudentID:             stu.ID.String(),
		Disclaimer:            domain.InformationalDisclaimer,
		Summary:               summary,
		WeightSeries:          weightSeries,
		BodyCompositionSeries: compSeries,
		MeasurementSeries:     measurementSeries,
		WeeklyActivity:        weeklyOut,
		PersonalRecords:       prsOut,
		Assessments:           assessmentsOut,
	}, nil
}

func (u *UseCase) GetTrainerDashboard(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
) (*TrainerDashboardOutput, error) {
	if role != domainU.RoleTrainer && role != domainU.RoleAdmin {
		return nil, fmt.Errorf("%w: apenas treinadores podem acessar o painel operacional", errs.ErrForbidden)
	}

	activeOrgIDs, err := u.orgPort.ListActiveOrgIDsForUser(ctx, requesterID, role)
	if err != nil {
		return nil, errors.New("falha ao consultar organizações do treinador")
	}

	now := time.Now().UTC()
	raw, err := u.repo.GetTrainerOperationalSnapshot(ctx, requesterID, activeOrgIDs, now)
	if err != nil {
		return nil, errors.New("falha ao calcular indicadores operacionais")
	}

	cutoff14d := now.AddDate(0, 0, -14)
	cutoff7d := now.AddDate(0, 0, -7)
	cutoffAssess30d := time.Date(now.Year(), now.Month(), now.Day()-30, 0, 0, 0, 0, time.UTC)

	var active14d, active7d, inactive14d, withoutWorkout, pendingAssess int
	studentsOut := make([]StudentOperationalStatusOutput, 0, len(raw.Students))
	for _, st := range raw.Students {
		totalWorkouts := st.ActiveAssignments + st.LegacyActivePlans
		hasActiveWorkout := totalWorkouts > 0
		if !hasActiveWorkout {
			withoutWorkout++
		}

		isActive14d := st.LastExecutionAt != nil && !st.LastExecutionAt.Before(cutoff14d)
		if isActive14d {
			active14d++
		} else {
			inactive14d++
		}
		if st.LastExecutionAt != nil && !st.LastExecutionAt.Before(cutoff7d) {
			active7d++
		}

		assessPending := st.LastAssessmentOn == nil || st.LastAssessmentOn.Before(cutoffAssess30d)
		if assessPending {
			pendingAssess++
		}

		var lastAssessStr *string
		if st.LastAssessmentOn != nil {
			s := st.LastAssessmentOn.UTC().Format("2006-01-02")
			lastAssessStr = &s
		}

		studentsOut = append(studentsOut, StudentOperationalStatusOutput{
			StudentID:         st.StudentID.String(),
			FullName:          st.FullName,
			Email:             st.Email,
			LastExecutionAt:   st.LastExecutionAt,
			LastAssessmentOn:  lastAssessStr,
			HasActiveWorkout:  hasActiveWorkout,
			ActiveWorkouts:    totalWorkouts,
			LatestWeightKg:    st.LatestWeightKg,
			IsActive14d:       isActive14d,
			AssessmentPending: assessPending,
		})
	}

	adherence7d := 0.0
	if len(raw.Students) > 0 {
		adherence7d = math.Round((float64(active7d)/float64(len(raw.Students))*100)*10) / 10
	}

	feedbacksOut := make([]RecentFeedbackOutput, 0, len(raw.RecentFeedbacks))
	for _, fb := range raw.RecentFeedbacks {
		feedbacksOut = append(feedbacksOut, RecentFeedbackOutput{
			ExecutionID:      fb.ExecutionID.String(),
			StudentID:        fb.StudentID.String(),
			StudentName:      fb.StudentName,
			SessionTitle:     fb.SessionTitle,
			DifficultyRating: fb.DifficultyRating,
			Comment:          fb.Comment,
			CreatedAt:        fb.CreatedAt,
		})
	}

	expiringOut := make([]ExpiringAssignmentOutput, 0, len(raw.ExpiringAssignments))
	for _, ex := range raw.ExpiringAssignments {
		expiringOut = append(expiringOut, ExpiringAssignmentOutput{
			AssignmentID:  ex.AssignmentID.String(),
			StudentID:     ex.StudentID.String(),
			StudentName:   ex.StudentName,
			TemplateTitle: ex.TemplateTitle,
			ValidUntil:    ex.ValidUntil.UTC().Format("2006-01-02"),
		})
	}

	return &TrainerDashboardOutput{
		TotalStudents:           len(raw.Students),
		ActiveStudents14d:       active14d,
		InactiveStudents14d:     inactive14d,
		StudentsWithoutWorkout:  withoutWorkout,
		AdherencePct7d:          adherence7d,
		ExecutionsLast7d:        raw.ExecutionsLast7d,
		PendingAssessmentsCount: pendingAssess,
		ExpiringWorkoutsCount:   len(expiringOut),
		Students:                studentsOut,
		RecentFeedbacks:         feedbacksOut,
		ExpiringAssignments:     expiringOut,
	}, nil
}

func (u *UseCase) authorizeStudentMutation(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	studentIDStr string,
) (*domainS.Student, uuid.UUID, error) {
	if role == domainU.RoleStudent {
		stu, activeOrgIDs, err := u.resolveActiveStudent(ctx, requesterID)
		if err != nil {
			return nil, uuid.Nil, err
		}
		trimmed := strings.TrimSpace(studentIDStr)
		if trimmed != "" && trimmed != "me" {
			parsedID, parseErr := uuid.Parse(trimmed)
			if parseErr != nil {
				return nil, uuid.Nil, fmt.Errorf("%w: student_id inválido", errs.ErrInvalidInput)
			}
			if parsedID != stu.ID {
				return nil, uuid.Nil, fmt.Errorf("%w: acesso negado aos dados de outro aluno", errs.ErrForbidden)
			}
		}
		if len(activeOrgIDs) == 0 {
			return nil, uuid.Nil, fmt.Errorf("%w: aluno sem organização ativa vinculada", errs.ErrForbidden)
		}
		return stu, activeOrgIDs[0], nil
	}

	if role != domainU.RoleTrainer && role != domainU.RoleAdmin {
		return nil, uuid.Nil, fmt.Errorf("%w: perfil sem permissão", errs.ErrForbidden)
	}

	targetStudentID, err := uuid.Parse(strings.TrimSpace(studentIDStr))
	if err != nil {
		return nil, uuid.Nil, fmt.Errorf("%w: student_id inválido", errs.ErrInvalidInput)
	}
	stu, err := u.studRepo.GetByID(ctx, targetStudentID)
	if err != nil {
		return nil, uuid.Nil, errors.New("falha ao consultar aluno")
	}
	if stu == nil {
		return nil, uuid.Nil, fmt.Errorf("%w: aluno não encontrado", errs.ErrNotFound)
	}

	hasRel, err := u.orgPort.HasActiveRelationship(ctx, requesterID, stu.ID)
	if err != nil {
		return nil, uuid.Nil, errors.New("falha ao validar vínculo com o aluno")
	}
	if !hasRel {
		return nil, uuid.Nil, fmt.Errorf("%w: acesso negado às avaliações deste aluno", errs.ErrForbidden)
	}

	trainerOrgIDs, err := u.orgPort.ListActiveOrgIDsForUser(ctx, requesterID, role)
	if err != nil {
		return nil, uuid.Nil, errors.New("falha ao validar organizações do treinador")
	}
	studentOrgIDs, err := u.orgPort.ListActiveOrgIDsForUser(ctx, stu.UserID, domainU.RoleStudent)
	if err != nil {
		return nil, uuid.Nil, errors.New("falha ao validar organizações do aluno")
	}

	var sharedOrg uuid.UUID
	for _, oid := range studentOrgIDs {
		if slices.Contains(trainerOrgIDs, oid) {
			sharedOrg = oid
			break
		}
	}
	if sharedOrg == uuid.Nil {
		if len(studentOrgIDs) == 0 && len(trainerOrgIDs) > 0 {
			sharedOrg = trainerOrgIDs[0]
		} else {
			return nil, uuid.Nil, fmt.Errorf("%w: treinador e aluno não compartilham organização ativa", errs.ErrForbidden)
		}
	}

	return stu, sharedOrg, nil
}

func (u *UseCase) authorizeStudentRead(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	studentIDStr string,
) (*domainS.Student, []uuid.UUID, error) {
	if role == domainU.RoleStudent {
		stu, activeOrgIDs, err := u.resolveActiveStudent(ctx, requesterID)
		if err != nil {
			return nil, nil, err
		}
		trimmed := strings.TrimSpace(studentIDStr)
		if trimmed != "" && trimmed != "me" {
			parsedID, parseErr := uuid.Parse(trimmed)
			if parseErr != nil {
				return nil, nil, fmt.Errorf("%w: student_id inválido", errs.ErrInvalidInput)
			}
			if parsedID != stu.ID {
				return nil, nil, fmt.Errorf("%w: acesso negado aos dados de outro aluno", errs.ErrForbidden)
			}
		}
		return stu, activeOrgIDs, nil
	}

	if role != domainU.RoleTrainer && role != domainU.RoleAdmin {
		return nil, nil, fmt.Errorf("%w: perfil sem permissão", errs.ErrForbidden)
	}

	targetStudentID, err := uuid.Parse(strings.TrimSpace(studentIDStr))
	if err != nil {
		return nil, nil, fmt.Errorf("%w: student_id inválido", errs.ErrInvalidInput)
	}
	stu, err := u.studRepo.GetByID(ctx, targetStudentID)
	if err != nil {
		return nil, nil, errors.New("falha ao consultar aluno")
	}
	if stu == nil {
		return nil, nil, fmt.Errorf("%w: aluno não encontrado", errs.ErrNotFound)
	}

	hasRel, err := u.orgPort.HasActiveRelationship(ctx, requesterID, stu.ID)
	if err != nil {
		return nil, nil, errors.New("falha ao validar vínculo com o aluno")
	}
	if !hasRel {
		return nil, nil, fmt.Errorf("%w: acesso negado aos dados deste aluno", errs.ErrForbidden)
	}

	activeOrgIDs, err := u.orgPort.ListActiveOrgIDsForUser(ctx, requesterID, role)
	if err != nil {
		return nil, nil, errors.New("falha ao validar organizações do treinador")
	}
	return stu, activeOrgIDs, nil
}

func (u *UseCase) resolveActiveStudent(ctx context.Context, userID uuid.UUID) (*domainS.Student, []uuid.UUID, error) {
	stu, err := u.studRepo.GetByUserID(ctx, userID)
	if err != nil {
		return nil, nil, errors.New("falha ao consultar perfil do aluno")
	}
	if stu == nil {
		return nil, nil, fmt.Errorf("%w: perfil de aluno não encontrado", errs.ErrNotFound)
	}
	activeOrgIDs, err := u.orgPort.ListActiveOrgIDsForUser(ctx, userID, domainU.RoleStudent)
	if err != nil {
		return nil, nil, errors.New("falha ao validar vínculos do aluno")
	}
	return stu, activeOrgIDs, nil
}

func (u *UseCase) decryptNotes(a *domain.PhysicalAssessment) string {
	if a.NotesEncrypted == nil || strings.TrimSpace(*a.NotesEncrypted) == "" || u.encryptor == nil {
		return ""
	}
	plain, err := u.encryptor.Decrypt(*a.NotesEncrypted, assessmentAAD(a.ID))
	if err != nil {
		return ""
	}
	return plain
}

func (u *UseCase) toAssessmentOutput(a *domain.PhysicalAssessment, decryptedNotes string) AssessmentOutput {
	measOut := make([]MeasurementOutput, 0, len(a.Measurements))
	for _, m := range a.Measurements {
		label := domain.MeasurementSiteLabels[m.Site]
		if label == "" {
			label = m.Site
		}
		measOut = append(measOut, MeasurementOutput{
			ID:      m.ID.String(),
			Site:    m.Site,
			LabelPT: label,
			ValueCm: m.ValueCm,
		})
	}
	return AssessmentOutput{
		ID:             a.ID.String(),
		OrganizationID: a.OrganizationID.String(),
		StudentID:      a.StudentID.String(),
		AssessorUserID: a.AssessorUserID.String(),
		AssessedOn:     a.AssessedOn.UTC().Format("2006-01-02"),
		Method:         a.Method,
		WeightKg:       a.WeightKg,
		HeightCm:       a.HeightCm,
		BMI:            a.BMI,
		BodyFatPct:     a.BodyFatPct,
		LeanMassKg:     a.LeanMassKg,
		Notes:          decryptedNotes,
		Measurements:   measOut,
		CreatedAt:      a.CreatedAt,
		UpdatedAt:      a.UpdatedAt,
	}
}

func (u *UseCase) runInTx(ctx context.Context, fn func(context.Context) error) error {
	if u.txManager != nil {
		return u.txManager.RunInTx(ctx, fn)
	}
	return fn(ctx)
}

func (u *UseCase) recordAudit(
	ctx context.Context,
	actorID *uuid.UUID,
	orgID *uuid.UUID,
	action, targetType string,
	targetID *uuid.UUID,
	meta map[string]any,
	clientIP string,
) {
	if u.privacyRepo == nil {
		return
	}
	rawMeta, err := json.Marshal(meta)
	if err != nil {
		rawMeta = []byte("{}")
	}
	var ipPtr *string
	if trimmed := strings.TrimSpace(clientIP); trimmed != "" {
		ipPtr = &trimmed
	}
	_ = u.privacyRepo.RecordAuditEvent(ctx, &domainPrivacy.AuditEvent{
		ID:             uuid.New(),
		ActorUserID:    actorID,
		OrganizationID: orgID,
		Action:         action,
		TargetType:     targetType,
		TargetID:       targetID,
		MetadataJSON:   string(rawMeta),
		IPAddress:      ipPtr,
		CreatedAt:      time.Now().UTC(),
	})
}

func assessmentAAD(id uuid.UUID) []byte {
	return []byte("assessment:" + id.String())
}

func roundOptional(v *float64) *float64 {
	if v == nil {
		return nil
	}
	r := math.Round(*v*100) / 100
	return &r
}
