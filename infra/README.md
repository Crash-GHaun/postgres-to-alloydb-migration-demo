## Infrastructure Guide

This folder contains Terraform code for provisioning the full demo environment on GCP.

### What it creates
- Cloud SQL for PostgreSQL (source database)
- Cloud Run service for inventory mutations
- Cloud Scheduler job (OIDC-authenticated) calling Cloud Run every minute
- GCS seed bucket for SQL/CSV imports
- IAM/service accounts required for:
  - Cloud Run invocation by Scheduler
  - Cloud SQL access from Cloud Run
  - Cloud SQL import from GCS
- DMS source connection profile (optional)
- AlloyDB cluster/instance (optional)
- Private Service Access and Serverless VPC connector (toggleable)

### Why each part matters
- **Cloud SQL PostgreSQL:** Source of truth for DMS migration and CDC.
- **Cloud Run mutator:** Generates continuous write activity to demonstrate ongoing replication lag/throughput.
- **Cloud Scheduler:** Ensures steady, automated mutation workload without manual triggering.
- **GCS bucket:** Decouples large seed artifacts from DB creation and allows repeatable imports.
- **IAM bindings:** Required because every managed service call is identity-based.
- **Private networking:** Avoids public allowlisting and mirrors realistic production topologies.

### Important variables and toggles
- `db_user_password` (required): DB password used by Cloud SQL + app + DMS profile.
- `enable_private_service_access`: set `false` if PSA is already created manually.
- `sql_use_private_ip` / `sql_enable_public_ip`: private-first DB networking controls.
- `create_vpc_connector`: controls automatic Serverless VPC Access connector creation.
- `enable_dms_source_connection_profile`: auto-create DMS source profile.
- `enable_alloydb`: pre-provision AlloyDB destination for demos.

### Typical Terraform flow
1. `make tf-init`
2. `DB_PASS='<password>' make tf-apply`
3. Validate outputs:
   - `terraform -chdir=infra/terraform output sql_instance_name`
   - `terraform -chdir=infra/terraform output dms_source_connection_profile_name`
4. Tear down:
   - `DB_PASS='<password>' make tf-destroy`
   - If DB role-ownership blocks destroy: `make tf-destroy-force`

### Redeploy notes
- If you manually created PSA in console already, keep `ENABLE_PRIVATE_SERVICE_ACCESS=false`.
- If APIs were just enabled, first apply may fail; rerun after 1-3 minutes.
- Cloud SQL flag changes (logical decoding / pglogical enablement) can require restart.

