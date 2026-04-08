locals {
  scheduler_cron = "*/${var.scheduler_frequency_minutes} * * * *"
  effective_vpc_connector = var.vpc_connector_name != null ? var.vpc_connector_name : (
    var.create_vpc_connector ? google_vpc_access_connector.run_connector[0].id : null
  )
}

# Enable required services
resource "google_project_service" "services" {
  for_each = toset([
    "compute.googleapis.com",
    "sqladmin.googleapis.com",
    "datamigration.googleapis.com",
    "alloydb.googleapis.com",
    "servicenetworking.googleapis.com",
    "vpcaccess.googleapis.com",
    "run.googleapis.com",
    "cloudscheduler.googleapis.com",
    "cloudbuild.googleapis.com",
    "storage.googleapis.com",
    "iam.googleapis.com"
  ])
  service = each.key
  disable_on_destroy = false
}

# GCS bucket for seed files
resource "google_storage_bucket" "seed" {
  name          = var.gcs_bucket_name
  location      = var.region
  force_destroy = true
  uniform_bucket_level_access = true
  depends_on = [google_project_service.services]
}

data "google_project" "current" {}

data "google_compute_network" "selected" {
  name    = var.vpc_network_name
  project = var.project_id
}

# Private Service Access (one-time per VPC) for managed services private networking.
resource "google_compute_global_address" "private_service_access" {
  count         = var.enable_private_service_access ? 1 : 0
  name          = "retail-psa-range"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = var.private_service_access_prefix_length
  network       = data.google_compute_network.selected.id
  depends_on    = [google_project_service.services]
}

resource "google_service_networking_connection" "private_vpc_connection" {
  count                   = var.enable_private_service_access ? 1 : 0
  network                 = data.google_compute_network.selected.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_service_access[0].name]
  depends_on = [
    google_project_service.services,
    google_compute_global_address.private_service_access
  ]
}

# Serverless VPC Access connector for Cloud Run -> private IP resources.
resource "google_vpc_access_connector" "run_connector" {
  count         = var.create_vpc_connector ? 1 : 0
  name          = "retail-run-connector"
  region        = var.cloud_run_region
  network       = data.google_compute_network.selected.name
  ip_cidr_range = var.vpc_connector_cidr
  min_instances = 2
  max_instances = 3
  depends_on    = [google_project_service.services]
}

# Ensure Cloud SQL service agent exists (so we can grant it GCS access)
resource "google_project_service_identity" "cloud_sql_sa" {
  provider = google-beta
  project  = var.project_id
  service  = "sqladmin.googleapis.com"
  depends_on = [google_project_service.services]
}

# Allow Cloud SQL service agent to read objects for import from GCS bucket
resource "google_storage_bucket_iam_member" "sql_bucket_viewer" {
  bucket = google_storage_bucket.seed.name
  role   = "roles/storage.objectViewer"
  member = google_project_service_identity.cloud_sql_sa.member
  depends_on = [google_project_service_identity.cloud_sql_sa]
}

# Some operations may use the default Compute Engine service account; grant viewer as well.
resource "google_storage_bucket_iam_member" "compute_sa_bucket_viewer" {
  bucket = google_storage_bucket.seed.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${data.google_project.current.number}-compute@developer.gserviceaccount.com"
}

# Grant bucket-level legacy reader for bucket metadata access needed by SQL import
resource "google_storage_bucket_iam_member" "sql_bucket_legacy_reader" {
  bucket = google_storage_bucket.seed.name
  role   = "roles/storage.legacyBucketReader"
  member = google_project_service_identity.cloud_sql_sa.member
  depends_on = [google_project_service_identity.cloud_sql_sa]
}

resource "google_storage_bucket_iam_member" "compute_sa_legacy_reader" {
  bucket = google_storage_bucket.seed.name
  role   = "roles/storage.legacyBucketReader"
  member = "serviceAccount:${data.google_project.current.number}-compute@developer.gserviceaccount.com"
}

# Also bind the Cloud SQL instance's service account email explicitly (some orgs require this principal)
resource "google_storage_bucket_iam_member" "sql_instance_sa_object_viewer" {
  bucket = google_storage_bucket.seed.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_sql_database_instance.mysql.service_account_email_address}"
  depends_on = [google_sql_database_instance.mysql]
}

resource "google_storage_bucket_iam_member" "sql_instance_sa_legacy_reader" {
  bucket = google_storage_bucket.seed.name
  role   = "roles/storage.legacyBucketReader"
  member = "serviceAccount:${google_sql_database_instance.mysql.service_account_email_address}"
  depends_on = [google_sql_database_instance.mysql]
}
# Service Accounts
resource "google_service_account" "run_sa" {
  account_id   = "run-retail-mutator"
  display_name = "Cloud Run Retail Mutator"
}

resource "google_service_account" "scheduler_sa" {
  account_id   = "scheduler-retail-mutator"
  display_name = "Cloud Scheduler Retail Mutator"
}

# Allow Cloud Scheduler service agent to mint OIDC tokens as scheduler_sa
resource "google_service_account_iam_member" "scheduler_service_agent_token_creator" {
  service_account_id = google_service_account.scheduler_sa.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-cloudscheduler.iam.gserviceaccount.com"
}

# Allow Cloud Run service account to connect to Cloud SQL
resource "google_project_iam_member" "run_sa_cloudsql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.run_sa.email}"
}

# Grant scheduler SA permission to invoke Cloud Run
resource "google_project_iam_member" "scheduler_run_invoker" {
  project = var.project_id
  role    = "roles/run.invoker"
  member  = "serviceAccount:${google_service_account.scheduler_sa.email}"
}

# Cloud SQL PostgreSQL
resource "google_sql_database_instance" "mysql" {
  name             = var.sql_instance_name
  database_version = "POSTGRES_15"
  region           = var.region

  settings {
    tier = "db-g1-small"
    database_flags {
      name  = "cloudsql.enable_pglogical"
      value = "on"
    }
    database_flags {
      name  = "cloudsql.logical_decoding"
      value = "on"
    }
    database_flags {
      name  = "max_replication_slots"
      value = "10"
    }
    database_flags {
      name  = "max_wal_senders"
      value = "10"
    }
    ip_configuration {
      # Private-first networking for Cloud SQL; public IP can be optionally enabled.
      ipv4_enabled    = var.sql_enable_public_ip
      private_network = var.sql_use_private_ip ? data.google_compute_network.selected.id : null
    }
    availability_type = "ZONAL"
    activation_policy = "ALWAYS"
    disk_autoresize   = true
    disk_size         = 20
    disk_type         = "PD_SSD"
  }

  deletion_protection = false
  depends_on = [
    google_project_service.services,
    google_service_networking_connection.private_vpc_connection
  ]
}

resource "google_sql_database" "retail_db" {
  name     = var.database_name
  instance = google_sql_database_instance.mysql.name
}

resource "google_sql_user" "db_user" {
  instance = google_sql_database_instance.mysql.name
  name     = var.db_user_name
  password = var.db_user_password
}

# Cloud Run service (image must be built/pushed separately or via Cloud Build trigger)
resource "google_cloud_run_v2_service" "mutator" {
  name     = var.cloud_run_service_name
  location = var.cloud_run_region

  template {
    service_account = google_service_account.run_sa.email
    scaling {
      min_instance_count = 0
      max_instance_count = 3
    }
    containers {
      image = var.cloud_run_image
      env {
        name  = "DB_NAME"
        value = var.database_name
      }
      env {
        name  = "DB_USER"
        value = var.db_user_name
      }
      env {
        name  = "DB_PASS"
        value = var.db_user_password
      }
      env {
        name  = "INSTANCE_CONNECTION_NAME"
        value = google_sql_database_instance.mysql.connection_name
      }
      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }
      ports {
        container_port = 8080
      }
      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }
    }
    volumes {
      name = "cloudsql"
      cloud_sql_instance {
        instances = [google_sql_database_instance.mysql.connection_name]
      }
    }
    dynamic "vpc_access" {
      for_each = local.effective_vpc_connector == null ? [] : [1]
      content {
        connector = local.effective_vpc_connector
        egress    = "ALL_TRAFFIC"
      }
    }
    labels = {
      app = "retail-mutator"
    }
  }

  ingress  = "INGRESS_TRAFFIC_ALL"
  depends_on = [
    google_project_service.services,
    google_sql_database_instance.mysql
  ]
}

resource "google_cloud_run_v2_service_iam_member" "invoker" {
  name     = google_cloud_run_v2_service.mutator.name
  location = google_cloud_run_v2_service.mutator.location
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.scheduler_sa.email}"
}

# Cloud Scheduler job calling /mutate on Cloud Run every N seconds
resource "google_cloud_scheduler_job" "mutate_job" {
  name        = "retail-inventory-mutate"
  description = "Invoke retail inventory mutator"
  schedule    = local.scheduler_cron
  time_zone   = var.scheduler_time_zone

  http_target {
    http_method = "GET"
    uri         = "${google_cloud_run_v2_service.mutator.uri}/mutate"

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = google_cloud_run_v2_service.mutator.uri
    }
  }

  depends_on = [google_cloud_run_v2_service.mutator]
}

# Optional: DMS source profile so you can quickly select it in migration job setup.
resource "google_database_migration_service_connection_profile" "dms_source_pg" {
  count                 = var.enable_dms_source_connection_profile ? 1 : 0
  location              = var.region
  connection_profile_id = var.dms_source_connection_profile_id
  display_name          = "Retail Source PostgreSQL"

  postgresql {
    host     = var.dms_source_use_private_ip ? google_sql_database_instance.mysql.private_ip_address : google_sql_database_instance.mysql.public_ip_address
    port     = 5432
    username = var.db_user_name
    password = var.db_user_password
  }

  depends_on = [
    google_project_service.services,
    google_sql_database_instance.mysql,
    google_sql_user.db_user
  ]
}

# Optional: small non-HA AlloyDB destination for demo readiness.
resource "google_alloydb_cluster" "retail" {
  count    = var.enable_alloydb ? 1 : 0
  provider = google-beta

  cluster_id = var.alloydb_cluster_id
  location   = var.region

  network_config {
    network = data.google_compute_network.selected.id
  }

  initial_user {
    user     = var.db_user_name
    password = var.db_user_password
  }

  depends_on = [
    google_project_service.services,
    google_service_networking_connection.private_vpc_connection
  ]
}

resource "google_alloydb_instance" "retail_primary" {
  count    = var.enable_alloydb ? 1 : 0
  provider = google-beta

  cluster       = google_alloydb_cluster.retail[0].name
  instance_id   = var.alloydb_instance_id
  instance_type = "PRIMARY"

  machine_config {
    cpu_count = var.alloydb_cpu_count
  }

  availability_type = "ZONAL"

  depends_on = [google_alloydb_cluster.retail]
}

