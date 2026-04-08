PROJECT_ID ?= $(shell gcloud config get-value project 2>/dev/null)
REGION ?= us-central1
RUN_REGION ?= us-central1
IMAGE_NAME ?= retail-inventory-mutator
# Use Artifact Registry by default: <region>-docker.pkg.dev/<project>/<repo>/<image>:tag
AR_REPO ?= retail
IMAGE_URI ?= $(RUN_REGION)-docker.pkg.dev/$(PROJECT_ID)/$(AR_REPO)/$(IMAGE_NAME):latest
TF_DIR := infra/terraform
DB_PASS ?=
DB_USER ?= retail_user
DB_ADMIN_USER ?= postgres
ENABLE_PRIVATE_SERVICE_ACCESS ?= false
ENABLE_ALLOYDB ?= false
SQL_ENABLE_PUBLIC_IP ?= false
SQL_USE_PRIVATE_IP ?= true
DMS_SOURCE_USE_PRIVATE_IP ?= true

.PHONY: generate-data
generate-data:
	go run ./data/generate_inventory.go

.PHONY: ar-enable
ar-enable:
	gcloud services enable artifactregistry.googleapis.com

.PHONY: ar-create-repo
ar-create-repo:
	gcloud artifacts repositories create $(AR_REPO) \
		--repository-format=docker \
		--location=$(RUN_REGION) \
		--description="Retail demo images" || true

.PHONY: ar-login
ar-login:
	gcloud auth configure-docker $(RUN_REGION)-docker.pkg.dev --quiet

.PHONY: build
build:
	docker build -t $(IMAGE_URI) -f app/Dockerfile .

.PHONY: push
push:
	docker push $(IMAGE_URI)

.PHONY: tf-init
tf-init:
	cd $(TF_DIR) && terraform init

.PHONY: tf-apply
tf-apply:
	cd $(TF_DIR) && terraform apply -auto-approve \
		-var project_id=$(PROJECT_ID) \
		-var region=$(REGION) \
		-var cloud_run_region=$(RUN_REGION) \
		-var cloud_run_image=$(IMAGE_URI) \
		-var gcs_bucket_name=$(PROJECT_ID)-retail-seed \
		-var db_user_password=$(DB_PASS) \
		-var enable_private_service_access=$(ENABLE_PRIVATE_SERVICE_ACCESS) \
		-var enable_alloydb=$(ENABLE_ALLOYDB) \
		-var sql_enable_public_ip=$(SQL_ENABLE_PUBLIC_IP) \
		-var sql_use_private_ip=$(SQL_USE_PRIVATE_IP) \
		-var dms_source_use_private_ip=$(DMS_SOURCE_USE_PRIVATE_IP)

.PHONY: tf-destroy
tf-destroy:
	cd $(TF_DIR) && terraform destroy -auto-approve \
		-var project_id=$(PROJECT_ID) \
		-var region=$(REGION) \
		-var cloud_run_region=$(RUN_REGION) \
		-var cloud_run_image=$(IMAGE_URI) \
		-var gcs_bucket_name=$(PROJECT_ID)-retail-seed \
		-var db_user_password=$(DB_PASS) \
		-var enable_private_service_access=$(ENABLE_PRIVATE_SERVICE_ACCESS) \
		-var enable_alloydb=$(ENABLE_ALLOYDB) \
		-var sql_enable_public_ip=$(SQL_ENABLE_PUBLIC_IP) \
		-var sql_use_private_ip=$(SQL_USE_PRIVATE_IP) \
		-var dms_source_use_private_ip=$(DMS_SOURCE_USE_PRIVATE_IP)

.PHONY: tf-destroy-force
tf-destroy-force:
	# Remove DB user from state so Cloud SQL instance can be destroyed without role ownership conflicts.
	cd $(TF_DIR) && terraform state rm google_sql_user.db_user || true
	cd $(TF_DIR) && terraform destroy -auto-approve \
		-var project_id=$(PROJECT_ID) \
		-var region=$(REGION) \
		-var cloud_run_region=$(RUN_REGION) \
		-var cloud_run_image=$(IMAGE_URI) \
		-var gcs_bucket_name=$(PROJECT_ID)-retail-seed \
		-var db_user_password=$(DB_PASS) \
		-var enable_private_service_access=$(ENABLE_PRIVATE_SERVICE_ACCESS) \
		-var enable_alloydb=$(ENABLE_ALLOYDB) \
		-var sql_enable_public_ip=$(SQL_ENABLE_PUBLIC_IP) \
		-var sql_use_private_ip=$(SQL_USE_PRIVATE_IP) \
		-var dms_source_use_private_ip=$(DMS_SOURCE_USE_PRIVATE_IP)

.PHONY: upload-seed
upload-seed:
	gsutil cp data/schema.sql gs://$(PROJECT_ID)-retail-seed/schema.sql
	gsutil cp data/dms_prereqs_postgres.sql gs://$(PROJECT_ID)-retail-seed/dms_prereqs_postgres.sql
	gsutil cp data/dms_prereqs_retail.sql gs://$(PROJECT_ID)-retail-seed/dms_prereqs_retail.sql
	gsutil cp data/out/products.csv.gz gs://$(PROJECT_ID)-retail-seed/products.csv.gz
	gsutil cp data/out/inventory.csv.gz gs://$(PROJECT_ID)-retail-seed/inventory.csv.gz

.PHONY: seed-sql
seed-sql:
	gcloud --quiet sql import sql $$(terraform -chdir=$(TF_DIR) output -raw sql_instance_name) \
		gs://$(PROJECT_ID)-retail-seed/schema.sql --database=retail --user=$(DB_USER)

.PHONY: import-csv
import-csv:
	# Products
	gcloud --quiet sql import csv $$(terraform -chdir=$(TF_DIR) output -raw sql_instance_name) \
		gs://$(PROJECT_ID)-retail-seed/products.csv.gz --database=retail \
		--table=products --columns=id,name,category,price_cents --user=$(DB_USER) --quiet
	# Inventory
	gcloud --quiet sql import csv $$(terraform -chdir=$(TF_DIR) output -raw sql_instance_name) \
		gs://$(PROJECT_ID)-retail-seed/inventory.csv.gz --database=retail \
		--table=inventory --columns=product_id,stock --user=$(DB_USER) --quiet

.PHONY: dms-prereqs
dms-prereqs:
	# Grant replication role + enable pglogical in postgres database.
	gcloud --quiet sql import sql $$(terraform -chdir=$(TF_DIR) output -raw sql_instance_name) \
		gs://$(PROJECT_ID)-retail-seed/dms_prereqs_postgres.sql --database=postgres --user=$(DB_ADMIN_USER)
	# Enable pglogical in retail database.
	gcloud --quiet sql import sql $$(terraform -chdir=$(TF_DIR) output -raw sql_instance_name) \
		gs://$(PROJECT_ID)-retail-seed/dms_prereqs_retail.sql --database=retail --user=$(DB_ADMIN_USER)

