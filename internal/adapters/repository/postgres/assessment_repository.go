package postgres

import (
	"context"
	"database/sql"
	"errors"
	"slices"
	"time"

	"github.com/google/uuid"
	"github.com/jmoiron/sqlx"

	domain "github.com/SCAPUTO88/fit-brother/internal/domain/assessment"
)

type AssessmentRepository struct {
	db *sqlx.DB
}

func NewAssessmentRepository(db *sqlx.DB) *AssessmentRepository {
	return &AssessmentRepository{db: db}
}

type assessmentRow struct {
	ID             uuid.UUID `db:"id"`
	OrganizationID uuid.UUID `db:"organization_id"`
	StudentID      uuid.UUID `db:"student_id"`
	AssessorUserID uuid.UUID `db:"assessor_user_id"`
	AssessedOn     time.Time `db:"assessed_on"`
	Method         string    `db:"method"`
	WeightKg       *float64  `db:"weight_kg"`
	HeightCm       *float64  `db:"height_cm"`
	BMI            *float64  `db:"bmi"`
	BodyFatPct     *float64  `db:"body_fat_pct"`
	LeanMassKg     *float64  `db:"lean_mass_kg"`
	NotesEncrypted *string   `db:"notes_encrypted"`
	CreatedAt      time.Time `db:"created_at"`
	UpdatedAt      time.Time `db:"updated_at"`
}

func (r *assessmentRow) toEntity() *domain.PhysicalAssessment {
	return &domain.PhysicalAssessment{
		ID:             r.ID,
		OrganizationID: r.OrganizationID,
		StudentID:      r.StudentID,
		AssessorUserID: r.AssessorUserID,
		AssessedOn:     r.AssessedOn,
		Method:         r.Method,
		WeightKg:       r.WeightKg,
		HeightCm:       r.HeightCm,
		BMI:            r.BMI,
		BodyFatPct:     r.BodyFatPct,
		LeanMassKg:     r.LeanMassKg,
		NotesEncrypted: r.NotesEncrypted,
		Measurements:   []domain.BodyMeasurement{},
		CreatedAt:      r.CreatedAt,
		UpdatedAt:      r.UpdatedAt,
	}
}

type measurementRow struct {
	ID           uuid.UUID `db:"id"`
	AssessmentID uuid.UUID `db:"assessment_id"`
	Site         string    `db:"site"`
	ValueCm      float64   `db:"value_cm"`
}

type weightEntryRow struct {
	ID               uuid.UUID  `db:"id"`
	OrganizationID   uuid.UUID  `db:"organization_id"`
	StudentID        uuid.UUID  `db:"student_id"`
	RecordedByUserID uuid.UUID  `db:"recorded_by_user_id"`
	AssessmentID     *uuid.UUID `db:"assessment_id"`
	WeightKg         float64    `db:"weight_kg"`
	RecordedAt       time.Time  `db:"recorded_at"`
}

func (r *weightEntryRow) toEntity() *domain.WeightEntry {
	return &domain.WeightEntry{
		ID:               r.ID,
		OrganizationID:   r.OrganizationID,
		StudentID:        r.StudentID,
		RecordedByUserID: r.RecordedByUserID,
		AssessmentID:     r.AssessmentID,
		WeightKg:         r.WeightKg,
		RecordedAt:       r.RecordedAt,
	}
}

func (r *AssessmentRepository) CreateAssessment(ctx context.Context, a *domain.PhysicalAssessment) error {
	query := `
		INSERT INTO physical_assessments (
			id, organization_id, student_id, assessor_user_id, assessed_on,
			method, weight_kg, height_cm, bmi, body_fat_pct, lean_mass_kg,
			notes_encrypted, created_at, updated_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14)
	`
	exec := getExecutor(ctx, r.db)
	if _, err := exec.ExecContext(
		ctx,
		query,
		a.ID,
		a.OrganizationID,
		a.StudentID,
		a.AssessorUserID,
		a.AssessedOn,
		a.Method,
		a.WeightKg,
		a.HeightCm,
		a.BMI,
		a.BodyFatPct,
		a.LeanMassKg,
		a.NotesEncrypted,
		a.CreatedAt,
		a.UpdatedAt,
	); err != nil {
		return err
	}

	if len(a.Measurements) > 0 {
		mQuery := `
			INSERT INTO body_measurements (id, assessment_id, site, value_cm)
			VALUES ($1, $2, $3, $4)
		`
		for _, m := range a.Measurements {
			if _, err := exec.ExecContext(ctx, mQuery, m.ID, a.ID, m.Site, m.ValueCm); err != nil {
				return err
			}
		}
	}
	return nil
}

func (r *AssessmentRepository) GetAssessmentByID(ctx context.Context, id uuid.UUID) (*domain.PhysicalAssessment, error) {
	query := `
		SELECT id, organization_id, student_id, assessor_user_id, assessed_on,
		       method, weight_kg, height_cm, bmi, body_fat_pct, lean_mass_kg,
		       notes_encrypted, created_at, updated_at
		FROM physical_assessments
		WHERE id = $1
	`
	var row assessmentRow
	if err := getExecutor(ctx, r.db).GetContext(ctx, &row, query, id); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil
		}
		return nil, err
	}
	ent := row.toEntity()

	mQuery := `
		SELECT id, assessment_id, site, value_cm
		FROM body_measurements
		WHERE assessment_id = $1
		ORDER BY site ASC
	`
	var mRows []measurementRow
	if err := getExecutor(ctx, r.db).SelectContext(ctx, &mRows, mQuery, ent.ID); err != nil {
		return nil, err
	}
	for _, mr := range mRows {
		ent.Measurements = append(ent.Measurements, domain.BodyMeasurement{
			ID:           mr.ID,
			AssessmentID: mr.AssessmentID,
			Site:         mr.Site,
			ValueCm:      mr.ValueCm,
		})
	}
	return ent, nil
}

func (r *AssessmentRepository) ListAssessmentsByStudent(ctx context.Context, studentID uuid.UUID, limit int) ([]*domain.PhysicalAssessment, error) {
	if limit <= 0 || limit > 100 {
		limit = 50
	}
	query := `
		SELECT id, organization_id, student_id, assessor_user_id, assessed_on,
		       method, weight_kg, height_cm, bmi, body_fat_pct, lean_mass_kg,
		       notes_encrypted, created_at, updated_at
		FROM physical_assessments
		WHERE student_id = $1
		ORDER BY assessed_on DESC, created_at DESC
		LIMIT $2
	`
	var rows []assessmentRow
	if err := getExecutor(ctx, r.db).SelectContext(ctx, &rows, query, studentID, limit); err != nil {
		return nil, err
	}
	if len(rows) == 0 {
		return []*domain.PhysicalAssessment{}, nil
	}

	out := make([]*domain.PhysicalAssessment, 0, len(rows))
	byID := make(map[uuid.UUID]*domain.PhysicalAssessment, len(rows))
	for i := range rows {
		ent := rows[i].toEntity()
		out = append(out, ent)
		byID[ent.ID] = ent
	}

	mQuery := `
		SELECT bm.id, bm.assessment_id, bm.site, bm.value_cm
		FROM body_measurements bm
		WHERE bm.assessment_id IN (
			SELECT id FROM physical_assessments
			WHERE student_id = $1
			ORDER BY assessed_on DESC, created_at DESC
			LIMIT $2
		)
		ORDER BY bm.site ASC
	`
	var mRows []measurementRow
	if err := getExecutor(ctx, r.db).SelectContext(ctx, &mRows, mQuery, studentID, limit); err != nil {
		return nil, err
	}
	for _, mr := range mRows {
		if parent, ok := byID[mr.AssessmentID]; ok {
			parent.Measurements = append(parent.Measurements, domain.BodyMeasurement{
				ID:           mr.ID,
				AssessmentID: mr.AssessmentID,
				Site:         mr.Site,
				ValueCm:      mr.ValueCm,
			})
		}
	}
	return out, nil
}

func (r *AssessmentRepository) DeleteAssessment(ctx context.Context, id uuid.UUID) error {
	query := `DELETE FROM physical_assessments WHERE id = $1`
	_, err := getExecutor(ctx, r.db).ExecContext(ctx, query, id)
	return err
}

func (r *AssessmentRepository) CreateWeightEntry(ctx context.Context, entry *domain.WeightEntry) error {
	query := `
		INSERT INTO weight_entries (
			id, organization_id, student_id, recorded_by_user_id,
			assessment_id, weight_kg, recorded_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7)
	`
	_, err := getExecutor(ctx, r.db).ExecContext(
		ctx,
		query,
		entry.ID,
		entry.OrganizationID,
		entry.StudentID,
		entry.RecordedByUserID,
		entry.AssessmentID,
		entry.WeightKg,
		entry.RecordedAt,
	)
	return err
}

func (r *AssessmentRepository) ListWeightEntriesByStudent(ctx context.Context, studentID uuid.UUID, limit int) ([]*domain.WeightEntry, error) {
	if limit <= 0 || limit > 200 {
		limit = 100
	}
	query := `
		SELECT id, organization_id, student_id, recorded_by_user_id,
		       assessment_id, weight_kg, recorded_at
		FROM weight_entries
		WHERE student_id = $1
		ORDER BY recorded_at ASC
		LIMIT $2
	`
	var rows []weightEntryRow
	if err := getExecutor(ctx, r.db).SelectContext(ctx, &rows, query, studentID, limit); err != nil {
		return nil, err
	}
	out := make([]*domain.WeightEntry, 0, len(rows))
	for i := range rows {
		out = append(out, rows[i].toEntity())
	}
	return out, nil
}

func (r *AssessmentRepository) GetStudentWeeklyExecutionStats(ctx context.Context, studentID uuid.UUID, orgIDs []uuid.UUID, since time.Time) ([]domain.WeeklyActivityPoint, error) {
	type execAggRow struct {
		OrganizationID uuid.UUID `db:"organization_id"`
		FinishedAt     time.Time `db:"finished_at"`
		SessionVolume  float64   `db:"session_volume"`
		CompletedSets  int       `db:"completed_sets"`
	}

	query := `
		SELECT
			wa.organization_id,
			ews.finished_at,
			COALESCE(SUM(CASE WHEN sl.completed THEN sl.load_kg * sl.reps_done ELSE 0 END), 0) AS session_volume,
			COALESCE(SUM(CASE WHEN sl.completed THEN 1 ELSE 0 END), 0) AS completed_sets
		FROM executed_workout_sessions ews
		INNER JOIN workout_assignments wa ON wa.id = ews.assignment_id
		LEFT JOIN set_logs sl ON sl.executed_session_id = ews.id
		WHERE ews.student_id = $1 AND ews.finished_at >= $2
		GROUP BY ews.id, wa.organization_id, ews.finished_at
		ORDER BY ews.finished_at ASC
	`
	var rows []execAggRow
	if err := getExecutor(ctx, r.db).SelectContext(ctx, &rows, query, studentID, since); err != nil {
		return nil, err
	}

	byWeek := make(map[string]*domain.WeeklyActivityPoint)
	var weekKeys []string
	for _, row := range rows {
		if len(orgIDs) > 0 && !slices.Contains(orgIDs, row.OrganizationID) {
			continue
		}
		t := row.FinishedAt.UTC()
		offset := (int(t.Weekday()) + 6) % 7 // Monday = 0
		monday := time.Date(t.Year(), t.Month(), t.Day()-offset, 0, 0, 0, 0, time.UTC)
		key := monday.Format("2006-01-02")
		pt, ok := byWeek[key]
		if !ok {
			pt = &domain.WeeklyActivityPoint{WeekStart: monday}
			byWeek[key] = pt
			weekKeys = append(weekKeys, key)
		}
		pt.SessionsCount++
		pt.TotalVolumeKg += row.SessionVolume
		pt.TotalSets += row.CompletedSets
	}

	out := make([]domain.WeeklyActivityPoint, 0, len(weekKeys))
	for _, k := range weekKeys {
		out = append(out, *byWeek[k])
	}
	return out, nil
}

func (r *AssessmentRepository) GetStudentSetHistory(ctx context.Context, studentID uuid.UUID, orgIDs []uuid.UUID) ([]domain.SetPerformanceRow, error) {
	type scopedSetRow struct {
		OrganizationID uuid.UUID `db:"organization_id"`
		ExerciseName   string    `db:"exercise_name"`
		LoadKg         float64   `db:"load_kg"`
		RepsDone       int       `db:"reps_done"`
		FinishedAt     time.Time `db:"finished_at"`
	}

	query := `
		SELECT
			wa.organization_id,
			sl.exercise_name,
			sl.load_kg,
			sl.reps_done,
			ews.finished_at
		FROM set_logs sl
		INNER JOIN executed_workout_sessions ews ON ews.id = sl.executed_session_id
		INNER JOIN workout_assignments wa ON wa.id = ews.assignment_id
		WHERE ews.student_id = $1 AND sl.completed = TRUE
		ORDER BY ews.finished_at ASC, sl.set_number ASC
	`
	var rows []scopedSetRow
	if err := getExecutor(ctx, r.db).SelectContext(ctx, &rows, query, studentID); err != nil {
		return nil, err
	}

	out := make([]domain.SetPerformanceRow, 0, len(rows))
	for _, row := range rows {
		if len(orgIDs) > 0 && !slices.Contains(orgIDs, row.OrganizationID) {
			continue
		}
		out = append(out, domain.SetPerformanceRow{
			ExerciseName: row.ExerciseName,
			LoadKg:       row.LoadKg,
			RepsDone:     row.RepsDone,
			FinishedAt:   row.FinishedAt,
		})
	}
	return out, nil
}

func (r *AssessmentRepository) GetTrainerOperationalSnapshot(
	ctx context.Context,
	trainerUserID uuid.UUID,
	orgIDs []uuid.UUID,
	now time.Time,
) (*domain.TrainerOperationalRaw, error) {
	type scopedStudentRow struct {
		OrganizationID    uuid.UUID  `db:"organization_id"`
		StudentID         uuid.UUID  `db:"student_id"`
		FullName          string     `db:"full_name"`
		Email             string     `db:"email"`
		LastExecutionAt   *time.Time `db:"last_execution_at"`
		LastAssessmentOn  *time.Time `db:"last_assessment_on"`
		ActiveAssignments int        `db:"active_assignments"`
		LegacyActivePlans int        `db:"legacy_active_plans"`
		LatestWeightKg    *float64   `db:"latest_weight_kg"`
	}

	studentsQuery := `
		SELECT
			r.organization_id,
			s.id AS student_id,
			u.full_name,
			u.email,
			(
				SELECT MAX(ews.finished_at)
				FROM executed_workout_sessions ews
				INNER JOIN workout_assignments wa ON wa.id = ews.assignment_id
				WHERE ews.student_id = s.id AND wa.organization_id = r.organization_id
			) AS last_execution_at,
			(
				SELECT MAX(pa.assessed_on)
				FROM physical_assessments pa
				WHERE pa.student_id = s.id AND pa.organization_id = r.organization_id
			) AS last_assessment_on,
			(
				SELECT COUNT(*)
				FROM workout_assignments wa
				WHERE wa.student_id = s.id AND wa.organization_id = r.organization_id AND wa.status = 'ACTIVE'
			) AS active_assignments,
			(
				SELECT COUNT(*)
				FROM workout_plans wp
				WHERE wp.student_id = s.id AND wp.trainer_id = $1 AND wp.is_active = TRUE
			) AS legacy_active_plans,
			(
				SELECT we.weight_kg
				FROM weight_entries we
				WHERE we.student_id = s.id AND we.organization_id = r.organization_id
				ORDER BY we.recorded_at DESC
				LIMIT 1
			) AS latest_weight_kg
		FROM trainer_student_relationships r
		INNER JOIN students s ON s.id = r.student_id
		INNER JOIN users u ON u.id = s.user_id
		INNER JOIN memberships m
			ON m.organization_id = r.organization_id
		   AND m.user_id = $1
		   AND m.status = 'ACTIVE'
		WHERE r.trainer_user_id = $1
		  AND r.status = 'ACTIVE'
		  AND u.deleted_at IS NULL
		  AND u.is_active = TRUE
		ORDER BY u.full_name ASC
	`
	exec := getExecutor(ctx, r.db)
	var rawStudents []scopedStudentRow
	if err := exec.SelectContext(ctx, &rawStudents, studentsQuery, trainerUserID); err != nil {
		return nil, err
	}

	students := make([]domain.TrainerStudentOperationalRow, 0, len(rawStudents))
	seenStudent := make(map[uuid.UUID]struct{}, len(rawStudents))
	for _, sr := range rawStudents {
		if len(orgIDs) > 0 && !slices.Contains(orgIDs, sr.OrganizationID) {
			continue
		}
		if _, dup := seenStudent[sr.StudentID]; dup {
			continue
		}
		seenStudent[sr.StudentID] = struct{}{}
		students = append(students, domain.TrainerStudentOperationalRow{
			StudentID:         sr.StudentID,
			FullName:          sr.FullName,
			Email:             sr.Email,
			LastExecutionAt:   sr.LastExecutionAt,
			LastAssessmentOn:  sr.LastAssessmentOn,
			ActiveAssignments: sr.ActiveAssignments,
			LegacyActivePlans: sr.LegacyActivePlans,
			LatestWeightKg:    sr.LatestWeightKg,
		})
	}

	feedbackQuery := `
		SELECT
			ews.id AS execution_id,
			ews.student_id,
			u.full_name AS student_name,
			COALESCE(NULLIF(ews.session_title, ''), wv.title) AS session_title,
			wf.difficulty_rating,
			wf.comment,
			wf.created_at
		FROM workout_feedback wf
		INNER JOIN executed_workout_sessions ews ON ews.id = wf.executed_session_id
		INNER JOIN workout_assignments wa ON wa.id = ews.assignment_id
		INNER JOIN workout_versions wv ON wv.id = wa.workout_version_id
		INNER JOIN students s ON s.id = ews.student_id
		INNER JOIN users u ON u.id = s.user_id
		INNER JOIN trainer_student_relationships r
			ON r.student_id = s.id
		   AND r.organization_id = wa.organization_id
		   AND r.trainer_user_id = $1
		   AND r.status = 'ACTIVE'
		INNER JOIN memberships m
			ON m.organization_id = wa.organization_id
		   AND m.user_id = $1
		   AND m.status = 'ACTIVE'
		WHERE u.deleted_at IS NULL AND u.is_active = TRUE
		ORDER BY wf.created_at DESC
		LIMIT 8
	`
	var feedbacks []domain.RecentStudentFeedbackRow
	if err := exec.SelectContext(ctx, &feedbacks, feedbackQuery, trainerUserID); err != nil {
		return nil, err
	}
	if feedbacks == nil {
		feedbacks = []domain.RecentStudentFeedbackRow{}
	}

	expiringCutoff := now.UTC().AddDate(0, 0, 7)
	expiringQuery := `
		SELECT
			wa.id AS assignment_id,
			wa.student_id,
			u.full_name AS student_name,
			wv.title AS template_title,
			wa.valid_until
		FROM workout_assignments wa
		INNER JOIN workout_versions wv ON wv.id = wa.workout_version_id
		INNER JOIN students s ON s.id = wa.student_id
		INNER JOIN users u ON u.id = s.user_id
		INNER JOIN trainer_student_relationships r
			ON r.student_id = s.id
		   AND r.organization_id = wa.organization_id
		   AND r.trainer_user_id = $1
		   AND r.status = 'ACTIVE'
		INNER JOIN memberships m
			ON m.organization_id = wa.organization_id
		   AND m.user_id = $1
		   AND m.status = 'ACTIVE'
		WHERE wa.status = 'ACTIVE'
		  AND wa.valid_until IS NOT NULL
		  AND wa.valid_until <= $2::date
		  AND u.deleted_at IS NULL
		  AND u.is_active = TRUE
		ORDER BY wa.valid_until ASC
		LIMIT 10
	`
	var expiring []domain.ExpiringAssignmentRow
	if err := exec.SelectContext(ctx, &expiring, expiringQuery, trainerUserID, expiringCutoff); err != nil {
		return nil, err
	}
	if expiring == nil {
		expiring = []domain.ExpiringAssignmentRow{}
	}

	weekAgo := now.UTC().AddDate(0, 0, -7)
	execCountQuery := `
		SELECT COUNT(DISTINCT ews.id)
		FROM executed_workout_sessions ews
		INNER JOIN workout_assignments wa ON wa.id = ews.assignment_id
		INNER JOIN trainer_student_relationships r
			ON r.student_id = ews.student_id
		   AND r.organization_id = wa.organization_id
		   AND r.trainer_user_id = $1
		   AND r.status = 'ACTIVE'
		INNER JOIN memberships m
			ON m.organization_id = wa.organization_id
		   AND m.user_id = $1
		   AND m.status = 'ACTIVE'
		WHERE ews.finished_at >= $2
	`
	var execCount int
	if err := exec.QueryRowContext(ctx, execCountQuery, trainerUserID, weekAgo).Scan(&execCount); err != nil {
		return nil, err
	}

	return &domain.TrainerOperationalRaw{
		Students:            students,
		RecentFeedbacks:     feedbacks,
		ExpiringAssignments: expiring,
		ExecutionsLast7d:    execCount,
	}, nil
}
