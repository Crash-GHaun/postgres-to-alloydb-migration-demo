package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"log"
	"math/rand"
	"net/http"
	"os"
	"time"

	_ "github.com/lib/pq"
)

type appConfig struct {
	DBName                 string
	DBUser                 string
	DBPass                 string
	InstanceConnectionName string
}

func mustGetenv(key string) string {
	v := os.Getenv(key)
	if v == "" {
		log.Fatalf("missing required env var: %s", key)
	}
	return v
}

func dsn(cfg appConfig) string {
	// PostgreSQL over Cloud SQL Unix socket in Cloud Run.
	return fmt.Sprintf(
		"host=/cloudsql/%s user=%s password=%s dbname=%s sslmode=disable",
		cfg.InstanceConnectionName, cfg.DBUser, cfg.DBPass, cfg.DBName,
	)
}

func ensureSchema(ctx context.Context, db *sql.DB) error {
	// Minimal schema creation if absent (idempotent)
	schema := []string{
		`CREATE TABLE IF NOT EXISTS products (
			id BIGINT PRIMARY KEY,
			name VARCHAR(255) NOT NULL,
			category VARCHAR(100) NOT NULL,
			price_cents BIGINT NOT NULL,
			created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
		)`,
		`CREATE TABLE IF NOT EXISTS inventory (
			product_id BIGINT PRIMARY KEY,
			stock INT NOT NULL DEFAULT 0,
			updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
			FOREIGN KEY (product_id) REFERENCES products(id)
		)`,
		`CREATE TABLE IF NOT EXISTS inventory_movements (
			id BIGSERIAL PRIMARY KEY,
			product_id BIGINT NOT NULL,
			delta INT NOT NULL,
			reason VARCHAR(64) NOT NULL,
			moved_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
			FOREIGN KEY (product_id) REFERENCES products(id)
		)`,
		`CREATE INDEX IF NOT EXISTS idx_products_category ON products(category)`,
		`CREATE INDEX IF NOT EXISTS idx_inventory_movements_product_id ON inventory_movements(product_id)`,
	}
	for _, stmt := range schema {
		if _, err := db.ExecContext(ctx, stmt); err != nil {
			return fmt.Errorf("schema exec failed: %w", err)
		}
	}
	return nil
}

func mutateHandler(db *sql.DB) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ctx := r.Context()
		// pick random product id range; adapt after import
		const maxProductID = 1000000
		productID := rand.Int63n(maxProductID-1) + 1
		delta := (rand.Intn(9) + 1) * []int{-1, 1}[rand.Intn(2)]
		reasons := []string{"sale", "restock", "shrink", "return", "cycle_count"}
		reason := reasons[rand.Intn(len(reasons))]

		tx, err := db.BeginTx(ctx, &sql.TxOptions{})
		if err != nil {
			http.Error(w, "begin tx error", http.StatusInternalServerError)
			return
		}
		defer tx.Rollback()

		// upsert inventory row
		if _, err := tx.ExecContext(ctx, `
			INSERT INTO inventory (product_id, stock)
			VALUES ($1, GREATEST(0, $2))
			ON CONFLICT (product_id)
			DO UPDATE SET stock = GREATEST(0, inventory.stock + EXCLUDED.stock), updated_at = CURRENT_TIMESTAMP`,
			productID, delta); err != nil {
			http.Error(w, "inventory upsert failed", http.StatusInternalServerError)
			return
		}

		if _, err := tx.ExecContext(ctx, `
			INSERT INTO inventory_movements (product_id, delta, reason)
			VALUES ($1, $2, $3)`, productID, delta, reason); err != nil {
			http.Error(w, "movement insert failed", http.StatusInternalServerError)
			return
		}

		if err := tx.Commit(); err != nil {
			http.Error(w, "commit failed", http.StatusInternalServerError)
			return
		}

		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{
			"product_id": productID,
			"delta":      delta,
			"reason":     reason,
			"ok":         true,
		})
	}
}

func healthHandler(w http.ResponseWriter, r *http.Request) {
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write([]byte("ok"))
}

func main() {
	rand.Seed(time.Now().UnixNano())
	cfg := appConfig{
		DBName:                 mustGetenv("DB_NAME"),
		DBUser:                 mustGetenv("DB_USER"),
		DBPass:                 mustGetenv("DB_PASS"),
		InstanceConnectionName: mustGetenv("INSTANCE_CONNECTION_NAME"),
	}

	db, err := sql.Open("postgres", dsn(cfg))
	if err != nil {
		log.Fatalf("db open error: %v", err)
	}
	defer db.Close()
	db.SetConnMaxLifetime(10 * time.Minute)
	db.SetMaxOpenConns(10)
	db.SetMaxIdleConns(5)

	// Cloud Run can start before the Cloud SQL socket is fully ready; retry briefly.
	startupDeadline := time.Now().Add(90 * time.Second)
	for {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		pingErr := db.PingContext(ctx)
		if pingErr == nil {
			pingErr = ensureSchema(ctx, db)
		}
		cancel()
		if pingErr == nil {
			break
		}
		if time.Now().After(startupDeadline) {
			log.Fatalf("database startup check failed after retries: %v", pingErr)
		}
		log.Printf("database not ready yet, retrying: %v", pingErr)
		time.Sleep(3 * time.Second)
	}

	mux := http.NewServeMux()
	mux.HandleFunc("/healthz", healthHandler)
	mux.HandleFunc("/mutate", mutateHandler(db))

	addr := ":8080"
	log.Printf("listening on %s", addr)
	if err := http.ListenAndServe(addr, mux); err != nil {
		log.Fatalf("server error: %v", err)
	}
}

