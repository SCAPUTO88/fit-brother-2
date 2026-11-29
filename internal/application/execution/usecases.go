package execution

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/SCAPUTO88/fit-brother/internal/domain/errs"
	domainExec "github.com/SCAPUTO88/fit-brother/internal/domain/execution"
	domainPrivacy "github.com/SCAPUTO88/fit-brother/internal/domain/privacy"
	domainS "github.com/SCAPUTO88/fit-brother/internal/domain/student"
	"github.com/SCAPUTO88/fit-brother/internal/domain/tx"
	domainU "github.com/SCAPUTO88/fit-brother/internal/domain/user"
	domainWorkout "github.com/SCAPUTO88/fit-brother/internal/domain/workout"
)

type OrgAccessPort interface {
	ListActiveOrgIDsForUser(ctx context.Context, userID uuid.UUID, role string) ([]uuid.UUID, error)
	HasActiveRelationship(ctx context.Context, trainerUserID, studentID uuid.UUID) (bool, error)
}

type UseCase struct {
	execRepo    domainExec.Repository
	builderRepo domainWorkout.BuilderRepository
	studRepo    domainS.Repository
	orgPort     OrgAccessPort
	privacyRepo domainPrivacy.Repository
	txManager   tx.Manager
}

func NewUseCase(
	execRepo domainExec.Repository,
	builderRepo domainWorkout.BuilderRepository,
	studRepo domainS.Repository,
	orgPort OrgAccessPort,
	privacyRepo domainPrivacy.Repository,
	txManager tx.Manager,
) *UseCase {
	return &UseCase{
		execRepo:    execRepo,
		builderRepo: builderRepo,
		studRepo:    studRepo,
		orgPort:     orgPort,
		privacyRepo: privacyRepo,
		txManager:   txManager,
	}
}

func (u *UseCase) GetTodayDashboard(ctx context.Context, requesterID uuid.UUID, role string) (*TodayDashboardOutput, error) {
	if role != domainU.RoleStudent {
		return nil, fmt.Errorf("%w: apenas alunos podem acessar o painel diário", errs.ErrForbidden)
	}

	stu, activeOrgIDs, err := u.resolveActiveStudent(ctx, requesterID)
	if err != nil {
		return nil, err
	}

	assignments, err := u.builderRepo.ListAssignmentsByStudent(ctx, stu.ID)
	if err != nil {
		return nil, errors.New("falha ao consultar treinos atribuídos do aluno")
	}

	now := time.Now().UTC()
	todayWeekday := int(now.Weekday())

	activeList := make([]TodayAssignmentItem, 0)
	var suggested *TodaySuggestionOutput

	for _, a := range assignments {
		if a.Status != domainWorkout.AssignmentStatusActive {
			continue
		}
		if !slices.Contains(activeOrgIDs, a.OrganizationID) {
			continue
		}

		activeList = append(activeList, TodayAssignmentItem{
			ID:            a.ID.String(),
			TemplateTitle: a.TemplateTitle,
			Goal:          a.Goal,
			VersionNumber: a.VersionNumber,
			SessionCount:  len(a.SnapshotStructure.Sessions),
			Status:        a.Status,
		})

		if len(a.SnapshotStructure.Sessions) == 0 {
			continue
		}

		for _, sess := range a.SnapshotStructure.Sessions {
			if sess.DayOfWeek == todayWeekday && (suggested == nil || !suggested.ExactDayMatch) {
				suggested = buildSuggestionOutput(a, sess, true)
				break
			}
		}

		if suggested == nil {
			suggested = buildSuggestionOutput(a, a.SnapshotStructure.Sessions[0], false)
		}
	}

	weekStart := now.AddDate(0, 0, -7)
	weeklyCount, err := u.execRepo.CountCompletedSince(ctx, stu.ID, weekStart)
	if err != nil {
		return nil, errors.New("falha ao calcular resumo semanal do aluno")
	}

	recentRaw, err := u.execRepo.ListByStudent(ctx, stu.ID, 10)
	if err != nil {
		return nil, errors.New("falha ao listar execuções recentes")
	}
	recentOut := make([]ExecutedSessionOutput, 0, len(recentRaw))
	for _, ex := range recentRaw {
		if !slices.Contains(activeOrgIDs, ex.OrganizationID) {
			continue
		}
		recentOut = append(recentOut, toExecutionOutput(ex))
	}

	return &TodayDashboardOutput{
		StudentID:            stu.ID.String(),
		TodayWeekday:         todayWeekday,
		WeeklyCompletedCount: weeklyCount,
		SuggestedWorkout:     suggested,
		ActiveAssignments:    activeList,
		RecentExecutions:     recentOut,
	}, nil
}

func (u *UseCase) RecordExecution(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	input RecordExecutionInput,
) (*RecordExecutionOutput, error) {
	if role != domainU.RoleStudent {
		return nil, fmt.Errorf("%w: apenas alunos podem registrar execuções de treino", errs.ErrForbidden)
	}

	idempotencyKey, err := domainExec.NormalizeIdempotencyKey(input.ClientIdempotencyKey)
	if err != nil {
		return nil, err
	}

	assignmentID, err := uuid.Parse(strings.TrimSpace(input.AssignmentID))
	if err != nil {
		return nil, fmt.Errorf("%w: assignment_id inválido", errs.ErrInvalidInput)
	}

	if err := domainExec.ValidateDayIndex(input.DayIndex); err != nil {
		return nil, err
	}
	if err := domainExec.ValidateRPE(input.RPE); err != nil {
		return nil, err
	}
	if input.Feedback != nil {
		if err := domainExec.ValidateDifficultyRating(input.Feedback.DifficultyRating); err != nil {
			return nil, err
		}
	}

	stu, activeOrgIDs, err := u.resolveActiveStudent(ctx, requesterID)
	if err != nil {
		return nil, err
	}

	assignment, err := u.builderRepo.GetAssignmentByID(ctx, assignmentID)
	if err != nil {
		return nil, errors.New("falha ao carregar atribuição de treino")
	}
	if assignment == nil {
		return nil, fmt.Errorf("%w: atribuição de treino não encontrada", errs.ErrNotFound)
	}
	if assignment.StudentID != stu.ID {
		return nil, fmt.Errorf("%w: esta atribuição não pertence ao aluno autenticado", errs.ErrForbidden)
	}
	if !slices.Contains(activeOrgIDs, assignment.OrganizationID) {
		return nil, fmt.Errorf("%w: vínculo inativo com a organização do treino", errs.ErrForbidden)
	}

	var sessionUUID *uuid.UUID
	if trimmed := strings.TrimSpace(input.SessionID); trimmed != "" {
		parsed, parseErr := uuid.Parse(trimmed)
		if parseErr != nil {
			return nil, fmt.Errorf("%w: session_id inválido", errs.ErrInvalidInput)
		}
		sessionUUID = &parsed
	}

	snapshotExercises := make(map[uuid.UUID]domainWorkout.TemplateExercise)
	sessionTitle := strings.TrimSpace(input.SessionTitle)
	for _, s := range assignment.SnapshotStructure.Sessions {
		if sessionUUID != nil && s.ID == *sessionUUID && sessionTitle == "" {
			sessionTitle = s.Title
		}
		for _, ex := range s.Exercises {
			snapshotExercises[ex.ID] = ex
		}
	}

	now := time.Now().UTC()
	startedAt := now
	if input.StartedAt != nil && !input.StartedAt.IsZero() {
		startedAt = input.StartedAt.UTC()
	}
	finishedAt := now
	if input.FinishedAt != nil && !input.FinishedAt.IsZero() {
		finishedAt = input.FinishedAt.UTC()
	}
	if finishedAt.Before(startedAt) {
		return nil, fmt.Errorf("%w: finished_at não pode ser anterior a started_at", errs.ErrInvalidInput)
	}

	execID := uuid.New()
	rawLogs := make([]domainExec.SetLog, 0, len(input.SetLogs))
	for _, slIn := range input.SetLogs {
		var exUUID *uuid.UUID
		if trimmed := strings.TrimSpace(slIn.ExerciseID); trimmed != "" {
			parsed, parseErr := uuid.Parse(trimmed)
			if parseErr != nil {
				return nil, fmt.Errorf("%w: exercise_id inválido na série", errs.ErrInvalidInput)
			}
			exUUID = &parsed
		}
		var catUUID *uuid.UUID
		if trimmed := strings.TrimSpace(slIn.CatalogExerciseID); trimmed != "" {
			parsed, parseErr := uuid.Parse(trimmed)
			if parseErr != nil {
				return nil, fmt.Errorf("%w: catalog_exercise_id inválido na série", errs.ErrInvalidInput)
			}
			catUUID = &parsed
		}
		exName := strings.TrimSpace(slIn.ExerciseName)
		if exUUID != nil {
			if snapEx, ok := snapshotExercises[*exUUID]; ok {
				if exName == "" {
					exName = snapEx.Name
				}
				if catUUID == nil && snapEx.CatalogExerciseID != nil {
					catUUID = snapEx.CatalogExerciseID
				}
			}
		}

		rawLogs = append(rawLogs, domainExec.SetLog{
			ExerciseID:        exUUID,
			CatalogExerciseID: catUUID,
			ExerciseName:      exName,
			SetNumber:         slIn.SetNumber,
			RepsDone:          slIn.RepsDone,
			LoadKg:            slIn.LoadKg,
			Completed:         slIn.Completed,
		})
	}

	normalizedLogs, err := domainExec.ValidateAndNormalizeSetLogs(execID, rawLogs)
	if err != nil {
		return nil, err
	}

	sessionEntity := &domainExec.ExecutedWorkoutSession{
		ID:                   execID,
		AssignmentID:         assignment.ID,
		StudentID:            stu.ID,
		OrganizationID:       assignment.OrganizationID,
		AssignmentTitle:      assignment.TemplateTitle,
		VersionNumber:        assignment.VersionNumber,
		ClientIdempotencyKey: idempotencyKey,
		SessionID:            sessionUUID,
		SessionTitle:         sessionTitle,
		DayIndex:             input.DayIndex,
		StartedAt:            startedAt,
		FinishedAt:           finishedAt,
		RPE:                  input.RPE,
		Notes:                strings.TrimSpace(input.Notes),
		SetLogs:              normalizedLogs,
		CreatedAt:            now,
	}

	var feedbackEntity *domainExec.WorkoutFeedback
	if input.Feedback != nil {
		feedbackEntity = &domainExec.WorkoutFeedback{
			ID:                uuid.New(),
			ExecutedSessionID: execID,
			StudentID:         stu.ID,
			DifficultyRating:  input.Feedback.DifficultyRating,
			Comment:           strings.TrimSpace(input.Feedback.Comment),
			CreatedAt:         now,
			UpdatedAt:         now,
		}
		sessionEntity.Feedback = feedbackEntity
	}

	var replay bool
	var persisted *domainExec.ExecutedWorkoutSession

	err = u.runInTx(ctx, func(txCtx context.Context) error {
		created, createErr := u.execRepo.CreateExecutionIfAbsent(txCtx, sessionEntity)
		if createErr != nil {
			return errors.New("falha ao registrar execução do treino")
		}
		if !created {
			existing, getErr := u.execRepo.GetByIdempotencyKey(txCtx, idempotencyKey)
			if getErr != nil || existing == nil {
				return errors.New("falha ao recuperar execução idempotente")
			}
			if existing.StudentID != stu.ID || existing.AssignmentID != assignment.ID {
				return fmt.Errorf("%w: client_idempotency_key já associada a outra sessão", errs.ErrConflict)
			}
			replay = true
			persisted = existing
			return nil
		}

		if err := u.execRepo.CreateSetLogs(txCtx, normalizedLogs); err != nil {
			return errors.New("falha ao registrar séries executadas")
		}
		if feedbackEntity != nil {
			if err := u.execRepo.UpsertFeedback(txCtx, feedbackEntity); err != nil {
				return errors.New("falha ao salvar feedback pós-treino")
			}
		}
		persisted = sessionEntity
		return nil
	})
	if err != nil {
		return nil, err
	}

	if !replay {
		u.recordAudit(ctx, &requesterID, &assignment.OrganizationID, "WORKOUT_EXECUTION_RECORDED", "executed_workout_session", &persisted.ID, map[string]any{
			"assignment_id": assignment.ID.String(),
			"sets_count":    len(normalizedLogs),
			"volume_kg":     persisted.TotalVolumeKg(),
		}, input.ClientIP)
	}

	return &RecordExecutionOutput{
		IdempotentReplay: replay,
		Execution:        toExecutionOutput(persisted),
	}, nil
}

func (u *UseCase) ListExecutions(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	studentIDFilter string,
	limit int,
) ([]ExecutedSessionOutput, error) {
	if limit <= 0 || limit > 100 {
		limit = 30
	}

	if role == domainU.RoleStudent {
		stu, activeOrgIDs, err := u.resolveActiveStudent(ctx, requesterID)
		if err != nil {
			return nil, err
		}
		items, err := u.execRepo.ListByStudent(ctx, stu.ID, limit)
		if err != nil {
			return nil, errors.New("falha ao listar histórico de execuções")
		}
		out := make([]ExecutedSessionOutput, 0, len(items))
		for _, item := range items {
			if !slices.Contains(activeOrgIDs, item.OrganizationID) {
				continue
			}
			out = append(out, toExecutionOutput(item))
		}
		return out, nil
	}

	if role != domainU.RoleTrainer {
		return nil, fmt.Errorf("%w: perfil sem permissão para consultar execuções", errs.ErrForbidden)
	}

	trimmedStudentID := strings.TrimSpace(studentIDFilter)
	if trimmedStudentID == "" {
		return nil, fmt.Errorf("%w: student_id é obrigatório para treinadores", errs.ErrInvalidInput)
	}
	targetStudentID, err := uuid.Parse(trimmedStudentID)
	if err != nil {
		return nil, fmt.Errorf("%w: student_id inválido", errs.ErrInvalidInput)
	}

	hasRel, err := u.orgPort.HasActiveRelationship(ctx, requesterID, targetStudentID)
	if err != nil {
		return nil, errors.New("falha ao verificar vínculo com o aluno")
	}
	if !hasRel {
		return nil, fmt.Errorf("%w: acesso negado às execuções deste aluno", errs.ErrForbidden)
	}

	activeOrgIDs, err := u.orgPort.ListActiveOrgIDsForUser(ctx, requesterID, role)
	if err != nil {
		return nil, errors.New("falha ao verificar organizações do treinador")
	}

	items, err := u.execRepo.ListByStudent(ctx, targetStudentID, limit)
	if err != nil {
		return nil, errors.New("falha ao listar execuções do aluno")
	}
	out := make([]ExecutedSessionOutput, 0, len(items))
	for _, item := range items {
		if !slices.Contains(activeOrgIDs, item.OrganizationID) {
			continue
		}
		out = append(out, toExecutionOutput(item))
	}
	return out, nil
}

func (u *UseCase) GetExecution(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	execID uuid.UUID,
) (*ExecutedSessionOutput, error) {
	item, err := u.execRepo.GetByID(ctx, execID)
	if err != nil {
		return nil, errors.New("falha ao consultar execução de treino")
	}
	if item == nil {
		return nil, fmt.Errorf("%w: execução de treino não encontrada", errs.ErrNotFound)
	}

	if role == domainU.RoleStudent {
		stu, activeOrgIDs, err := u.resolveActiveStudent(ctx, requesterID)
		if err != nil {
			return nil, err
		}
		if item.StudentID != stu.ID || !slices.Contains(activeOrgIDs, item.OrganizationID) {
			return nil, fmt.Errorf("%w: acesso negado a esta execução", errs.ErrForbidden)
		}
		out := toExecutionOutput(item)
		return &out, nil
	}

	if role != domainU.RoleTrainer {
		return nil, fmt.Errorf("%w: perfil sem permissão", errs.ErrForbidden)
	}

	hasRel, err := u.orgPort.HasActiveRelationship(ctx, requesterID, item.StudentID)
	if err != nil {
		return nil, errors.New("falha ao verificar vínculo com aluno")
	}
	activeOrgIDs, err := u.orgPort.ListActiveOrgIDsForUser(ctx, requesterID, role)
	if err != nil {
		return nil, errors.New("falha ao verificar organizações do treinador")
	}
	if !hasRel || !slices.Contains(activeOrgIDs, item.OrganizationID) {
		return nil, fmt.Errorf("%w: acesso negado a esta execução", errs.ErrForbidden)
	}

	out := toExecutionOutput(item)
	return &out, nil
}

func (u *UseCase) SubmitFeedback(
	ctx context.Context,
	requesterID uuid.UUID,
	role string,
	execID uuid.UUID,
	input SubmitFeedbackInput,
) (*FeedbackOutput, error) {
	if role != domainU.RoleStudent {
		return nil, fmt.Errorf("%w: apenas alunos podem enviar feedback do treino", errs.ErrForbidden)
	}
	if err := domainExec.ValidateDifficultyRating(input.DifficultyRating); err != nil {
		return nil, err
	}

	stu, activeOrgIDs, err := u.resolveActiveStudent(ctx, requesterID)
	if err != nil {
		return nil, err
	}

	item, err := u.execRepo.GetByID(ctx, execID)
	if err != nil {
		return nil, errors.New("falha ao carregar execução de treino")
	}
	if item == nil {
		return nil, fmt.Errorf("%w: execução de treino não encontrada", errs.ErrNotFound)
	}
	if item.StudentID != stu.ID || !slices.Contains(activeOrgIDs, item.OrganizationID) {
		return nil, fmt.Errorf("%w: você não pode avaliar a execução de outro aluno", errs.ErrForbidden)
	}

	now := time.Now().UTC()
	fb := &domainExec.WorkoutFeedback{
		ID:                uuid.New(),
		ExecutedSessionID: item.ID,
		StudentID:         stu.ID,
		DifficultyRating:  input.DifficultyRating,
		Comment:           strings.TrimSpace(input.Comment),
		CreatedAt:         now,
		UpdatedAt:         now,
	}
	if err := u.execRepo.UpsertFeedback(ctx, fb); err != nil {
		return nil, errors.New("falha ao registrar feedback pós-treino")
	}

	u.recordAudit(ctx, &requesterID, &item.OrganizationID, "WORKOUT_FEEDBACK_SUBMITTED", "workout_feedback", &fb.ID, map[string]any{
		"executed_session_id": item.ID.String(),
		"difficulty_rating":   fb.DifficultyRating,
	}, input.ClientIP)

	out := toFeedbackOutput(fb)
	return &out, nil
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

func buildSuggestionOutput(a *domainWorkout.WorkoutAssignment, sess domainWorkout.TemplateSession, exactDay bool) *TodaySuggestionOutput {
	exercises := make([]TodayExerciseSummary, 0, len(sess.Exercises))
	for _, ex := range sess.Exercises {
		exercises = append(exercises, TodayExerciseSummary{
			ID:                ex.ID.String(),
			CatalogExerciseID: uuidPtrToStr(ex.CatalogExerciseID),
			LegacyExerciseID:  uuidPtrToStr(ex.LegacyExerciseID),
			MediaID:           uuidPtrToStr(ex.MediaID),
			Name:              ex.Name,
			PrimaryMuscle:     ex.PrimaryMuscle,
			Equipment:         ex.Equipment,
			Sets:              ex.Sets,
			Reps:              ex.Reps,
			RestSeconds:       ex.RestSeconds,
			Notes:             ex.Notes,
			HasMedia:          ex.MediaID != nil || ex.LegacyExerciseID != nil,
		})
	}
	return &TodaySuggestionOutput{
		AssignmentID:    a.ID.String(),
		AssignmentTitle: a.TemplateTitle,
		Goal:            a.Goal,
		VersionNumber:   a.VersionNumber,
		SessionID:       sess.ID.String(),
		SessionTitle:    sess.Title,
		DayOfWeek:       sess.DayOfWeek,
		ExactDayMatch:   exactDay,
		Exercises:       exercises,
	}
}

func toExecutionOutput(s *domainExec.ExecutedWorkoutSession) ExecutedSessionOutput {
	logsOut := make([]SetLogOutput, 0, len(s.SetLogs))
	for _, sl := range s.SetLogs {
		logsOut = append(logsOut, SetLogOutput{
			ID:                sl.ID.String(),
			ExerciseID:        uuidPtrToStr(sl.ExerciseID),
			CatalogExerciseID: uuidPtrToStr(sl.CatalogExerciseID),
			ExerciseName:      sl.ExerciseName,
			SetNumber:         sl.SetNumber,
			RepsDone:          sl.RepsDone,
			LoadKg:            sl.LoadKg,
			Completed:         sl.Completed,
			CreatedAt:         sl.CreatedAt,
		})
	}
	var fbOut *FeedbackOutput
	if s.Feedback != nil {
		fb := toFeedbackOutput(s.Feedback)
		fbOut = &fb
	}
	return ExecutedSessionOutput{
		ID:                   s.ID.String(),
		AssignmentID:         s.AssignmentID.String(),
		StudentID:            s.StudentID.String(),
		OrganizationID:       s.OrganizationID.String(),
		AssignmentTitle:      s.AssignmentTitle,
		VersionNumber:        s.VersionNumber,
		ClientIdempotencyKey: s.ClientIdempotencyKey,
		SessionID:            uuidPtrToStr(s.SessionID),
		SessionTitle:         s.SessionTitle,
		DayIndex:             s.DayIndex,
		StartedAt:            s.StartedAt,
		FinishedAt:           s.FinishedAt,
		RPE:                  s.RPE,
		Notes:                s.Notes,
		TotalVolumeKg:        s.TotalVolumeKg(),
		CompletedSetsCount:   s.CompletedSetsCount(),
		SetLogs:              logsOut,
		Feedback:             fbOut,
		CreatedAt:            s.CreatedAt,
	}
}

func toFeedbackOutput(fb *domainExec.WorkoutFeedback) FeedbackOutput {
	return FeedbackOutput{
		ID:               fb.ID.String(),
		DifficultyRating: fb.DifficultyRating,
		Comment:          fb.Comment,
		CreatedAt:        fb.CreatedAt,
		UpdatedAt:        fb.UpdatedAt,
	}
}

func uuidPtrToStr(in *uuid.UUID) *string {
	if in == nil || *in == uuid.Nil {
		return nil
	}
	s := in.String()
	return &s
}
