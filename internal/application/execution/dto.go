package execution

import "time"

type SetLogInput struct {
	ExerciseID        string  `json:"exercise_id,omitempty"`
	CatalogExerciseID string  `json:"catalog_exercise_id,omitempty"`
	ExerciseName      string  `json:"exercise_name"`
	SetNumber         int     `json:"set_number"`
	RepsDone          int     `json:"reps_done"`
	LoadKg            float64 `json:"load_kg"`
	Completed         bool    `json:"completed"`
}

type FeedbackInput struct {
	DifficultyRating int    `json:"difficulty_rating"`
	Comment          string `json:"comment"`
}

type RecordExecutionInput struct {
	AssignmentID         string         `json:"assignment_id"`
	ClientIdempotencyKey string         `json:"client_idempotency_key"`
	SessionID            string         `json:"session_id,omitempty"`
	SessionTitle         string         `json:"session_title"`
	DayIndex             int            `json:"day_index"`
	StartedAt            *time.Time     `json:"started_at,omitempty"`
	FinishedAt           *time.Time     `json:"finished_at,omitempty"`
	RPE                  *int           `json:"rpe,omitempty"`
	Notes                string         `json:"notes"`
	SetLogs              []SetLogInput  `json:"set_logs"`
	Feedback             *FeedbackInput `json:"feedback,omitempty"`
	ClientIP             string         `json:"-"`
}

type SubmitFeedbackInput struct {
	DifficultyRating int    `json:"difficulty_rating"`
	Comment          string `json:"comment"`
	ClientIP         string `json:"-"`
}

type SetLogOutput struct {
	ID                string    `json:"id"`
	ExerciseID        *string   `json:"exercise_id,omitempty"`
	CatalogExerciseID *string   `json:"catalog_exercise_id,omitempty"`
	ExerciseName      string    `json:"exercise_name"`
	SetNumber         int       `json:"set_number"`
	RepsDone          int       `json:"reps_done"`
	LoadKg            float64   `json:"load_kg"`
	Completed         bool      `json:"completed"`
	CreatedAt         time.Time `json:"created_at"`
}

type FeedbackOutput struct {
	ID               string    `json:"id"`
	DifficultyRating int       `json:"difficulty_rating"`
	Comment          string    `json:"comment"`
	CreatedAt        time.Time `json:"created_at"`
	UpdatedAt        time.Time `json:"updated_at"`
}

type ExecutedSessionOutput struct {
	ID                   string          `json:"id"`
	AssignmentID         string          `json:"assignment_id"`
	StudentID            string          `json:"student_id"`
	OrganizationID       string          `json:"organization_id"`
	AssignmentTitle      string          `json:"assignment_title"`
	VersionNumber        int             `json:"version_number"`
	ClientIdempotencyKey string          `json:"client_idempotency_key"`
	SessionID            *string         `json:"session_id,omitempty"`
	SessionTitle         string          `json:"session_title"`
	DayIndex             int             `json:"day_index"`
	StartedAt            time.Time       `json:"started_at"`
	FinishedAt           time.Time       `json:"finished_at"`
	RPE                  *int            `json:"rpe,omitempty"`
	Notes                string          `json:"notes"`
	TotalVolumeKg        float64         `json:"total_volume_kg"`
	CompletedSetsCount   int             `json:"completed_sets_count"`
	SetLogs              []SetLogOutput  `json:"set_logs"`
	Feedback             *FeedbackOutput `json:"feedback,omitempty"`
	CreatedAt            time.Time       `json:"created_at"`
}

type RecordExecutionOutput struct {
	IdempotentReplay bool                  `json:"idempotent_replay"`
	Execution        ExecutedSessionOutput `json:"execution"`
}

type TodayExerciseSummary struct {
	ID                string  `json:"id"`
	CatalogExerciseID *string `json:"catalog_exercise_id,omitempty"`
	LegacyExerciseID  *string `json:"legacy_exercise_id,omitempty"`
	MediaID           *string `json:"media_id,omitempty"`
	Name              string  `json:"name"`
	PrimaryMuscle     string  `json:"primary_muscle,omitempty"`
	Equipment         string  `json:"equipment,omitempty"`
	Sets              int     `json:"sets"`
	Reps              string  `json:"reps"`
	RestSeconds       int     `json:"rest_seconds"`
	Notes             string  `json:"notes,omitempty"`
	HasMedia          bool    `json:"has_media"`
}

type TodaySuggestionOutput struct {
	AssignmentID    string                 `json:"assignment_id"`
	AssignmentTitle string                 `json:"assignment_title"`
	Goal            string                 `json:"goal"`
	VersionNumber   int                    `json:"version_number"`
	SessionID       string                 `json:"session_id"`
	SessionTitle    string                 `json:"session_title"`
	DayOfWeek       int                    `json:"day_of_week"`
	ExactDayMatch   bool                   `json:"exact_day_match"`
	Exercises       []TodayExerciseSummary `json:"exercises"`
}

type TodayAssignmentItem struct {
	ID            string `json:"id"`
	TemplateTitle string `json:"template_title"`
	Goal          string `json:"goal"`
	VersionNumber int    `json:"version_number"`
	SessionCount  int    `json:"session_count"`
	Status        string `json:"status"`
}

type TodayDashboardOutput struct {
	StudentID            string                  `json:"student_id"`
	TodayWeekday         int                     `json:"today_weekday"`
	WeeklyCompletedCount int                     `json:"weekly_completed_count"`
	SuggestedWorkout     *TodaySuggestionOutput  `json:"suggested_workout,omitempty"`
	ActiveAssignments    []TodayAssignmentItem   `json:"active_assignments"`
	RecentExecutions     []ExecutedSessionOutput `json:"recent_executions"`
}
