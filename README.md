## GCP Retail Inventory Demo (Cloud SQL PostgreSQL + Cloud Run + Scheduler)

This project provisions a PostgreSQL-backed retail inventory system on Google Cloud and a Go service that randomly mutates inventory. It’s designed for a live demo showcasing Google’s Database Migration Service (DMS) with a large dataset (~1M rows) and ongoing change events.

### Components
- **Infrastructure as Code (Terraform):**
  - Cloud SQL for PostgreSQL instance, database, and user
  - Cloud Run service (Go) for random inventory mutations
  - Cloud Scheduler job to invoke the service every minute via OIDC
  - GCS bucket for seed/import files (CSV/SQL)
  - Service Accounts and IAM bindings
- **Go Service:**
  - HTTP endpoint `/mutate` that performs random inventory adjustments (add/remove stock)
  - Connects to Cloud SQL using the Cloud SQL connector (Unix socket)
- **Data Generation:**
  - Tool to generate ~1M rows of mock retail inventory data (products, stock) as CSV
  - SQL schema to create tables and indexes prior to import

### Quick Start (High-Level)
1) Prereqs: `gcloud`, `terraform >= 1.5`, `Go >= 1.21`, `make`.
2) Set your project and auth:
   - `gcloud config set project <YOUR_PROJECT_ID>`
   - `gcloud auth application-default login`
3) Generate data (~1M rows) locally:
   - `make generate-data` (writes to `data/out/inventory.csv.gz`)
4) Terraform apply (creates SQL, Run, Scheduler, bucket):
   - `make tf-apply`
5) Upload schema and CSV to GCS (for import):
   - `make upload-seed`
6) Run import into Cloud SQL PostgreSQL:
   - `make seed-sql` and `make import-csv`
7) Trigger mutations (Cloud Scheduler runs every minute, PST, automatically).

### Step-by-step
1) Build and push the image:
   - Set project: `gcloud config set project <YOUR_PROJECT_ID>`
   - Enable and configure Artifact Registry:
     - `make ar-enable`
     - `make ar-create-repo` (creates docker repo `retail` in `RUN_REGION`)
     - `make ar-login`
   - Build and push to Artifact Registry:
     - `make build && make push`
2) Initialize and apply Terraform:
   - `make tf-init`
   - Optionally set password and other vars: `cd infra/terraform && terraform apply -var db_user_password=<STRONG_PASSWORD> -var project_id=<YOUR_PROJECT_ID> -auto-approve`
   - Or simply: `make tf-apply` (uses defaults and Artifact Registry image)
   - If PSA was already created in Console, keep default `ENABLE_PRIVATE_SERVICE_ACCESS=false`.
   - If you want Terraform to create PSA on a fresh VPC, run with `ENABLE_PRIVATE_SERVICE_ACCESS=true`.
   - Private-source defaults (recommended for DMS): `SQL_USE_PRIVATE_IP=true`, `SQL_ENABLE_PUBLIC_IP=false`, `DMS_SOURCE_USE_PRIVATE_IP=true`.
3) Generate seed data (~1M rows, gzip compressed):
   - `make generate-data`
4) Upload seed files to GCS:
   - `make upload-seed`
5) Import schema and CSVs into Cloud SQL:
   - `make seed-sql`
   - `make import-csv`
   - `make dms-prereqs` (enables `pglogical` + replication role for DMS)
6) Confirm Cloud Run is reachable:
   - `terraform -chdir=infra/terraform output cloud_run_url`
   - Open `<cloud_run_url>/healthz` and `<cloud_run_url>/mutate`
7) Cloud Scheduler runs every minute in `America/Los_Angeles` (PST/PDT), invoking `/mutate` automatically with OIDC.

### Tear Down / Bring Back
- Tear down all Terraform-managed resources:
  - `DB_PASS='<your-db-pass>' make tf-destroy`
- If destroy fails on PostgreSQL role ownership (`role ... cannot be dropped because some objects depend on it`):
  - `DB_PASS='<your-db-pass>' make tf-destroy-force`
- Bring back in the morning:
  - `DB_PASS='<your-db-pass>' make tf-apply`

### DMS Demo Flow
- Source: The provisioned Cloud SQL for PostgreSQL instance with large dataset and ongoing `inventory_movements`.
- Destination: AlloyDB for PostgreSQL (recommended for this demo), or another PostgreSQL target.
- Terraform now also creates a **DMS source connection profile** automatically (can be disabled with `enable_dms_source_connection_profile=false`).
- Optional: create a small non-HA AlloyDB destination ahead of demo with `ENABLE_ALLOYDB=true`.
- Private Service Access is toggleable:
  - `ENABLE_PRIVATE_SERVICE_ACCESS=false` when already created manually.
  - `ENABLE_PRIVATE_SERVICE_ACCESS=true` on fresh VPCs.
- Source connectivity recommendation:
  - Use private IP source with DMS private networking (VPC peering path) to avoid public IP allowlists.
- Steps (high-level):
  1. In the GCP Console, go to Database Migration Service.
  2. Use the pre-created source profile from Terraform output (`dms_source_connection_profile_name`), or create one manually if disabled.
  3. Create a migration job:
     - Choose continuous (CDC) to capture ongoing `/mutate` writes.
     - Initial dump: include `products` and `inventory` tables.
     - CDC tables: include `inventory` and `inventory_movements`.
  4. Start the migration and monitor throughput/lag.

### DMS PostgreSQL Prerequisites
- Terraform sets source flags for logical replication (`cloudsql.logical_decoding=on`, replication slots/senders).
- Run `make dms-prereqs` after `make upload-seed` to:
  - grant `REPLICATION` to `retail_user`
  - install `pglogical` on `postgres` and `retail`

### Project Guide (Detailed)
For a deeper breakdown of requirements, why each step exists, and troubleshooting per area:

- Infrastructure and networking: `infra/README.md`
- Go service runtime and behavior: `app/README.md`
- Data generation, imports, and DMS SQL prereqs: `data/README.md`


