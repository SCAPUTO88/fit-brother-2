package postgres

import (
	"context"
	"database/sql"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jmoiron/sqlx"

	domain "github.com/SCAPUTO88/fit-brother/internal/domain/execution"
)

type ExecutionRepository struct {
	db *sqlx.DB
}

func NewExecutionRepository(db *sqlx.DB) *ExecutionRepository {
	return &ExecutionRepository{db: db}
}

type executedSessionRow struct {
	ID                   uuid.UUID  `db:"id"`
	AssignmentID         uuid.UUID  `db:"assignment_id"`
	StudentID            uuid.UUID  `db:"student_id"`
	OrganizationID       uuid.UUID  `db:"organization_id"`
	AssignmentTitle      string     `db:"assignment_title"`
	VersionNumber        int        `db:"version_number"`
	ClientIdempotencyKey string     `db:"client_idempotency_key"`
	SessionID            *uuid.UUID `db:"session_id"`
	SessionTitle         string     `db:"session_title"`
	DayIndex             int        `db:"day_index"`
	StartedAt            time.Time  `db:"started_at"`
	FinishedAt           time.Time  `db:"finished_at"`
	RPE                  *int       `db:"rpe"`
	Notes                string     `db:"notes"`
	CreatedAt            time.Time  `db:"created_at"`
}

func (row *executedSessionRow) toEntity() *domain.ExecutedWorkoutSession {
	return &domain.ExecutedWorkoutSession{
		ID:                   row.ID,
		AssignmentID:         row.AssignmentID,
		StudentID:            row.StudentID,
		OrganizationID:       row.OrganizationID,
		AssignmentTitle:      row.AssignmentTitle,
		VersionNumber:        row.VersionNumber,
		ClientIdempotencyKey: row.ClientIdempotencyKey,
		SessionID:            row.SessionID,
		SessionTitle:         row.SessionTitle,
		DayIndex:             row.DayIndex,
		StartedAt:            row.StartedAt,
		FinishedAt:           row.FinishedAt,
		RPE:                  row.RPE,
		Notes:                row.Notes,
		SetLogs:              []domain.SetLog{},
		CreatedAt:            row.CreatedAt,
	}
}

type setLogRow struct {
	ID                uuid.UUID  `db:"id"`
	ExecutedSessionID uuid.UUID  `db:"executed_session_id"`
	ExerciseID        *uuid.UUID `db:"exercise_id"`
	CatalogExerciseID *uuid.UUID `db:"catalog_exercise_id"`
	ExerciseName      string     `db:"exercise_name"`
	SetNumber         int        `db:"set_number"`
	RepsDone          int        `db:"reps_done"`
	LoadKg            float64    `db:"load_kg"`
	Completed         bool       `db:"completed"`
	CreatedAt         time.Time  `db:"created_at"`
}

func (row *setLogRow) toEntity() domain.SetLog {
	return domain.SetLog{
		ID:                row.ID,
		ExecutedSessionID: row.ExecutedSessionID,
		ExerciseID:        row.ExerciseID,
		CatalogExerciseID: row.CatalogExerciseID,
		ExerciseName:      row.ExerciseName,
		SetNumber:         row.SetNumber,
		RepsDone:          row.RepsDone,
		LoadKg:            row.LoadKg,
		Completed:         row.Completed,
		CreatedAt:         row.CreatedAt,
	}
}

type feedbackRow struct {
	ID                uuid.UUID `db:"id"`
	ExecutedSessionID uuid.UUID `db:"executed_session_id"`
	StudentID         uuid.UUID `db:"student_id"`
	DifficultyRating  int       `db:"difficulty_rating"`
	Comment           string    `db:"comment"`
	CreatedAt         time.Time `db:"created_at"`
	UpdatedAt         time.Time `db:"updated_at"`
}

func (row *feedbackRow) toEntity() *domain.WorkoutFeedback {
	return &domain.WorkoutFeedback{
		ID:                row.ID,
		ExecutedSessionID: row.ExecutedSessionID,
		StudentID:         row.StudentID,
		DifficultyRating:  row.DifficultyRating,
		Comment:           row.Comment,
		CreatedAt:         row.CreatedAt,
		UpdatedAt:         row.UpdatedAt,
	}
}

func (r *ExecutionRepository) CreateExecutionIfAbsent(ctx context.Context, exec *domain.ExecutedWorkoutSession) (bool, error) {
	query := `
		INSERT INTO executed_workout_sessions (
			id, assignment_id, student_id, client_idempotency_key,
			session_id, session_title, day_index, started_at,
			finished_at, rpe, notes, created_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
		ON CONFLICT (client_idempotency_key) DO NOTHING
		RETURNING id
	`
	var insertedID uuid.UUID
	err := getExecutor(ctx, r.db).QueryRowContext(
		ctx,
		query,
		exec.ID,
		exec.AssignmentID,
		exec.StudentID,
		exec.ClientIdempotencyKey,
		exec.SessionID,
		exec.SessionTitle,
		exec.DayIndex,
		exec.StartedAt,
		exec.FinishedAt,
		exec.RPE,
		exec.Notes,
		exec.CreatedAt,
	).Scan(&insertedID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return false, nil
		}
		return false, err
	}
	return true, nil
}

func (r *ExecutionRepository) CreateSetLogs(ctx context.Context, logs []domain.SetLog) error {
	if len(logs) == 0 {
		return nil
	}
	query := `
		INSERT INTO set_logs (
			id, executed_session_id, exercise_id, catalog_exercise_id,
			exercise_name, set_number, reps_done, load_kg, completed, created_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
	`
	exec := getExecutor(ctx, r.db)
	for _, sl := range logs {
		if _, err := exec.ExecContext(
			ctx,
			query,
			sl.ID,
			sl.ExecutedSessionID,
			sl.ExerciseID,
			sl.CatalogExerciseID,
			sl.ExerciseName,
			sl.SetNumber,
			sl.RepsDone,
			sl.LoadKg,
			sl.Completed,
			sl.CreatedAt,
		); err != nil {
			return err
		}
	}
	return nil
}

func (r *ExecutionRepository) UpsertFeedback(ctx context.Context, fb *domain.WorkoutFeedback) error {
	query := `
		INSERT INTO workout_feedback (
			id, executed_session_id, student_id, difficulty_rating, comment, created_at, updated_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7)
		ON CONFLICT (executed_session_id) DO UPDATE
		SET difficulty_rating = EXCLUDED.difficulty_rating,
		    comment           = EXCLUDED.comment,
		    updated_at        = EXCLUDED.updated_at
		RETURNING id, created_at, updated_at
	`
	return getExecutor(ctx, r.db).QueryRowContext(
		ctx,
		query,
		fb.ID,
		fb.ExecutedSessionID,
		fb.StudentID,
		fb.DifficultyRating,
		fb.Comment,
		fb.CreatedAt,
		fb.UpdatedAt,
	).Scan(&fb.ID, &fb.CreatedAt, &fb.UpdatedAt)
}

func (r *ExecutionRepository) GetByID(ctx context.Context, id uuid.UUID) (*domain.ExecutedWorkoutSession, error) {
	query := `
		SELECT ews.id, ews.assignment_id, ews.student_id, wa.organization_id,
		       wv.title AS assignment_title, wv.version_number,
		       ews.client_idempotency_key, ews.session_id, ews.session_title,
		       ews.day_index, ews.started_at, ews.finished_at, ews.rpe, ews.notes,
		       ews.created_at
		FROM executed_workout_sessions ews
		INNER JOIN workout_assignments wa ON wa.id = ews.assignment_id
		INNER JOIN workout_versions wv ON wv.id = wa.workout_version_id
		WHERE ews.id = $1
	`
	var row executedSessionRow
	if err := getExecutor(ctx, r.db).GetContext(ctx, &row, query, id); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil
		}
		return nil, err
	}
	ent := row.toEntity()
	if err := r.attachSessionDetails(ctx, ent); err != nil {
		return nil, err
	}
	return ent, nil
}

func (r *ExecutionRepository) GetByIdempotencyKey(ctx context.Context, key string) (*domain.ExecutedWorkoutSession, error) {
	query := `
		SELECT ews.id, ews.assignment_id, ews.student_id, wa.organization_id,
		       wv.title AS assignment_title, wv.version_number,
		       ews.client_idempotency_key, ews.session_id, ews.session_title,
		       ews.day_index, ews.started_at, ews.finished_at, ews.rpe, ews.notes,
		       ews.created_at
		FROM executed_workout_sessions ews
		INNER JOIN workout_assignments wa ON wa.id = ews.assignment_id
		INNER JOIN workout_versions wv ON wv.id = wa.workout_version_id
		WHERE ews.client_idempotency_key = $1
	`
	var row executedSessionRow
	if err := getExecutor(ctx, r.db).GetContext(ctx, &row, query, key); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil
		}
		return nil, err
	}
	ent := row.toEntity()
	if err := r.attachSessionDetails(ctx, ent); err != nil {
		return nil, err
	}
	return ent, nil
}

func (r *ExecutionRepository) attachSessionDetails(ctx context.Context, session *domain.ExecutedWorkoutSession) error {
	setQuery := `
		SELECT id, executed_session_id, exercise_id, catalog_exercise_id,
		       exercise_name, set_number, reps_done, load_kg, completed, created_at
		FROM set_logs
		WHERE executed_session_id = $1
		ORDER BY created_at ASC, set_number ASC
	`
	var logRows []setLogRow
	if err := getExecutor(ctx, r.db).SelectContext(ctx, &logRows, setQuery, session.ID); err != nil {
		return err
	}
	logs := make([]domain.SetLog, 0, len(logRows))
	for i := range logRows {
		logs = append(logs, logRows[i].toEntity())
	}
	session.SetLogs = logs

	fbQuery := `
		SELECT id, executed_session_id, student_id, difficulty_rating, comment, created_at, updated_at
		FROM workout_feedback
		WHERE executed_session_id = $1
	`
	var fb feedbackRow
	if err := getExecutor(ctx, r.db).GetContext(ctx, &fb, fbQuery, session.ID); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil
		}
		return err
	}
	session.Feedback = fb.toEntity()
	return nil
}

func (r *ExecutionRepository) ListByStudent(ctx context.Context, studentID uuid.UUID, limit int) ([]*domain.ExecutedWorkoutSession, error) {
	if limit <= 0 || limit > 100 {
		limit = 50
	}
	query := `
		SELECT ews.id, ews.assignment_id, ews.student_id, wa.organization_id,
		       wv.title AS assignment_title, wv.version_number,
		       ews.client_idempotency_key, ews.session_id, ews.session_title,
		       ews.day_index, ews.started_at, ews.finished_at, ews.rpe, ews.notes,
		       ews.created_at
		FROM executed_workout_sessions ews
		INNER JOIN workout_assignments wa ON wa.id = ews.assignment_id
		INNER JOIN workout_versions wv ON wv.id = wa.workout_version_id
		WHERE ews.student_id = $1
		ORDER BY ews.finished_at DESC
		LIMIT $2
	`
	var rows []executedSessionRow
	if err := getExecutor(ctx, r.db).SelectContext(ctx, &rows, query, studentID, limit); err != nil {
		return nil, err
	}
	if len(rows) == 0 {
		return []*domain.ExecutedWorkoutSession{}, nil
	}

	out := make([]*domain.ExecutedWorkoutSession, 0, len(rows))
	byID := make(map[uuid.UUID]*domain.ExecutedWorkoutSession, len(rows))
	for i := range rows {
		ent := rows[i].toEntity()
		out = append(out, ent)
		byID[ent.ID] = ent
	}

	setQuery := `
		SELECT sl.id, sl.executed_session_id, sl.exercise_id, sl.catalog_exercise_id,
		       sl.exercise_name, sl.set_number, sl.reps_done, sl.load_kg, sl.completed, sl.created_at
		FROM set_logs sl
		WHERE sl.executed_session_id IN (
			SELECT id FROM executed_workout_sessions
			WHERE student_id = $1
			ORDER BY finished_at DESC
			LIMIT $2
		)
		ORDER BY sl.created_at ASC, sl.set_number ASC
	`
	var logRows []setLogRow
	if err := getExecutor(ctx, r.db).SelectContext(ctx, &logRows, setQuery, studentID, limit); err != nil {
		return nil, err
	}
	for i := range logRows {
		sl := logRows[i].toEntity()
		if sess, ok := byID[sl.ExecutedSessionID]; ok {
			sess.SetLogs = append(sess.SetLogs, sl)
		}
	}

	fbQuery := `
		SELECT wf.id, wf.executed_session_id, wf.student_id, wf.difficulty_rating, wf.comment, wf.created_at, wf.updated_at
		FROM workout_feedback wf
		WHERE wf.executed_session_id IN (
			SELECT id FROM executed_workout_sessions
			WHERE student_id = $1
			ORDER BY finished_at DESC
			LIMIT $2
		)
	`
	var fbRows []feedbackRow
	if err := getExecutor(ctx, r.db).SelectContext(ctx, &fbRows, fbQuery, studentID, limit); err != nil {
		return nil, err
	}
	for i := range fbRows {
		fb := fbRows[i].toEntity()
		if sess, ok := byID[fb.ExecutedSessionID]; ok {
			sess.Feedback = fb
		}
	}

	return out, nil
}

func (r *ExecutionRepository) CountCompletedSince(ctx context.Context, studentID uuid.UUID, since time.Time) (int, error) {
	var count int
	query := `
		SELECT COUNT(*)
		FROM executed_workout_sessions
		WHERE student_id = $1 AND finished_at >= $2
	`
	if err := getExecutor(ctx, r.db).QueryRowContext(ctx, query, studentID, since).Scan(&count); err != nil {
		return 0, err
	}
	return count, nil
}
