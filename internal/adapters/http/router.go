package http

import (
	"context"
	"crypto/sha256"
	"errors"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/gin-contrib/cors"
	"github.com/gin-gonic/gin"
	"github.com/jmoiron/sqlx"

	"github.com/SCAPUTO88/fit-brother/internal/adapters/http/handler"
	"github.com/SCAPUTO88/fit-brother/internal/adapters/http/middleware"
	"github.com/SCAPUTO88/fit-brother/internal/adapters/mailer"
	"github.com/SCAPUTO88/fit-brother/internal/adapters/repository/postgres"
	"github.com/SCAPUTO88/fit-brother/internal/adapters/storage"
	appAssess "github.com/SCAPUTO88/fit-brother/internal/application/assessment"
	"github.com/SCAPUTO88/fit-brother/internal/application/auth"
	appCatalog "github.com/SCAPUTO88/fit-brother/internal/application/catalog"
	appexec "github.com/SCAPUTO88/fit-brother/internal/application/execution"
	appInv "github.com/SCAPUTO88/fit-brother/internal/application/invitation"
	appOrg "github.com/SCAPUTO88/fit-brother/internal/application/organization"
	appPrivacy "github.com/SCAPUTO88/fit-brother/internal/application/privacy"
	"github.com/SCAPUTO88/fit-brother/internal/application/student"
	appvideo "github.com/SCAPUTO88/fit-brother/internal/application/video"
	appworkout "github.com/SCAPUTO88/fit-brother/internal/application/workout"
	domainMailer "github.com/SCAPUTO88/fit-brother/internal/domain/mailer"
	domainStorage "github.com/SCAPUTO88/fit-brother/internal/domain/storage"
	domainUser "github.com/SCAPUTO88/fit-brother/internal/domain/user"
	"github.com/SCAPUTO88/fit-brother/internal/infrastructure/config"
	"github.com/SCAPUTO88/fit-brother/internal/infrastructure/crypto"
	"github.com/SCAPUTO88/fit-brother/internal/infrastructure/jwt"
)

// RouterDeps permite substituir adapters externos (ex.: storage e mailer) em testes de integração.
type RouterDeps struct {
	VideoStorage domainStorage.Port
	Mailer       domainMailer.Port
}

func SetupRouter(cfg *config.Config, db *sqlx.DB) (*gin.Engine, error) {
	return SetupRouterWithDeps(cfg, db, RouterDeps{})
}

func SetupRouterWithDeps(cfg *config.Config, db *sqlx.DB, deps RouterDeps) (*gin.Engine, error) {
	if cfg.App.IsSecureCookieEnv() {
		gin.SetMode(gin.ReleaseMode)
	}

	corsCfg, err := newCORSConfig(cfg.CORS.AllowedOrigins)
	if err != nil {
		return nil, fmt.Errorf("falha configurando CORS: %w", err)
	}

	metricsCollector := middleware.NewMetricsCollector()

	router := gin.New()
	router.Use(middleware.RequestID())
	router.Use(gin.Recovery())
	router.Use(middleware.SecurityHeadersWithConfig(cfg.App.IsSecureCookieEnv()))
	router.Use(middleware.RequestLogger())
	router.Use(metricsCollector.Middleware())
	router.Use(cors.New(corsCfg))
	router.Use(middleware.CSRFProtection(corsCfg.AllowOrigins))

	passwordSvc, err := crypto.NewPasswordService(cfg.Crypto.PasswordPepper)
	if err != nil {
		return nil, fmt.Errorf("falha configurando auth crypto: %w", err)
	}

	jwtSvc, err := newJWTService(cfg.JWT)
	if err != nil {
		return nil, fmt.Errorf("falha configurando jwt service: %w", err)
	}

	aesEncryptor, err := crypto.NewAESEncryptor(cfg.Crypto.AESKey)
	if err != nil {
		return nil, fmt.Errorf("falha configurando AES: %w", err)
	}

	hashGen, err := crypto.NewHash(cfg.Crypto.CPFHMACSecret)
	if err != nil {
		return nil, fmt.Errorf("falha configurando hash gen: %w", err)
	}

	txManager := postgres.NewTxManager(db)
	userRepo := postgres.NewUserRepository(db)
	studentRepo := postgres.NewStudentRepository(db)
	workoutRepo := postgres.NewWorkoutRepository(db)
	builderRepo := postgres.NewWorkoutBuilderRepository(db)
	videoRepo := postgres.NewVideoRepository(db)
	orgRepo := postgres.NewOrganizationRepository(db)
	invRepo := postgres.NewInvitationRepository(db)
	privacyRepo := postgres.NewPrivacyRepository(db)
	catalogRepo := postgres.NewCatalogRepository(db)
	execRepo := postgres.NewExecutionRepository(db)
	assessRepo := postgres.NewAssessmentRepository(db)

	videoStorage, localStore, err := resolveVideoStorage(cfg, deps)
	if err != nil {
		return nil, fmt.Errorf("falha configurando storage: %w", err)
	}

	mailAdapter, err := resolveMailer(cfg, deps)
	if err != nil {
		return nil, fmt.Errorf("falha configurando mailer: %w", err)
	}

	signedURLTTL := cfg.Storage.SignedURLTTL
	if signedURLTTL <= 0 {
		signedURLTTL = cfg.R2.SignedURLTTL
	}
	if signedURLTTL <= 0 {
		signedURLTTL = 5 * time.Minute
	}

	loginUC := auth.NewLoginUseCase(userRepo, passwordSvc, jwtSvc, cfg.JWT.AccessTokenTTL, cfg.JWT.RefreshTokenTTL).
		WithMFA(userRepo, aesEncryptor, privacyRepo)
	refreshUC := auth.NewRefreshUseCase(userRepo, txManager, jwtSvc, cfg.JWT.AccessTokenTTL, cfg.JWT.RefreshTokenTTL)
	logoutUC := auth.NewLogoutUseCase(userRepo)
	resetUC := auth.NewPasswordResetUseCase(userRepo, userRepo, privacyRepo, txManager, passwordSvc, mailAdapter)
	mfaUC := auth.NewMFAUseCase(userRepo, userRepo, privacyRepo, passwordSvc, aesEncryptor)

	createStudentUC := student.NewCreateStudentUseCase(userRepo, studentRepo, txManager, passwordSvc, aesEncryptor, hashGen).
		WithOrganizationRepo(orgRepo)
	getStudentUC := student.NewGetStudentUseCase(userRepo, studentRepo, aesEncryptor).
		WithOrganizationRepo(orgRepo)
	listStudentsUC := student.NewListStudentsUseCase(studentRepo)
	anonymizeStudentUC := student.NewAnonymizeStudentUseCase(userRepo, studentRepo, txManager).
		WithMultiTenantAndPrivacy(orgRepo, privacyRepo)

	createPlanUC := appworkout.NewCreatePlanUseCase(workoutRepo, studentRepo).
		WithOrganizationRepo(orgRepo)
	createSessionUC := appworkout.NewCreateSessionUseCase(workoutRepo)
	createExerciseUC := appworkout.NewCreateExerciseUseCase(workoutRepo)
	listPlansUC := appworkout.NewListPlansUseCase(workoutRepo, studentRepo)
	getPlanDetailsUC := appworkout.NewGetPlanDetailsUseCase(workoutRepo, studentRepo).
		WithOrganizationRepo(orgRepo).
		WithVideoChecker(videoRepo)
	builderUC := appworkout.NewBuilderUseCase(builderRepo, orgRepo, studentRepo, userRepo, catalogRepo, privacyRepo, txManager)

	requestUploadURLUC := appvideo.NewRequestUploadURLUseCase(videoRepo, workoutRepo, videoStorage, signedURLTTL)
	confirmUploadUC := appvideo.NewConfirmUploadUseCase(videoRepo, workoutRepo, videoStorage)
	getSignedURLUC := appvideo.NewGetSignedURLUseCase(videoRepo, workoutRepo, studentRepo, videoStorage, signedURLTTL)

	orgUC := appOrg.NewUseCase(orgRepo, userRepo, privacyRepo, txManager)
	invUC := appInv.NewUseCase(
		invRepo, orgRepo, userRepo, studentRepo, privacyRepo,
		txManager, passwordSvc, jwtSvc, mailAdapter,
		cfg.JWT.AccessTokenTTL, cfg.JWT.RefreshTokenTTL,
	)
	privacyUC := appPrivacy.NewUseCase(privacyRepo, userRepo, userRepo, studentRepo, orgRepo, workoutRepo, txManager)
	catalogUC := appCatalog.NewUseCase(catalogRepo, orgRepo, userRepo, privacyRepo, videoStorage, signedURLTTL)
	execUC := appexec.NewUseCase(execRepo, builderRepo, studentRepo, orgRepo, privacyRepo, txManager)
	assessUC := appAssess.NewUseCase(assessRepo, studentRepo, orgRepo, privacyRepo, txManager, aesEncryptor)

	secureCookies := cfg.App.IsSecureCookieEnv()
	authHandler := handler.NewAuthHandler(loginUC, refreshUC, logoutUC, secureCookies, cfg.JWT.RefreshTokenTTL).
		WithPhase3(resetUC, mfaUC)
	studentHandler := handler.NewStudentHandler(createStudentUC, getStudentUC, listStudentsUC, anonymizeStudentUC)
	workoutHandler := handler.NewWorkoutHandler(createPlanUC, createSessionUC, createExerciseUC, listPlansUC, getPlanDetailsUC)
	builderHandler := handler.NewWorkoutBuilderHandler(builderUC)
	videoHandler := handler.NewVideoHandler(requestUploadURLUC, confirmUploadUC, getSignedURLUC)
	orgHandler := handler.NewOrganizationHandler(orgUC)
	invHandler := handler.NewInvitationHandler(invUC, secureCookies, cfg.JWT.RefreshTokenTTL)
	privacyHandler := handler.NewPrivacyHandler(privacyUC, secureCookies)
	catalogHandler := handler.NewCatalogHandler(catalogUC)
	execHandler := handler.NewExecutionHandler(execUC)
	assessHandler := handler.NewAssessmentHandler(assessUC)

	authLimiter := middleware.NewRateLimiter(cfg.RateLimit.AuthMaxRequests, cfg.RateLimit.AuthWindow, 5*time.Minute)
	authMiddleware := middleware.RequireAuth(jwtSvc, userRepo)
	authRateMiddleware := authLimiter.Middleware("auth")

	v1 := router.Group("/v1")
	{
		v1.GET("/health/live", func(c *gin.Context) {
			c.JSON(http.StatusOK, gin.H{
				"status": "ok",
			})
		})

		v1.GET("/health", func(c *gin.Context) {
			if !checkDatabaseReadiness(c.Request.Context(), db) {
				c.JSON(http.StatusServiceUnavailable, gin.H{
					"status":   "degraded",
					"database": "down",
					"env":      cfg.App.Env,
				})
				return
			}
			c.JSON(http.StatusOK, gin.H{
				"status":   "ok",
				"database": "up",
				"version":  "1.0",
				"env":      cfg.App.Env,
			})
		})

		v1.GET("/admin/metrics", authMiddleware, middleware.RequireRole(domainUser.RoleTrainer), func(c *gin.Context) {
			dbStatus := "down"
			if checkDatabaseReadiness(c.Request.Context(), db) {
				dbStatus = "up"
			}
			c.JSON(http.StatusOK, metricsCollector.Snapshot(cfg.App.Env, dbStatus))
		})

		authHandler.RegisterRoutes(v1, authRateMiddleware)
		authHandler.RegisterProtectedRoutes(v1, authMiddleware)
		studentHandler.RegisterRoutes(v1, authMiddleware)
		workoutHandler.RegisterRoutes(v1, authMiddleware)
		builderHandler.RegisterRoutes(v1, authMiddleware)
		videoHandler.RegisterRoutes(v1, authMiddleware)
		orgHandler.RegisterRoutes(v1, authMiddleware)
		invHandler.RegisterRoutes(v1, authRateMiddleware, authMiddleware)
		privacyHandler.RegisterRoutes(v1, authMiddleware)
		catalogHandler.RegisterRoutes(v1, authMiddleware)
		execHandler.RegisterRoutes(v1, authMiddleware)
		assessHandler.RegisterRoutes(v1, authMiddleware)

		if localStore != nil {
			localStorageHandler := handler.NewLocalStorageHandler(localStore)
			localStorageHandler.RegisterRoutes(v1)
		}
	}

	return router, nil
}

func resolveMailer(cfg *config.Config, deps RouterDeps) (domainMailer.Port, error) {
	if deps.Mailer != nil {
		return deps.Mailer, nil
	}
	if cfg.SMTP.Enabled() {
		return mailer.NewSMTPMailer(cfg.SMTP, cfg.App.FrontendURL)
	}
	return mailer.NewNoopMailer(), nil
}

func resolveVideoStorage(cfg *config.Config, deps RouterDeps) (domainStorage.Port, *storage.LocalStorage, error) {
	if deps.VideoStorage != nil {
		if ls, ok := deps.VideoStorage.(*storage.LocalStorage); ok {
			return deps.VideoStorage, ls, nil
		}
		return deps.VideoStorage, nil, nil
	}

	driver := strings.ToLower(strings.TrimSpace(cfg.Storage.Driver))
	if driver == "" {
		if cfg.R2.HasCredentials() {
			driver = config.StorageDriverR2
		} else if cfg.App.IsSecureCookieEnv() {
			driver = config.StorageDriverDisabled
		} else {
			driver = config.StorageDriverLocal
		}
	}

	switch driver {
	case config.StorageDriverDisabled:
		return storage.NewDisabledStorage(), nil, nil
	case config.StorageDriverR2:
		r2Storage, err := storage.NewR2Storage(&cfg.R2)
		if err != nil {
			return nil, nil, err
		}
		return r2Storage, nil, nil
	case config.StorageDriverLocal:
		localDir := cfg.Storage.LocalDir
		if strings.TrimSpace(localDir) == "" {
			localDir = "./tmp/storage"
		}
		baseURL := cfg.App.BaseURL
		if strings.TrimSpace(baseURL) == "" {
			baseURL = "http://localhost:8080"
		}
		signingSecret := deriveLocalSigningSecret(cfg)
		localStore, err := storage.NewLocalStorage(localDir, baseURL, signingSecret)
		if err != nil {
			return nil, nil, err
		}
		return localStore, localStore, nil
	default:
		return nil, nil, fmt.Errorf("driver de storage desconhecido: %q", driver)
	}
}

func deriveLocalSigningSecret(cfg *config.Config) []byte {
	if strings.TrimSpace(cfg.Storage.SigningSecret) != "" {
		return []byte(cfg.Storage.SigningSecret)
	}
	sum := sha256.Sum256([]byte("fit-brother-local-storage:" + cfg.Crypto.AESKey))
	return sum[:]
}

func newJWTService(cfg config.JWTConfig) (*jwt.Service, error) {
	if cfg.PrivateKeyPEM != "" || cfg.PublicKeyPEM != "" {
		if cfg.PrivateKeyPEM == "" || cfg.PublicKeyPEM == "" {
			return nil, fmt.Errorf("JWT_PRIVATE_KEY_PEM e JWT_PUBLIC_KEY_PEM devem ser definidos juntos")
		}
		return jwt.NewServiceFromPEM(cfg.PrivateKeyPEM, cfg.PublicKeyPEM, "fit-brother-api")
	}

	return jwt.NewService(cfg.PrivateKeyPath, cfg.PublicKeyPath, "fit-brother-api")
}

func newCORSConfig(allowedOrigins string) (cors.Config, error) {
	origins := make([]string, 0)
	for _, origin := range strings.Split(allowedOrigins, ",") {
		if origin = strings.TrimSpace(origin); origin != "" {
			if origin == "*" {
				return cors.Config{}, errors.New("wildcard '*' em CORS_ALLOWED_ORIGINS é proibido quando AllowCredentials=true")
			}
			origins = append(origins, origin)
		}
	}

	return cors.Config{
		AllowOrigins:     origins,
		AllowMethods:     []string{"GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"},
		AllowHeaders:     []string{"Origin", "Content-Type", "Authorization", middleware.CSRFHeaderName, middleware.SessionModeHeaderName, middleware.RequestIDHeader},
		ExposeHeaders:    []string{"Content-Length", middleware.RequestIDHeader},
		AllowCredentials: true,
		MaxAge:           12 * time.Hour,
	}, nil
}

func checkDatabaseReadiness(ctx context.Context, db *sqlx.DB) bool {
	if db == nil {
		return false
	}
	pingCtx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	return db.PingContext(pingCtx) == nil
}
