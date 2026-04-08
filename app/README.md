## Application Guide

This folder contains the Go service deployed to Cloud Run.

### What it does
- Exposes:
  - `/healthz` for health checks
  - `/mutate` for random inventory adjustments
- Connects to Cloud SQL over the Cloud SQL Unix socket at `/cloudsql/...`
- Performs random add/remove stock operations and writes movement history
- Ensures schema exists at startup

### Why this service exists in the demo
- DMS demos are strongest with both:
  - large initial dataset
  - ongoing change stream (CDC)
- This app creates deterministic ongoing write traffic so migration dashboards show live replication behavior.

### Runtime expectations
- Required env vars:
  - `DB_NAME`
  - `DB_USER`
  - `DB_PASS`
  - `INSTANCE_CONNECTION_NAME`
- Startup includes DB retry logic to handle Cloud SQL socket readiness races on Cloud Run revisions.

### Local build and image
- Dockerfile builds `cmd/mutator/main.go` and runs a distroless container.
- Build/push via root Makefile:
  - `make build`
  - `make push`

### Operational notes
- Service is intended to remain private and invoked by Cloud Scheduler with OIDC.
- If you see DB startup errors, verify:
  - Cloud SQL IAM role on run service account
  - VPC connector for private IP path
  - Correct DB credentials and connection name

