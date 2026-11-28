package execution

import (
	"context"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/SCAPUTO88/fit-brother/internal/domain/errs"
	domainExec "github.com/SCAPUTO88/fit-brother/internal/domain/execution"
	domainPrivacy "github.com/SCAPUTO88/fit-brother/internal/domain/privacy"
	domainS "github.com/SCAPUTO88/fit-brother/internal/domain/student"
	domainU "github.com/SCAPUTO88/fit-brother/internal/domain/user"
	domainWorkout "github.com/SCAPUTO88/fit-brother/internal/domain/workout"
)

type fakeExecRepo struct {
	byID   map[uuid.UUID]*domainExec.ExecutedWorkoutSession
	byKey  map[string]*domainExec.ExecutedWorkoutSession
	audits []string
}

func newFakeExecRepo() *fakeExecRepo {
	return &fakeExecRepo{
		byID:  make(map[uuid.UUID]*domainExec.ExecutedWorkoutSession),
		byKey: make(map[string]*domainExec.ExecutedWorkoutSession),
	}
}

func (f *fakeExecRepo) CreateExecutionIfAbsent(_ context.Context, exec *domainExec.ExecutedWorkoutSession) (bool, error) {
	if _, exists := f.byKey[exec.ClientIdempotencyKey]; exists {
		return false, nil
	}
	copyExec := *exec
	copyExec.SetLogs = append([]domainExec.SetLog(nil), exec.SetLogs...)
	f.byID[exec.ID] = &copyExec
	f.byKey[exec.ClientIdempotencyKey] = &copyExec
	return true, nil
}

func (f *fakeExecRepo) CreateSetLogs(_ context.Context, logs []domainExec.SetLog) error {
	if len(logs) == 0 {
		return nil
	}
	if sess, ok := f.byID[logs[0].ExecutedSessionID]; ok {
		sess.SetLogs = append([]domainExec.SetLog(nil), logs...)
	}
	return nil
}

func (f *fakeExecRepo) UpsertFeedback(_ context.Context, fb *domainExec.WorkoutFeedback) error {
	if sess, ok := f.byID[fb.ExecutedSessionID]; ok {
		copyFB := *fb
		sess.Feedback = &copyFB
	}
	return nil
}

func (f *fakeExecRepo) GetByID(_ context.Context, id uuid.UUID) (*domainExec.ExecutedWorkoutSession, error) {
	return f.byID[id], nil
}

func (f *fakeExecRepo) GetByIdempotencyKey(_ context.Context, key string) (*domainExec.ExecutedWorkoutSession, error) {
	return f.byKey[key], nil
}

func (f *fakeExecRepo) ListByStudent(_ context.Context, studentID uuid.UUID, _ int) ([]*domainExec.ExecutedWorkoutSession, error) {
	var out []*domainExec.ExecutedWorkoutSession
	for _, s := range f.byID {
		if s.StudentID == studentID {
			out = append(out, s)
		}
	}
	return out, nil
}

func (f *fakeExecRepo) CountCompletedSince(_ context.Context, studentID uuid.UUID, since time.Time) (int, error) {
	count := 0
	for _, s := range f.byID {
		if s.StudentID == studentID && !s.FinishedAt.Before(since) {
			count++
		}
	}
	return count, nil
}

type fakeBuilderRepo struct {
	assignments map[uuid.UUID]*domainWorkout.WorkoutAssignment
}

func (f *fakeBuilderRepo) CreateTemplate(context.Context, *domainWorkout.WorkoutTemplate) error {
	return nil
}

func (f *fakeBuilderRepo) GetTemplateByID(context.Context, uuid.UUID) (*domainWorkout.WorkoutTemplate, error) {
	return nil, nil
}

func (f *fakeBuilderRepo) ListTemplatesByOrganization(context.Context, uuid.UUID, bool) ([]*domainWorkout.WorkoutTemplate, error) {
	return nil, nil
}

func (f *fakeBuilderRepo) UpdateTemplateDraft(context.Context, *domainWorkout.WorkoutTemplate) error {
	return nil
}

func (f *fakeBuilderRepo) SetTemplateArchived(context.Context, uuid.UUID, bool) error {
	return nil
}

func (f *fakeBuilderRepo) NextVersionNumber(context.Context, uuid.UUID) (int, error) {
	return 1, nil
}

func (f *fakeBuilderRepo) CreateVersion(context.Context, *domainWorkout.WorkoutVersion) error {
	return nil
}

func (f *fakeBuilderRepo) GetVersionByID(context.Context, uuid.UUID) (*domainWorkout.WorkoutVersion, error) {
	return nil, nil
}

func (f *fakeBuilderRepo) ListVersionsByTemplate(context.Context, uuid.UUID) ([]*domainWorkout.WorkoutVersion, error) {
	return nil, nil
}

func (f *fakeBuilderRepo) CreateAssignment(context.Context, *domainWorkout.WorkoutAssignment) error {
	return nil
}

func (f *fakeBuilderRepo) GetAssignmentByID(_ context.Context, id uuid.UUID) (*domainWorkout.WorkoutAssignment, error) {
	return f.assignments[id], nil
}

func (f *fakeBuilderRepo) ListAssignmentsByStudent(_ context.Context, studentID uuid.UUID) ([]*domainWorkout.WorkoutAssignment, error) {
	var out []*domainWorkout.WorkoutAssignment
	for _, a := range f.assignments {
		if a.StudentID == studentID {
			out = append(out, a)
		}
	}
	return out, nil
}

func (f *fakeBuilderRepo) ListAssignmentsByOrganization(context.Context, uuid.UUID, *uuid.UUID) ([]*domainWorkout.WorkoutAssignment, error) {
	return nil, nil
}

func (f *fakeBuilderRepo) UpdateAssignmentStatus(context.Context, uuid.UUID, string) error {
	return nil
}

type fakeStudRepo struct {
	byUser map[uuid.UUID]*domainS.Student
}

func (f *fakeStudRepo) Create(context.Context, *domainS.Student) error { return nil }
func (f *fakeStudRepo) GetByID(context.Context, uuid.UUID) (*domainS.Student, error) {
	return nil, nil
}

func (f *fakeStudRepo) GetByUserID(_ context.Context, userID uuid.UUID) (*domainS.Student, error) {
	return f.byUser[userID], nil
}

func (f *fakeStudRepo) GetByCPFHash(context.Context, string) (*domainS.Student, error) {
	return nil, nil
}

func (f *fakeStudRepo) ListByTrainer(context.Context, uuid.UUID) ([]*domainS.StudentBaseInfo, error) {
	return nil, nil
}

func (f *fakeStudRepo) Delete(context.Context, uuid.UUID) error                     { return nil }
func (f *fakeStudRepo) SaveBiometric(context.Context, *domainS.BiometricData) error { return nil }

type fakeOrgPort struct {
	orgs map[uuid.UUID][]uuid.UUID
	rels map[string]bool
}

func (f *fakeOrgPort) ListActiveOrgIDsForUser(_ context.Context, userID uuid.UUID, _ string) ([]uuid.UUID, error) {
	return f.orgs[userID], nil
}

func (f *fakeOrgPort) HasActiveRelationship(_ context.Context, trainerUserID, studentID uuid.UUID) (bool, error) {
	return f.rels[trainerUserID.String()+":"+studentID.String()], nil
}

type fakePrivacyRepo struct{}

func (f *fakePrivacyRepo) CreateConsent(context.Context, *domainPrivacy.ConsentRecord) error {
	return nil
}

func (f *fakePrivacyRepo) ListConsentsByUser(context.Context, uuid.UUID) ([]*domainPrivacy.ConsentRecord, error) {
	return nil, nil
}

func (f *fakePrivacyRepo) CreatePrivacyRequest(context.Context, *domainPrivacy.PrivacyRequest) error {
	return nil
}

func (f *fakePrivacyRepo) ListPrivacyRequestsByUser(context.Context, uuid.UUID) ([]*domainPrivacy.PrivacyRequest, error) {
	return nil, nil
}

func (f *fakePrivacyRepo) CompletePrivacyRequestsByUserAndType(context.Context, uuid.UUID, string) error {
	return nil
}

func (f *fakePrivacyRepo) RecordAuditEvent(context.Context, *domainPrivacy.AuditEvent) error {
	return nil
}

func (f *fakePrivacyRepo) ListAuditEventsForUser(context.Context, uuid.UUID, int) ([]*domainPrivacy.AuditEvent, error) {
	return nil, nil
}

func TestRecordExecutionIdempotencyAndAntiBOLA(t *testing.T) {
	orgID := uuid.New()
	trainerID := uuid.New()
	otherTrainerID := uuid.New()
	studUserID := uuid.New()
	otherStudUserID := uuid.New()
	studentID := uuid.New()
	otherStudentID := uuid.New()
	assignmentID := uuid.New()
	sessionID := uuid.New()
	exID := uuid.New()

	execRepo := newFakeExecRepo()
	builderRepo := &fakeBuilderRepo{
		assignments: map[uuid.UUID]*domainWorkout.WorkoutAssignment{
			assignmentID: {
				ID:             assignmentID,
				OrganizationID: orgID,
				StudentID:      studentID,
				TrainerUserID:  trainerID,
				TemplateTitle:  "Hipertrofia A/B",
				VersionNumber:  1,
				Status:         domainWorkout.AssignmentStatusActive,
				SnapshotStructure: domainWorkout.WorkoutStructure{
					Sessions: []domainWorkout.TemplateSession{
						{
							ID:        sessionID,
							Title:     "Treino A",
							DayOfWeek: int(time.Now().UTC().Weekday()),
							Exercises: []domainWorkout.TemplateExercise{
								{ID: exID, Name: "Supino Reto", Sets: 3, Reps: "10", RestSeconds: 60},
							},
						},
					},
				},
			},
		},
	}
	studRepo := &fakeStudRepo{
		byUser: map[uuid.UUID]*domainS.Student{
			studUserID:      {ID: studentID, UserID: studUserID},
			otherStudUserID: {ID: otherStudentID, UserID: otherStudUserID},
		},
	}
	orgPort := &fakeOrgPort{
		orgs: map[uuid.UUID][]uuid.UUID{
			studUserID:      {orgID},
			otherStudUserID: {orgID},
			trainerID:       {orgID},
			otherTrainerID:  {uuid.New()},
		},
		rels: map[string]bool{
			trainerID.String() + ":" + studentID.String(): true,
		},
	}

	uc := NewUseCase(execRepo, builderRepo, studRepo, orgPort, &fakePrivacyRepo{}, nil)
	ctx := context.Background()

	// 1. Today dashboard
	today, err := uc.GetTodayDashboard(ctx, studUserID, domainU.RoleStudent)
	require.NoError(t, err)
	require.NotNil(t, today.SuggestedWorkout)
	assert.Equal(t, assignmentID.String(), today.SuggestedWorkout.AssignmentID)
	assert.True(t, today.SuggestedWorkout.ExactDayMatch)

	// 2. First submit creates new record
	rpe := 8
	key := "mobile-exec-key-0001"
	firstOut, err := uc.RecordExecution(ctx, studUserID, domainU.RoleStudent, RecordExecutionInput{
		AssignmentID:         assignmentID.String(),
		ClientIdempotencyKey: key,
		SessionID:            sessionID.String(),
		DayIndex:             1,
		RPE:                  &rpe,
		SetLogs: []SetLogInput{
			{ExerciseID: exID.String(), SetNumber: 1, RepsDone: 10, LoadKg: 60, Completed: true},
			{ExerciseID: exID.String(), SetNumber: 2, RepsDone: 8, LoadKg: 65, Completed: true},
		},
		Feedback: &FeedbackInput{DifficultyRating: 4, Comment: "Ótima evolução"},
	})
	require.NoError(t, err)
	assert.False(t, firstOut.IdempotentReplay)
	assert.Equal(t, "Supino Reto", firstOut.Execution.SetLogs[0].ExerciseName)
	assert.InDelta(t, 1120.0, firstOut.Execution.TotalVolumeKg, 0.01)

	// 3. Duplicate submit with same key returns IdempotentReplay=true without duplicating
	replayOut, err := uc.RecordExecution(ctx, studUserID, domainU.RoleStudent, RecordExecutionInput{
		AssignmentID:         assignmentID.String(),
		ClientIdempotencyKey: key,
		SessionID:            sessionID.String(),
		DayIndex:             1,
		SetLogs: []SetLogInput{
			{ExerciseID: exID.String(), SetNumber: 1, RepsDone: 10, LoadKg: 60, Completed: true},
		},
	})
	require.NoError(t, err)
	assert.True(t, replayOut.IdempotentReplay)
	assert.Equal(t, firstOut.Execution.ID, replayOut.Execution.ID)
	assert.Len(t, execRepo.byID, 1)

	// 4. Other student cannot submit to someone else's assignment
	_, err = uc.RecordExecution(ctx, otherStudUserID, domainU.RoleStudent, RecordExecutionInput{
		AssignmentID:         assignmentID.String(),
		ClientIdempotencyKey: "other-student-key-999",
		DayIndex:             1,
	})
	require.ErrorIs(t, err, errs.ErrForbidden)

	// 5. Trainer with active relationship sees history; unrelated trainer blocked
	listOK, err := uc.ListExecutions(ctx, trainerID, domainU.RoleTrainer, studentID.String(), 20)
	require.NoError(t, err)
	require.Len(t, listOK, 1)

	_, err = uc.ListExecutions(ctx, otherTrainerID, domainU.RoleTrainer, studentID.String(), 20)
	require.ErrorIs(t, err, errs.ErrForbidden)
}
