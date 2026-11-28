package execution

import (
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/SCAPUTO88/fit-brother/internal/domain/errs"
)

type SetLog struct {
	ID                uuid.UUID
	ExecutedSessionID uuid.UUID
	ExerciseID        *uuid.UUID
	CatalogExerciseID *uuid.UUID
	ExerciseName      string
	SetNumber         int
	RepsDone          int
	LoadKg            float64
	Completed         bool
	CreatedAt         time.Time
}

type WorkoutFeedback struct {
	ID                uuid.UUID
	ExecutedSessionID uuid.UUID
	StudentID         uuid.UUID
	DifficultyRating  int
	Comment           string
	CreatedAt         time.Time
	UpdatedAt         time.Time
}

type ExecutedWorkoutSession struct {
	ID                   uuid.UUID
	AssignmentID         uuid.UUID
	StudentID            uuid.UUID
	OrganizationID       uuid.UUID
	AssignmentTitle      string
	VersionNumber        int
	ClientIdempotencyKey string
	SessionID            *uuid.UUID
	SessionTitle         string
	DayIndex             int
	StartedAt            time.Time
	FinishedAt           time.Time
	RPE                  *int
	Notes                string
	SetLogs              []SetLog
	Feedback             *WorkoutFeedback
	CreatedAt            time.Time
}

func (s *ExecutedWorkoutSession) TotalVolumeKg() float64 {
	total := 0.0
	for _, sl := range s.SetLogs {
		if !sl.Completed {
			continue
		}
		total += sl.LoadKg * float64(sl.RepsDone)
	}
	return total
}

func (s *ExecutedWorkoutSession) CompletedSetsCount() int {
	count := 0
	for _, sl := range s.SetLogs {
		if sl.Completed {
			count++
		}
	}
	return count
}

func NormalizeIdempotencyKey(raw string) (string, error) {
	key := strings.TrimSpace(raw)
	if len(key) < 8 || len(key) > 128 {
		return "", fmt.Errorf("%w: client_idempotency_key deve ter entre 8 e 128 caracteres", errs.ErrInvalidInput)
	}
	return key, nil
}

func ValidateDayIndex(day int) error {
	if day < 0 || day > 6 {
		return fmt.Errorf("%w: day_index deve estar entre 0 e 6", errs.ErrInvalidInput)
	}
	return nil
}

func ValidateRPE(rpe *int) error {
	if rpe == nil {
		return nil
	}
	if *rpe < 1 || *rpe > 10 {
		return fmt.Errorf("%w: rpe deve estar entre 1 e 10", errs.ErrInvalidInput)
	}
	return nil
}

func ValidateDifficultyRating(rating int) error {
	if rating < 1 || rating > 5 {
		return fmt.Errorf("%w: difficulty_rating deve estar entre 1 e 5", errs.ErrInvalidInput)
	}
	return nil
}

func ValidateAndNormalizeSetLogs(sessionID uuid.UUID, inputs []SetLog) ([]SetLog, error) {
	out := make([]SetLog, 0, len(inputs))
	now := time.Now().UTC()
	for i, raw := range inputs {
		name := strings.TrimSpace(raw.ExerciseName)
		if name == "" {
			return nil, fmt.Errorf("%w: nome do exercício é obrigatório na série %d", errs.ErrInvalidInput, i+1)
		}
		if raw.SetNumber < 1 {
			return nil, fmt.Errorf("%w: set_number deve ser >= 1", errs.ErrInvalidInput)
		}
		if raw.RepsDone < 0 {
			return nil, fmt.Errorf("%w: reps_done não pode ser negativo", errs.ErrInvalidInput)
		}
		if raw.LoadKg < 0 {
			return nil, fmt.Errorf("%w: load_kg não pode ser negativo", errs.ErrInvalidInput)
		}
		id := raw.ID
		if id == uuid.Nil {
			id = uuid.New()
		}
		out = append(out, SetLog{
			ID:                id,
			ExecutedSessionID: sessionID,
			ExerciseID:        copyUUID(raw.ExerciseID),
			CatalogExerciseID: copyUUID(raw.CatalogExerciseID),
			ExerciseName:      name,
			SetNumber:         raw.SetNumber,
			RepsDone:          raw.RepsDone,
			LoadKg:            raw.LoadKg,
			Completed:         raw.Completed,
			CreatedAt:         now,
		})
	}
	return out, nil
}

func copyUUID(in *uuid.UUID) *uuid.UUID {
	if in == nil || *in == uuid.Nil {
		return nil
	}
	v := *in
	return &v
}
