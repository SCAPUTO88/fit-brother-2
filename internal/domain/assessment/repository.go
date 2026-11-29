package assessment

import (
	"context"
	"time"

	"github.com/google/uuid"
)

type Repository interface {
	CreateAssessment(ctx context.Context, assessment *PhysicalAssessment) error
	GetAssessmentByID(ctx context.Context, id uuid.UUID) (*PhysicalAssessment, error)
	ListAssessmentsByStudent(ctx context.Context, studentID uuid.UUID, limit int) ([]*PhysicalAssessment, error)
	DeleteAssessment(ctx context.Context, id uuid.UUID) error

	CreateWeightEntry(ctx context.Context, entry *WeightEntry) error
	ListWeightEntriesByStudent(ctx context.Context, studentID uuid.UUID, limit int) ([]*WeightEntry, error)

	GetStudentWeeklyExecutionStats(ctx context.Context, studentID uuid.UUID, orgIDs []uuid.UUID, since time.Time) ([]WeeklyActivityPoint, error)
	GetStudentSetHistory(ctx context.Context, studentID uuid.UUID, orgIDs []uuid.UUID) ([]SetPerformanceRow, error)
	GetTrainerOperationalSnapshot(ctx context.Context, trainerUserID uuid.UUID, orgIDs []uuid.UUID, now time.Time) (*TrainerOperationalRaw, error)
}
