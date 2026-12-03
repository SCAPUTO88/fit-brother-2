//go:build ignore

package main

import (
	"fmt"
	"os"

	"github.com/SCAPUTO88/fit-brother/internal/infrastructure/config"
)

func main() {
	cfg, err := config.Load()
	if err != nil {
		fmt.Fprintf(os.Stderr, "❌ Erro ao carregar configuração: %v\n", err)
		os.Exit(1)
	}

	report := cfg.ValidateProductionReadiness()

	if len(report.Warnings) > 0 {
		fmt.Println("⚠️  Avisos de prontidão:")
		for _, w := range report.Warnings {
			fmt.Printf("  - %s\n", w)
		}
	}

	if !report.Ready() {
		fmt.Fprintln(os.Stderr, "❌ Bloqueios de prontidão para produção (NO-GO):")
		for _, b := range report.Blockers {
			fmt.Fprintf(os.Stderr, "  - %s\n", b)
		}
		os.Exit(1)
	}

	fmt.Printf("✅ Configuração aprovada para produção (env=%s, storage=%s, smtp=%t).\n",
		cfg.App.Env, cfg.Storage.Driver, cfg.SMTP.Enabled())
}
