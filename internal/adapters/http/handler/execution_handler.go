package handler

import (
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"

	"github.com/SCAPUTO88/fit-brother/internal/adapters/http/middleware"
	appexec "github.com/SCAPUTO88/fit-brother/internal/application/execution"
)

type ExecutionHandler struct {
	uc *appexec.UseCase
}

func NewExecutionHandler(uc *appexec.UseCase) *ExecutionHandler {
	return &ExecutionHandler{uc: uc}
}

func (h *ExecutionHandler) RegisterRoutes(router *gin.RouterGroup, auther gin.HandlerFunc) {
	studentGroup := router.Group("/student")
	if auther != nil {
		studentGroup.Use(auther)
	}
	studentGroup.GET("/today", h.GetTodayDashboard)
	studentGroup.POST("/executions", h.RecordExecution)
	studentGroup.GET("/executions", h.ListExecutions)
	studentGroup.GET("/executions/:id", h.GetExecution)
	studentGroup.POST("/executions/:id/feedback", h.SubmitFeedback)
}

func (h *ExecutionHandler) GetTodayDashboard(c *gin.Context) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}

	out, err := h.uc.GetTodayDashboard(c.Request.Context(), claims.UserID, claims.Role)
	if err != nil {
		respondDomainError(c, err, "falha ao carregar painel diário do aluno")
		return
	}
	c.JSON(http.StatusOK, out)
}

func (h *ExecutionHandler) RecordExecution(c *gin.Context) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}

	var input appexec.RecordExecutionInput
	if err := c.ShouldBindJSON(&input); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "dados de execução inválidos"})
		return
	}
	input.ClientIP = getClientIP(c)

	out, err := h.uc.RecordExecution(c.Request.Context(), claims.UserID, claims.Role, input)
	if err != nil {
		respondDomainError(c, err, "falha ao registrar execução do treino")
		return
	}

	status := http.StatusCreated
	if out.IdempotentReplay {
		status = http.StatusOK
	}
	c.JSON(status, out)
}

func (h *ExecutionHandler) ListExecutions(c *gin.Context) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}

	limit := 30
	if rawLimit := c.Query("limit"); rawLimit != "" {
		if parsed, err := strconv.Atoi(rawLimit); err == nil {
			limit = parsed
		}
	}

	out, err := h.uc.ListExecutions(
		c.Request.Context(),
		claims.UserID,
		claims.Role,
		c.Query("student_id"),
		limit,
	)
	if err != nil {
		respondDomainError(c, err, "falha ao listar execuções de treino")
		return
	}
	c.JSON(http.StatusOK, out)
}

func (h *ExecutionHandler) GetExecution(c *gin.Context) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}

	execID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "id da execução inválido"})
		return
	}

	out, err := h.uc.GetExecution(c.Request.Context(), claims.UserID, claims.Role, execID)
	if err != nil {
		respondDomainError(c, err, "falha ao carregar detalhes da execução")
		return
	}
	c.JSON(http.StatusOK, out)
}

func (h *ExecutionHandler) SubmitFeedback(c *gin.Context) {
	claims, ok := middleware.GetClaims(c)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "acesso negado"})
		return
	}

	execID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "id da execução inválido"})
		return
	}

	var input appexec.SubmitFeedbackInput
	if err := c.ShouldBindJSON(&input); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "dados de feedback inválidos"})
		return
	}
	input.ClientIP = getClientIP(c)

	out, err := h.uc.SubmitFeedback(c.Request.Context(), claims.UserID, claims.Role, execID, input)
	if err != nil {
		respondDomainError(c, err, "falha ao registrar feedback do treino")
		return
	}
	c.JSON(http.StatusOK, out)
}
