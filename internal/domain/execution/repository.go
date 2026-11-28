package execution

import (
	"context"
	"time"

	"github.com/google/uuid"
)

type Repository interface {
	CreateExecutionIfAbsent(ctx context.Context, exec *ExecutedWorkoutSession) (bool, error)
	CreateSetLogs(ctx context.Context, logs []SetLog) error
	UpsertFeedback(ctx context.Context, fb *WorkoutFeedback) error
	GetByID(ctx context.Context, id uuid.UUID) (*ExecutedWorkoutSession, error)
	GetByIdempotencyKey(ctx context.Context, key string) (*ExecutedWorkoutSession, error)
	ListByStudent(ctx context.Context, studentID uuid.UUID, limit int) ([]*ExecutedWorkoutSession, error)
	CountCompletedSince(ctx context.Context, studentID uuid.UUID, since time.Time) (int, error)
}
