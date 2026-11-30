package assessment

import (
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestValidateAndCalculateOptionalMetrics(t *testing.T) {
	w := 78.5
	h := 175.0
	bf := 15.2
	lm := 66.5

	require.NoError(t, ValidateOptionalMetrics(&w, &h, &bf, &lm))
	bmi := CalculateOptionalBMI(&w, &h)
	require.NotNil(t, bmi)
	assert.InDelta(t, 25.63, *bmi, 0.01)

	assert.Nil(t, CalculateOptionalBMI(&w, nil))
	assert.Nil(t, CalculateOptionalBMI(nil, &h))

	badFat := 110.0
	assert.Error(t, ValidateOptionalMetrics(nil, nil, &badFat, nil))
	badWeight := -5.0
	assert.Error(t, ValidateOptionalMetrics(&badWeight, nil, nil, nil))
}

func TestNormalizeMeasurementsAndPartialCheck(t *testing.T) {
	aid := uuid.New()
	items, err := NormalizeMeasurements(aid, []BodyMeasurement{
		{Site: " WAIST ", ValueCm: 82.456},
		{Site: "chest", ValueCm: 101},
	})
	require.NoError(t, err)
	require.Len(t, items, 2)
	assert.Equal(t, "waist", items[0].Site)
	assert.InDelta(t, 82.46, items[0].ValueCm, 0.001)
	assert.True(t, HasAnyAssessmentData(nil, nil, nil, nil, items))
	assert.False(t, HasAnyAssessmentData(nil, nil, nil, nil, nil))

	_, err = NormalizeMeasurements(aid, []BodyMeasurement{
		{Site: "waist", ValueCm: 80},
		{Site: "WAIST", ValueCm: 81},
	})
	assert.Error(t, err)

	_, err = NormalizeMeasurements(aid, []BodyMeasurement{
		{Site: "invalid_site", ValueCm: 50},
	})
	assert.Error(t, err)
}

func TestBuildExercisePRs(t *testing.T) {
	now := time.Date(2026, 11, 20, 12, 0, 0, 0, time.UTC)
	prs := BuildExercisePRs([]SetPerformanceRow{
		{ExerciseName: "Supino Reto", LoadKg: 60, RepsDone: 10, FinishedAt: now.AddDate(0, 0, -7)},
		{ExerciseName: "Supino Reto", LoadKg: 80, RepsDone: 6, FinishedAt: now},
		{ExerciseName: "Agachamento Livre", LoadKg: 100, RepsDone: 5, FinishedAt: now},
	}, 5)

	require.Len(t, prs, 2)
	assert.Equal(t, "Agachamento Livre", prs[0].ExerciseName)
	assert.InDelta(t, 100.0, prs[0].MaxLoadKg, 0.01)
	assert.Equal(t, "Supino Reto", prs[1].ExerciseName)
	assert.InDelta(t, 80.0, prs[1].MaxLoadKg, 0.01)
	assert.InDelta(t, 600.0, prs[1].MaxSetVolumeKg, 0.01)
	assert.Len(t, prs[1].Trend, 2)
}
