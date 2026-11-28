package execution

import (
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/SCAPUTO88/fit-brother/internal/domain/errs"
)

func TestExecutionValidationsAndVolume(t *testing.T) {
	_, err := NormalizeIdempotencyKey("short")
	require.ErrorIs(t, err, errs.ErrInvalidInput)

	key, err := NormalizeIdempotencyKey("  exec-key-12345678  ")
	require.NoError(t, err)
	assert.Equal(t, "exec-key-12345678", key)

	require.ErrorIs(t, ValidateDayIndex(-1), errs.ErrInvalidInput)
	require.ErrorIs(t, ValidateDayIndex(7), errs.ErrInvalidInput)
	require.NoError(t, ValidateDayIndex(3))

	badRPE := 11
	require.ErrorIs(t, ValidateRPE(&badRPE), errs.ErrInvalidInput)
	goodRPE := 8
	require.NoError(t, ValidateRPE(&goodRPE))

	require.ErrorIs(t, ValidateDifficultyRating(0), errs.ErrInvalidInput)
	require.ErrorIs(t, ValidateDifficultyRating(6), errs.ErrInvalidInput)
	require.NoError(t, ValidateDifficultyRating(4))

	sessID := uuid.New()
	logs, err := ValidateAndNormalizeSetLogs(sessID, []SetLog{
		{ExerciseName: "Supino Reto", SetNumber: 1, RepsDone: 10, LoadKg: 60.0, Completed: true},
		{ExerciseName: "Supino Reto", SetNumber: 2, RepsDone: 8, LoadKg: 65.0, Completed: true},
		{ExerciseName: "Supino Reto", SetNumber: 3, RepsDone: 10, LoadKg: 60.0, Completed: false},
	})
	require.NoError(t, err)
	require.Len(t, logs, 3)

	exec := &ExecutedWorkoutSession{
		ID:         sessID,
		StartedAt:  time.Now().Add(-30 * time.Minute),
		FinishedAt: time.Now(),
		SetLogs:    logs,
	}
	assert.Equal(t, 2, exec.CompletedSetsCount())
	assert.InDelta(t, 1120.0, exec.TotalVolumeKg(), 0.001)
}
