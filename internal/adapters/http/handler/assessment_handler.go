package handler

import (
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"

	"github.com/SCAPUTO88/fit-brother/internal/adapters/http/middleware"
	appAssess "github.com/SCAPUTO88/fit-brother/internal/application/assessment"
)

type AssessmentHandler struct {
	uc *appAssess.UseCase
}

func NewAssessmentHandler(uc *appAssess.UseCase) *AssessmentHandler {
	return &AssessmentHandler{uc: uc}
}

func (h *AssessmentHandler) RegisterRoutes(router *gin.RouterGroup, auther gin.HandlerFunc) {
	protected := router.Group("")
	if auther != nil {
		protected.Use(auther)
	}

	protected.GET("/dashboard/trainer", h.GetTrainerDashboard)

	protected.GET("/evolution/me", h.GetMyEvolution)
	protected.GET("/students/:id/evolution", h.GetStudentEvolution)

	protected.POST("/students/:id/assessments", h.CreateAssessmentForStudent)
	protected.GET("/students/:id/assessments", h.ListAssessmentsForStudent)

	protected.POST("/assessments", h.CreateSelfAssessment)
	protected.GET("/assessments", h.ListAssessments)
	protected.GET("/assessments/:id", h.GetAssessment)
	protected.DELETE("/assessments/:id", h.DeleteAssessment)

	protected.POST("/weight-entries", h.RecordSelfWeight)
	protected.POST("/students/:id/weight-entries", h.RecordStudentWeight)
}

func (h *AssessmentHandler) GetTrainerDashboard(c *gin.Context) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}
	out, err := h.uc.GetTrainerDashboard(c.Request.Context(), claims.UserID, claims.Role)
	if err != nil {
		respondDomainError(c, err, "falha ao carregar painel operacional")
		return
	}
	c.JSON(http.StatusOK, out)
}

func (h *AssessmentHandler) GetMyEvolution(c *gin.Context) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}
	out, err := h.uc.GetStudentEvolution(c.Request.Context(), claims.UserID, claims.Role, "me")
	if err != nil {
		respondDomainError(c, err, "falha ao carregar evolução física")
		return
	}
	c.JSON(http.StatusOK, out)
}

func (h *AssessmentHandler) GetStudentEvolution(c *gin.Context) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}
	out, err := h.uc.GetStudentEvolution(c.Request.Context(), claims.UserID, claims.Role, c.Param("id"))
	if err != nil {
		respondDomainError(c, err, "falha ao carregar evolução do aluno")
		return
	}
	c.JSON(http.StatusOK, out)
}

func (h *AssessmentHandler) CreateSelfAssessment(c *gin.Context) {
	h.createAssessmentWithTarget(c, "me")
}

func (h *AssessmentHandler) CreateAssessmentForStudent(c *gin.Context) {
	h.createAssessmentWithTarget(c, c.Param("id"))
}

func (h *AssessmentHandler) createAssessmentWithTarget(c *gin.Context, targetStudentID string) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}

	var input appAssess.CreateAssessmentInput
	if err := c.ShouldBindJSON(&input); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "dados de avaliação física inválidos"})
		return
	}
	input.ClientIP = getClientIP(c)

	out, err := h.uc.CreateAssessment(c.Request.Context(), claims.UserID, claims.Role, targetStudentID, input)
	if err != nil {
		respondDomainError(c, err, "falha ao registrar avaliação física")
		return
	}
	c.JSON(http.StatusCreated, out)
}

func (h *AssessmentHandler) ListAssessmentsForStudent(c *gin.Context) {
	h.listAssessmentsWithTarget(c, c.Param("id"))
}

func (h *AssessmentHandler) ListAssessments(c *gin.Context) {
	h.listAssessmentsWithTarget(c, c.Query("student_id"))
}

func (h *AssessmentHandler) listAssessmentsWithTarget(c *gin.Context, studentID string) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}
	limit := 50
	if rawLimit := c.Query("limit"); rawLimit != "" {
		if parsed, err := strconv.Atoi(rawLimit); err == nil {
			limit = parsed
		}
	}
	out, err := h.uc.ListAssessments(c.Request.Context(), claims.UserID, claims.Role, studentID, limit)
	if err != nil {
		respondDomainError(c, err, "falha ao listar avaliações físicas")
		return
	}
	c.JSON(http.StatusOK, out)
}

func (h *AssessmentHandler) GetAssessment(c *gin.Context) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}
	id, err := uuid.Parse(c.Param("id"))
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "id da avaliação inválido"})
		return
	}
	out, err := h.uc.GetAssessment(c.Request.Context(), claims.UserID, claims.Role, id)
	if err != nil {
		respondDomainError(c, err, "falha ao consultar avaliação física")
		return
	}
	c.JSON(http.StatusOK, out)
}

func (h *AssessmentHandler) DeleteAssessment(c *gin.Context) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}
	id, err := uuid.Parse(c.Param("id"))
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "id da avaliação inválido"})
		return
	}
	if err := h.uc.DeleteAssessment(c.Request.Context(), claims.UserID, claims.Role, id, getClientIP(c)); err != nil {
		respondDomainError(c, err, "falha ao excluir avaliação física")
		return
	}
	c.Status(http.StatusNoContent)
}

func (h *AssessmentHandler) RecordSelfWeight(c *gin.Context) {
	h.recordWeightWithTarget(c, "me")
}

func (h *AssessmentHandler) RecordStudentWeight(c *gin.Context) {
	h.recordWeightWithTarget(c, c.Param("id"))
}

func (h *AssessmentHandler) recordWeightWithTarget(c *gin.Context, targetStudentID string) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}
	var input appAssess.RecordWeightInput
	if err := c.ShouldBindJSON(&input); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "dados de peso inválidos"})
		return
	}
	input.ClientIP = getClientIP(c)

	out, err := h.uc.RecordWeightEntry(c.Request.Context(), claims.UserID, claims.Role, targetStudentID, input)
	if err != nil {
		respondDomainError(c, err, "falha ao registrar peso")
		return
	}
	c.JSON(http.StatusCreated, out)
}
