package assessment

import "time"

type MeasurementInput struct {
	Site    string  `json:"site"`
	ValueCm float64 `json:"value_cm"`
}

type CreateAssessmentInput struct {
	AssessedOn   string             `json:"assessed_on"`
	Method       string             `json:"method"`
	WeightKg     *float64           `json:"weight_kg"`
	HeightCm     *float64           `json:"height_cm"`
	BodyFatPct   *float64           `json:"body_fat_pct"`
	LeanMassKg   *float64           `json:"lean_mass_kg"`
	Notes        string             `json:"notes"`
	Measurements []MeasurementInput `json:"measurements"`
	ClientIP     string             `json:"-"`
}

type RecordWeightInput struct {
	WeightKg   float64 `json:"weight_kg"`
	RecordedAt string  `json:"recorded_at"`
	ClientIP   string  `json:"-"`
}

type MeasurementOutput struct {
	ID      string  `json:"id"`
	Site    string  `json:"site"`
	LabelPT string  `json:"label_pt"`
	ValueCm float64 `json:"value_cm"`
}

type AssessmentOutput struct {
	ID             string              `json:"id"`
	OrganizationID string              `json:"organization_id"`
	StudentID      string              `json:"student_id"`
	AssessorUserID string              `json:"assessor_user_id"`
	AssessedOn     string              `json:"assessed_on"`
	Method         string              `json:"method"`
	WeightKg       *float64            `json:"weight_kg,omitempty"`
	HeightCm       *float64            `json:"height_cm,omitempty"`
	BMI            *float64            `json:"bmi,omitempty"`
	BodyFatPct     *float64            `json:"body_fat_pct,omitempty"`
	LeanMassKg     *float64            `json:"lean_mass_kg,omitempty"`
	Notes          string              `json:"notes,omitempty"`
	Measurements   []MeasurementOutput `json:"measurements"`
	CreatedAt      time.Time           `json:"created_at"`
	UpdatedAt      time.Time           `json:"updated_at"`
}

type WeightEntryOutput struct {
	ID             string    `json:"id"`
	OrganizationID string    `json:"organization_id"`
	StudentID      string    `json:"student_id"`
	AssessmentID   *string   `json:"assessment_id,omitempty"`
	WeightKg       float64   `json:"weight_kg"`
	RecordedAt     time.Time `json:"recorded_at"`
}

type WeightSeriesPoint struct {
	Date     string  `json:"date"`
	WeightKg float64 `json:"weight_kg"`
}

type BodyCompositionPoint struct {
	Date       string   `json:"date"`
	WeightKg   *float64 `json:"weight_kg,omitempty"`
	BMI        *float64 `json:"bmi,omitempty"`
	BodyFatPct *float64 `json:"body_fat_pct,omitempty"`
	LeanMassKg *float64 `json:"lean_mass_kg,omitempty"`
}

type MeasurementPoint struct {
	Date    string  `json:"date"`
	ValueCm float64 `json:"value_cm"`
}

type MeasurementSiteSeries struct {
	Site    string             `json:"site"`
	LabelPT string             `json:"label_pt"`
	Points  []MeasurementPoint `json:"points"`
}

type WeeklyEvolutionPoint struct {
	WeekStart     string  `json:"week_start"`
	SessionsCount int     `json:"sessions_count"`
	TotalVolumeKg float64 `json:"total_volume_kg"`
	TotalSets     int     `json:"total_sets"`
}

type ExerciseTrendOutput struct {
	Date          string  `json:"date"`
	MaxLoadKg     float64 `json:"max_load_kg"`
	TotalVolumeKg float64 `json:"total_volume_kg"`
}

type ExercisePROutput struct {
	ExerciseName   string                `json:"exercise_name"`
	MaxLoadKg      float64               `json:"max_load_kg"`
	RepsAtMaxLoad  int                   `json:"reps_at_max_load"`
	MaxSetVolumeKg float64               `json:"max_set_volume_kg"`
	AchievedAt     time.Time             `json:"achieved_at"`
	Trend          []ExerciseTrendOutput `json:"trend"`
}

type StudentEvolutionSummary struct {
	LatestWeightKg        *float64 `json:"latest_weight_kg,omitempty"`
	WeightDeltaKg         *float64 `json:"weight_delta_kg,omitempty"`
	LatestBMI             *float64 `json:"latest_bmi,omitempty"`
	LatestBodyFatPct      *float64 `json:"latest_body_fat_pct,omitempty"`
	TotalAssessments      int      `json:"total_assessments"`
	SessionsLast8Weeks    int      `json:"sessions_last_8_weeks"`
	TotalVolumeLast8Weeks float64  `json:"total_volume_last_8_weeks"`
}

type StudentEvolutionOutput struct {
	StudentID             string                  `json:"student_id"`
	Disclaimer            string                  `json:"disclaimer"`
	Summary               StudentEvolutionSummary `json:"summary"`
	WeightSeries          []WeightSeriesPoint     `json:"weight_series"`
	BodyCompositionSeries []BodyCompositionPoint  `json:"body_composition_series"`
	MeasurementSeries     []MeasurementSiteSeries `json:"measurement_series"`
	WeeklyActivity        []WeeklyEvolutionPoint  `json:"weekly_activity"`
	PersonalRecords       []ExercisePROutput      `json:"personal_records"`
	Assessments           []AssessmentOutput      `json:"assessments"`
}

type StudentOperationalStatusOutput struct {
	StudentID         string     `json:"student_id"`
	FullName          string     `json:"full_name"`
	Email             string     `json:"email"`
	LastExecutionAt   *time.Time `json:"last_execution_at,omitempty"`
	LastAssessmentOn  *string    `json:"last_assessment_on,omitempty"`
	HasActiveWorkout  bool       `json:"has_active_workout"`
	ActiveWorkouts    int        `json:"active_workouts"`
	LatestWeightKg    *float64   `json:"latest_weight_kg,omitempty"`
	IsActive14d       bool       `json:"is_active_14d"`
	AssessmentPending bool       `json:"assessment_pending"`
}

type RecentFeedbackOutput struct {
	ExecutionID      string    `json:"execution_id"`
	StudentID        string    `json:"student_id"`
	StudentName      string    `json:"student_name"`
	SessionTitle     string    `json:"session_title"`
	DifficultyRating int       `json:"difficulty_rating"`
	Comment          string    `json:"comment"`
	CreatedAt        time.Time `json:"created_at"`
}

type ExpiringAssignmentOutput struct {
	AssignmentID  string `json:"assignment_id"`
	StudentID     string `json:"student_id"`
	StudentName   string `json:"student_name"`
	TemplateTitle string `json:"template_title"`
	ValidUntil    string `json:"valid_until"`
}

type TrainerDashboardOutput struct {
	TotalStudents           int                              `json:"total_students"`
	ActiveStudents14d       int                              `json:"active_students_14d"`
	InactiveStudents14d     int                              `json:"inactive_students_14d"`
	StudentsWithoutWorkout  int                              `json:"students_without_workout"`
	AdherencePct7d          float64                          `json:"adherence_pct_7d"`
	ExecutionsLast7d        int                              `json:"executions_last_7d"`
	PendingAssessmentsCount int                              `json:"pending_assessments_count"`
	ExpiringWorkoutsCount   int                              `json:"expiring_workouts_count"`
	Students                []StudentOperationalStatusOutput `json:"students"`
	RecentFeedbacks         []RecentFeedbackOutput           `json:"recent_feedbacks"`
	ExpiringAssignments     []ExpiringAssignmentOutput       `json:"expiring_assignments"`
}
