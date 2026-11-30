package assessment

import (
	"fmt"
	"math"
	"sort"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/SCAPUTO88/fit-brother/internal/domain/errs"
)

const (
	MethodGeneral     = "GENERAL"
	MethodBioimp      = "BIOIMPEDANCE"
	MethodSkinfold    = "SKINFOLD"
	MethodTapeMeasure = "TAPE_MEASURE"
	MethodSelfReport  = "SELF_REPORT"

	InformationalDisclaimer = "Indicadores exclusivamente informativos para acompanhamento físico; não constituem diagnóstico clínico."
)

var validMethods = map[string]struct{}{
	MethodGeneral:     {},
	MethodBioimp:      {},
	MethodSkinfold:    {},
	MethodTapeMeasure: {},
	MethodSelfReport:  {},
}

var MeasurementSiteLabels = map[string]string{
	"chest":     "Tórax",
	"waist":     "Cintura",
	"abdomen":   "Abdômen",
	"hip":       "Quadril",
	"neck":      "Pescoço",
	"shoulder":  "Ombros",
	"arm_r":     "Braço Direito",
	"arm_l":     "Braço Esquerdo",
	"forearm_r": "Antebraço Direito",
	"forearm_l": "Antebraço Esquerdo",
	"thigh_r":   "Coxa Direita",
	"thigh_l":   "Coxa Esquerda",
	"calf_r":    "Panturrilha Direita",
	"calf_l":    "Panturrilha Esquerda",
}

type BodyMeasurement struct {
	ID           uuid.UUID `json:"id"`
	AssessmentID uuid.UUID `json:"assessment_id"`
	Site         string    `json:"site"`
	ValueCm      float64   `json:"value_cm"`
}

type PhysicalAssessment struct {
	ID             uuid.UUID         `json:"id"`
	OrganizationID uuid.UUID         `json:"organization_id"`
	StudentID      uuid.UUID         `json:"student_id"`
	AssessorUserID uuid.UUID         `json:"assessor_user_id"`
	AssessedOn     time.Time         `json:"assessed_on"`
	Method         string            `json:"method"`
	WeightKg       *float64          `json:"weight_kg,omitempty"`
	HeightCm       *float64          `json:"height_cm,omitempty"`
	BMI            *float64          `json:"bmi,omitempty"`
	BodyFatPct     *float64          `json:"body_fat_pct,omitempty"`
	LeanMassKg     *float64          `json:"lean_mass_kg,omitempty"`
	NotesEncrypted *string           `json:"-"`
	Measurements   []BodyMeasurement `json:"measurements"`
	CreatedAt      time.Time         `json:"created_at"`
	UpdatedAt      time.Time         `json:"updated_at"`
}

type WeightEntry struct {
	ID               uuid.UUID  `json:"id"`
	OrganizationID   uuid.UUID  `json:"organization_id"`
	StudentID        uuid.UUID  `json:"student_id"`
	RecordedByUserID uuid.UUID  `json:"recorded_by_user_id"`
	AssessmentID     *uuid.UUID `json:"assessment_id,omitempty"`
	WeightKg         float64    `json:"weight_kg"`
	RecordedAt       time.Time  `json:"recorded_at"`
}

type WeeklyActivityPoint struct {
	WeekStart     time.Time `db:"week_start" json:"week_start"`
	SessionsCount int       `db:"sessions_count" json:"sessions_count"`
	TotalVolumeKg float64   `db:"total_volume_kg" json:"total_volume_kg"`
	TotalSets     int       `db:"total_sets" json:"total_sets"`
}

type SetPerformanceRow struct {
	ExerciseName string    `db:"exercise_name"`
	LoadKg       float64   `db:"load_kg"`
	RepsDone     int       `db:"reps_done"`
	FinishedAt   time.Time `db:"finished_at"`
}

type ExerciseTrendPoint struct {
	Date          string  `json:"date"`
	MaxLoadKg     float64 `json:"max_load_kg"`
	TotalVolumeKg float64 `json:"total_volume_kg"`
}

type ExercisePRRecord struct {
	ExerciseName   string               `json:"exercise_name"`
	MaxLoadKg      float64              `json:"max_load_kg"`
	RepsAtMaxLoad  int                  `json:"reps_at_max_load"`
	MaxSetVolumeKg float64              `json:"max_set_volume_kg"`
	AchievedAt     time.Time            `json:"achieved_at"`
	Trend          []ExerciseTrendPoint `json:"trend"`
}

type TrainerStudentOperationalRow struct {
	StudentID            uuid.UUID  `db:"student_id"`
	FullName             string     `db:"full_name"`
	Email                string     `db:"email"`
	LastExecutionAt      *time.Time `db:"last_execution_at"`
	LastAssessmentOn     *time.Time `db:"last_assessment_on"`
	ActiveAssignments    int        `db:"active_assignments"`
	LegacyActivePlans    int        `db:"legacy_active_plans"`
	LatestWeightKg       *float64   `db:"latest_weight_kg"`
	NextExpiringUntil    *time.Time `db:"next_expiring_until"`
	NextExpiringAssignID *uuid.UUID `db:"next_expiring_assign_id"`
}

type RecentStudentFeedbackRow struct {
	ExecutionID      uuid.UUID `db:"execution_id"`
	StudentID        uuid.UUID `db:"student_id"`
	StudentName      string    `db:"student_name"`
	SessionTitle     string    `db:"session_title"`
	DifficultyRating int       `db:"difficulty_rating"`
	Comment          string    `db:"comment"`
	CreatedAt        time.Time `db:"created_at"`
}

type ExpiringAssignmentRow struct {
	AssignmentID  uuid.UUID `db:"assignment_id"`
	StudentID     uuid.UUID `db:"student_id"`
	StudentName   string    `db:"student_name"`
	TemplateTitle string    `db:"template_title"`
	ValidUntil    time.Time `db:"valid_until"`
}

type TrainerOperationalRaw struct {
	Students            []TrainerStudentOperationalRow
	RecentFeedbacks     []RecentStudentFeedbackRow
	ExpiringAssignments []ExpiringAssignmentRow
	ExecutionsLast7d    int
}

func NormalizeMethod(raw string) (string, error) {
	m := strings.ToUpper(strings.TrimSpace(raw))
	if m == "" {
		return MethodGeneral, nil
	}
	if _, ok := validMethods[m]; !ok {
		return "", fmt.Errorf("%w: método de avaliação inválido (%s)", errs.ErrInvalidInput, raw)
	}
	return m, nil
}

func NormalizeSite(raw string) (string, error) {
	s := strings.ToLower(strings.TrimSpace(raw))
	if s == "" {
		return "", fmt.Errorf("%w: região corporal é obrigatória na medida", errs.ErrInvalidInput)
	}
	if _, ok := MeasurementSiteLabels[s]; !ok {
		return "", fmt.Errorf("%w: região corporal não suportada: %s", errs.ErrInvalidInput, raw)
	}
	return s, nil
}

func ValidateWeightKg(w float64) error {
	if math.IsNaN(w) || math.IsInf(w, 0) || w <= 0 || w > 500 {
		return fmt.Errorf("%w: peso deve estar entre 0.1 e 500 kg", errs.ErrInvalidInput)
	}
	return nil
}

func ValidateOptionalMetrics(weightKg, heightCm, bodyFatPct, leanMassKg *float64) error {
	if weightKg != nil {
		if err := ValidateWeightKg(*weightKg); err != nil {
			return err
		}
	}
	if heightCm != nil {
		if math.IsNaN(*heightCm) || math.IsInf(*heightCm, 0) || *heightCm <= 0 || *heightCm > 300 {
			return fmt.Errorf("%w: altura deve estar entre 0.1 e 300 cm", errs.ErrInvalidInput)
		}
	}
	if bodyFatPct != nil {
		if math.IsNaN(*bodyFatPct) || math.IsInf(*bodyFatPct, 0) || *bodyFatPct < 0 || *bodyFatPct > 100 {
			return fmt.Errorf("%w: percentual de gordura deve estar entre 0 e 100", errs.ErrInvalidInput)
		}
	}
	if leanMassKg != nil {
		if math.IsNaN(*leanMassKg) || math.IsInf(*leanMassKg, 0) || *leanMassKg <= 0 || *leanMassKg > 500 {
			return fmt.Errorf("%w: massa magra deve estar entre 0.1 e 500 kg", errs.ErrInvalidInput)
		}
	}
	return nil
}

func CalculateOptionalBMI(weightKg, heightCm *float64) *float64 {
	if weightKg == nil || heightCm == nil || *weightKg <= 0 || *heightCm <= 0 {
		return nil
	}
	hMeters := *heightCm / 100.0
	bmi := math.Round((*weightKg/(hMeters*hMeters))*100) / 100
	return &bmi
}

func NormalizeMeasurements(assessmentID uuid.UUID, raw []BodyMeasurement) ([]BodyMeasurement, error) {
	if len(raw) == 0 {
		return []BodyMeasurement{}, nil
	}
	seen := make(map[string]struct{}, len(raw))
	out := make([]BodyMeasurement, 0, len(raw))
	for _, item := range raw {
		site, err := NormalizeSite(item.Site)
		if err != nil {
			return nil, err
		}
		if math.IsNaN(item.ValueCm) || math.IsInf(item.ValueCm, 0) || item.ValueCm <= 0 || item.ValueCm > 400 {
			return nil, fmt.Errorf("%w: medida de %s deve estar entre 0.1 e 400 cm", errs.ErrInvalidInput, site)
		}
		if _, dup := seen[site]; dup {
			return nil, fmt.Errorf("%w: medida duplicada para a região %s", errs.ErrInvalidInput, site)
		}
		seen[site] = struct{}{}
		id := item.ID
		if id == uuid.Nil {
			id = uuid.New()
		}
		out = append(out, BodyMeasurement{
			ID:           id,
			AssessmentID: assessmentID,
			Site:         site,
			ValueCm:      math.Round(item.ValueCm*100) / 100,
		})
	}
	return out, nil
}

func HasAnyAssessmentData(weightKg, heightCm, bodyFatPct, leanMassKg *float64, measurements []BodyMeasurement) bool {
	return weightKg != nil || heightCm != nil || bodyFatPct != nil || leanMassKg != nil || len(measurements) > 0
}

func BuildExercisePRs(rows []SetPerformanceRow, maxExercises int) []ExercisePRRecord {
	if len(rows) == 0 {
		return []ExercisePRRecord{}
	}

	type dayAgg struct {
		maxLoad     float64
		totalVolume float64
	}
	type exAgg struct {
		name          string
		maxLoad       float64
		repsAtMaxLoad int
		maxSetVol     float64
		achievedAt    time.Time
		byDay         map[string]*dayAgg
		daysOrder     []string
	}

	grouped := make(map[string]*exAgg)
	for _, r := range rows {
		name := strings.TrimSpace(r.ExerciseName)
		if name == "" || (r.LoadKg <= 0 && r.RepsDone <= 0) {
			continue
		}
		key := strings.ToLower(name)
		agg, ok := grouped[key]
		if !ok {
			agg = &exAgg{
				name:  name,
				byDay: make(map[string]*dayAgg),
			}
			grouped[key] = agg
		}

		setVol := r.LoadKg * float64(r.RepsDone)
		if r.LoadKg > agg.maxLoad || (r.LoadKg == agg.maxLoad && r.RepsDone > agg.repsAtMaxLoad) {
			agg.maxLoad = r.LoadKg
			agg.repsAtMaxLoad = r.RepsDone
			agg.achievedAt = r.FinishedAt
		}
		if setVol > agg.maxSetVol {
			agg.maxSetVol = setVol
		}

		dayKey := r.FinishedAt.UTC().Format("2006-01-02")
		dAgg, ok := agg.byDay[dayKey]
		if !ok {
			dAgg = &dayAgg{}
			agg.byDay[dayKey] = dAgg
			agg.daysOrder = append(agg.daysOrder, dayKey)
		}
		if r.LoadKg > dAgg.maxLoad {
			dAgg.maxLoad = r.LoadKg
		}
		dAgg.totalVolume += setVol
	}

	out := make([]ExercisePRRecord, 0, len(grouped))
	for _, agg := range grouped {
		sort.Strings(agg.daysOrder)
		trend := make([]ExerciseTrendPoint, 0, len(agg.daysOrder))
		for _, dayKey := range agg.daysOrder {
			dAgg := agg.byDay[dayKey]
			trend = append(trend, ExerciseTrendPoint{
				Date:          dayKey,
				MaxLoadKg:     math.Round(dAgg.maxLoad*100) / 100,
				TotalVolumeKg: math.Round(dAgg.totalVolume*100) / 100,
			})
		}
		out = append(out, ExercisePRRecord{
			ExerciseName:   agg.name,
			MaxLoadKg:      math.Round(agg.maxLoad*100) / 100,
			RepsAtMaxLoad:  agg.repsAtMaxLoad,
			MaxSetVolumeKg: math.Round(agg.maxSetVol*100) / 100,
			AchievedAt:     agg.achievedAt,
			Trend:          trend,
		})
	}

	sort.Slice(out, func(i, j int) bool {
		if out[i].MaxLoadKg != out[j].MaxLoadKg {
			return out[i].MaxLoadKg > out[j].MaxLoadKg
		}
		return out[i].ExerciseName < out[j].ExerciseName
	})

	if maxExercises > 0 && len(out) > maxExercises {
		out = out[:maxExercises]
	}
	return out
}
