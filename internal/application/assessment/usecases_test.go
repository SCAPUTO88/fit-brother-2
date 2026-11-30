package assessment

import (
	"context"
	"encoding/base64"
	"errors"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	domain "github.com/SCAPUTO88/fit-brother/internal/domain/assessment"
	"github.com/SCAPUTO88/fit-brother/internal/domain/errs"
	domainS "github.com/SCAPUTO88/fit-brother/internal/domain/student"
	domainU "github.com/SCAPUTO88/fit-brother/internal/domain/user"
	"github.com/SCAPUTO88/fit-brother/internal/infrastructure/crypto"
)

type fakeAssessmentRepo struct {
	assessments map[uuid.UUID]*domain.PhysicalAssessment
	weights     []*domain.WeightEntry
	weekly      []domain.WeeklyActivityPoint
	setRows     []domain.SetPerformanceRow
	opSnapshot  *domain.TrainerOperationalRaw
}

func newFakeAssessmentRepo() *fakeAssessmentRepo {
	return &fakeAssessmentRepo{
		assessments: make(map[uuid.UUID]*domain.PhysicalAssessment),
	}
}

func (f *fakeAssessmentRepo) CreateAssessment(_ context.Context, a *domain.PhysicalAssessment) error {
	f.assessments[a.ID] = a
	return nil
}

func (f *fakeAssessmentRepo) GetAssessmentByID(_ context.Context, id uuid.UUID) (*domain.PhysicalAssessment, error) {
	return f.assessments[id], nil
}

func (f *fakeAssessmentRepo) ListAssessmentsByStudent(_ context.Context, studentID uuid.UUID, _ int) ([]*domain.PhysicalAssessment, error) {
	var out []*domain.PhysicalAssessment
	for _, a := range f.assessments {
		if a.StudentID == studentID {
			out = append(out, a)
		}
	}
	return out, nil
}

func (f *fakeAssessmentRepo) DeleteAssessment(_ context.Context, id uuid.UUID) error {
	delete(f.assessments, id)
	return nil
}

func (f *fakeAssessmentRepo) CreateWeightEntry(_ context.Context, entry *domain.WeightEntry) error {
	f.weights = append(f.weights, entry)
	return nil
}

func (f *fakeAssessmentRepo) ListWeightEntriesByStudent(_ context.Context, studentID uuid.UUID, _ int) ([]*domain.WeightEntry, error) {
	var out []*domain.WeightEntry
	for _, w := range f.weights {
		if w.StudentID == studentID {
			out = append(out, w)
		}
	}
	return out, nil
}

func (f *fakeAssessmentRepo) GetStudentWeeklyExecutionStats(_ context.Context, _ uuid.UUID, _ []uuid.UUID, _ time.Time) ([]domain.WeeklyActivityPoint, error) {
	return f.weekly, nil
}

func (f *fakeAssessmentRepo) GetStudentSetHistory(_ context.Context, _ uuid.UUID, _ []uuid.UUID) ([]domain.SetPerformanceRow, error) {
	return f.setRows, nil
}

func (f *fakeAssessmentRepo) GetTrainerOperationalSnapshot(_ context.Context, _ uuid.UUID, _ []uuid.UUID, _ time.Time) (*domain.TrainerOperationalRaw, error) {
	return f.opSnapshot, nil
}

type fakeStudRepo struct {
	byID     map[uuid.UUID]*domainS.Student
	byUserID map[uuid.UUID]*domainS.Student
}

func (f *fakeStudRepo) Create(_ context.Context, _ *domainS.Student) error { return nil }
func (f *fakeStudRepo) GetByID(_ context.Context, id uuid.UUID) (*domainS.Student, error) {
	return f.byID[id], nil
}
func (f *fakeStudRepo) GetByUserID(_ context.Context, uid uuid.UUID) (*domainS.Student, error) {
	return f.byUserID[uid], nil
}
func (f *fakeStudRepo) GetByCPFHash(_ context.Context, _ string) (*domainS.Student, error) {
	return nil, nil
}
func (f *fakeStudRepo) ListByTrainer(_ context.Context, _ uuid.UUID) ([]*domainS.StudentBaseInfo, error) {
	return nil, nil
}
func (f *fakeStudRepo) Delete(_ context.Context, _ uuid.UUID) error { return nil }
func (f *fakeStudRepo) SaveBiometric(_ context.Context, _ *domainS.BiometricData) error {
	return nil
}

type fakeOrgAccess struct {
	orgsByUser map[uuid.UUID][]uuid.UUID
	rels       map[string]bool
}

func (f *fakeOrgAccess) ListActiveOrgIDsForUser(_ context.Context, userID uuid.UUID, _ string) ([]uuid.UUID, error) {
	return f.orgsByUser[userID], nil
}

func (f *fakeOrgAccess) HasActiveRelationship(_ context.Context, trainerID, studentID uuid.UUID) (bool, error) {
	return f.rels[trainerID.String()+":"+studentID.String()], nil
}

func newTestEncryptor(t *testing.T) TextEncryptor {
	t.Helper()
	key := base64.StdEncoding.EncodeToString([]byte("12345678901234567890123456789012"))
	enc, err := crypto.NewAESEncryptor(key)
	require.NoError(t, err)
	return enc
}

func TestCreateFlexibleAssessmentAndEvolutionAntiBOLA(t *testing.T) {
	orgID := uuid.New()
	trainerID := uuid.New()
	otherTrainerID := uuid.New()
	stuUserID := uuid.New()
	stuID := uuid.New()

	repo := newFakeAssessmentRepo()
	stu := &domainS.Student{ID: stuID, UserID: stuUserID}
	studRepo := &fakeStudRepo{
		byID:     map[uuid.UUID]*domainS.Student{stuID: stu},
		byUserID: map[uuid.UUID]*domainS.Student{stuUserID: stu},
	}
	orgAccess := &fakeOrgAccess{
		orgsByUser: map[uuid.UUID][]uuid.UUID{
			trainerID: {orgID},
			stuUserID: {orgID},
		},
		rels: map[string]bool{
			trainerID.String() + ":" + stuID.String(): true,
		},
	}

	uc := NewUseCase(repo, studRepo, orgAccess, nil, nil, newTestEncryptor(t))

	// Avaliação vazia deve falhar
	_, err := uc.CreateAssessment(context.Background(), trainerID, domainU.RoleTrainer, stuID.String(), CreateAssessmentInput{})
	require.Error(t, err)
	assert.True(t, errors.Is(err, errs.ErrInvalidInput))

	// Avaliação parcial apenas com peso e cintura funciona e sincroniza weight_entries
	weight := 80.5
	out, err := uc.CreateAssessment(context.Background(), trainerID, domainU.RoleTrainer, stuID.String(), CreateAssessmentInput{
		Method:   "TAPE_MEASURE",
		WeightKg: &weight,
		Notes:    "Evolução consistente sem dor articular",
		Measurements: []MeasurementInput{
			{Site: "waist", ValueCm: 84.0},
		},
	})
	require.NoError(t, err)
	assert.Equal(t, "TAPE_MEASURE", out.Method)
	assert.NotNil(t, out.WeightKg)
	assert.Nil(t, out.BMI)
	assert.Equal(t, "Evolução consistente sem dor articular", out.Notes)
	require.Len(t, out.Measurements, 1)
	assert.Equal(t, "Cintura", out.Measurements[0].LabelPT)
	assert.Len(t, repo.weights, 1)

	// Treinador sem vínculo ativo é bloqueado
	_, err = uc.CreateAssessment(context.Background(), otherTrainerID, domainU.RoleTrainer, stuID.String(), CreateAssessmentInput{
		WeightKg: &weight,
	})
	require.Error(t, err)
	assert.True(t, errors.Is(err, errs.ErrForbidden))

	// Aluno acessa própria evolução com disclaimer não-clínico
	repo.setRows = []domain.SetPerformanceRow{
		{ExerciseName: "Supino Reto", LoadKg: 70, RepsDone: 8, FinishedAt: time.Now().UTC()},
	}
	evo, err := uc.GetStudentEvolution(context.Background(), stuUserID, domainU.RoleStudent, "me")
	require.NoError(t, err)
	assert.Equal(t, domain.InformationalDisclaimer, evo.Disclaimer)
	require.Len(t, evo.WeightSeries, 1)
	require.Len(t, evo.PersonalRecords, 1)
	assert.Equal(t, "Supino Reto", evo.PersonalRecords[0].ExerciseName)
}

func TestGetTrainerDashboardKPIs(t *testing.T) {
	trainerID := uuid.New()
	orgID := uuid.New()
	now := time.Now().UTC()
	recentExec := now.AddDate(0, 0, -3)
	oldExec := now.AddDate(0, 0, -25)
	recentAssess := now.AddDate(0, 0, -5)
	w := 76.2

	repo := newFakeAssessmentRepo()
	repo.opSnapshot = &domain.TrainerOperationalRaw{
		ExecutionsLast7d: 4,
		Students: []domain.TrainerStudentOperationalRow{
			{
				StudentID:         uuid.New(),
				FullName:          "Aluno Ativo",
				Email:             "ativo@fit.test",
				LastExecutionAt:   &recentExec,
				LastAssessmentOn:  &recentAssess,
				ActiveAssignments: 1,
				LatestWeightKg:    &w,
			},
			{
				StudentID:         uuid.New(),
				FullName:          "Aluno Sem Treino",
				Email:             "sem@fit.test",
				LastExecutionAt:   &oldExec,
				LastAssessmentOn:  nil,
				ActiveAssignments: 0,
				LegacyActivePlans: 0,
			},
		},
	}

	uc := NewUseCase(
		repo,
		&fakeStudRepo{},
		&fakeOrgAccess{orgsByUser: map[uuid.UUID][]uuid.UUID{trainerID: {orgID}}},
		nil, nil, nil,
	)

	// Aluno não acessa dashboard operacional do treinador
	_, err := uc.GetTrainerDashboard(context.Background(), uuid.New(), domainU.RoleStudent)
	assert.True(t, errors.Is(err, errs.ErrForbidden))

	dash, err := uc.GetTrainerDashboard(context.Background(), trainerID, domainU.RoleTrainer)
	require.NoError(t, err)
	assert.Equal(t, 2, dash.TotalStudents)
	assert.Equal(t, 1, dash.ActiveStudents14d)
	assert.Equal(t, 1, dash.InactiveStudents14d)
	assert.Equal(t, 1, dash.StudentsWithoutWorkout)
	assert.Equal(t, 1, dash.PendingAssessmentsCount)
	assert.InDelta(t, 50.0, dash.AdherencePct7d, 0.1)
	assert.Equal(t, 4, dash.ExecutionsLast7d)
}
