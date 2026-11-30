//go:build ignore

package main

import (
	"fmt"
	"log"
	"os"
	"slices"
	"strings"

	_ "github.com/golang-migrate/migrate/v4/source/file"
	_ "github.com/jackc/pgx/v5/stdlib"

	"github.com/golang-migrate/migrate/v4"
	pgx5 "github.com/golang-migrate/migrate/v4/database/pgx/v5"
	"github.com/jmoiron/sqlx"
)

const wipeConfirmationFlag = "--i-know-this-wipes-data"

func main() {
	cmd := "up"
	if len(os.Args) > 1 {
		cmd = strings.ToLower(strings.TrimSpace(os.Args[1]))
	}

	dbURL := strings.TrimSpace(os.Getenv("DATABASE_URL"))
	if dbURL == "" {
		dbURL = "postgres://fitbrother:secret@localhost:5432/fitbrother_db?sslmode=disable"
	}

	if cmd == "down" {
		validateSafeDown(os.Getenv("APP_ENV"), dbURL, os.Args[2:])
	}

	db, err := sqlx.Open("pgx", dbURL)
	if err != nil {
		log.Fatalf("falha ao conectar ao banco: %v", err)
	}
	defer db.Close()

	driver, err := pgx5.WithInstance(db.DB, &pgx5.Config{})
	if err != nil {
		log.Fatalf("falha ao criar driver de migrate: %v", err)
	}

	m, err := migrate.NewWithDatabaseInstance("file://migrations", "pgx5", driver)
	if err != nil {
		log.Fatalf("falha ao inicializar migrate: %v", err)
	}

	switch cmd {
	case "up":
		if err := m.Up(); err != nil && err != migrate.ErrNoChange {
			log.Fatalf("migrate up falhou: %v", err)
		}
		version, dirty, vErr := m.Version()
		if vErr == migrate.ErrNilVersion {
			fmt.Println("✅ Migrations aplicadas (banco sem versão registrada).")
			return
		}
		if vErr != nil {
			fmt.Println("✅ Migrations aplicadas com sucesso!")
			return
		}
		fmt.Printf("✅ Migrations aplicadas com sucesso! (versão=%d, dirty=%v)\n", version, dirty)
	case "version":
		version, dirty, vErr := m.Version()
		if vErr == migrate.ErrNilVersion {
			fmt.Println("ℹ️ Nenhuma migration aplicada até o momento (nil version).")
			return
		}
		if vErr != nil {
			log.Fatalf("falha ao consultar versão de migrations: %v", vErr)
		}
		fmt.Printf("ℹ️ Versão atual: %d (dirty=%v)\n", version, dirty)
	case "down":
		if err := m.Down(); err != nil && err != migrate.ErrNoChange {
			log.Fatalf("migrate down falhou: %v", err)
		}
		fmt.Println("✅ Rollback completo aplicado em ambiente local de desenvolvimento.")
	default:
		log.Fatalf("argumento inválido: use 'up', 'version' ou 'down --i-know-this-wipes-data'")
	}
}

func validateSafeDown(rawEnv string, dbURL string, extraArgs []string) {
	appEnv := strings.ToLower(strings.TrimSpace(rawEnv))
	if appEnv != "" && appEnv != "development" {
		log.Fatalf("BLOQUEADO: 'migrate down' só é permitido com APP_ENV=development (atual: %q).", appEnv)
	}

	lowerURL := strings.ToLower(dbURL)
	blockedMarkers := []string{"supabase.co", "supabase.com", "rds.amazonaws.com", "render.com", "sslmode=require"}
	for _, marker := range blockedMarkers {
		if strings.Contains(lowerURL, marker) {
			log.Fatalf("BLOQUEADO: 'migrate down' recusado contra URL com marcador remoto/SSL obrigatório (%s).", marker)
		}
	}

	if !slices.Contains(extraArgs, wipeConfirmationFlag) {
		log.Fatalf("BLOQUEADO: 'migrate down' apaga todas as tabelas e dados. Para confirmar em dev local, passe %s.", wipeConfirmationFlag)
	}
}
