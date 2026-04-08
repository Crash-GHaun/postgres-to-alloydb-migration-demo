variable "project_id" {
  description = "GCP Project ID"
  type        = string
}

variable "region" {
  description = "Default region for resources"
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "Default zone for resources"
  type        = string
  default     = "us-central1-a"
}

variable "sql_instance_name" {
  description = "Cloud SQL instance name"
  type        = string
  default     = "retail-sql"
}

variable "database_name" {
  description = "PostgreSQL database name"
  type        = string
  default     = "retail"
}

variable "db_user_name" {
  description = "PostgreSQL user name"
  type        = string
  default     = "retail_user"
}

variable "db_user_password" {
  description = "PostgreSQL user password"
  type        = string
  sensitive   = true
}

variable "gcs_bucket_name" {
  description = "GCS bucket for seed/import data"
  type        = string
}

variable "cloud_run_service_name" {
  description = "Cloud Run service name"
  type        = string
  default     = "retail-inventory-mutator"
}

variable "scheduler_frequency_minutes" {
  description = "Frequency in minutes for Cloud Scheduler job"
  type        = number
  default     = 1
}

variable "scheduler_time_zone" {
  description = "Cloud Scheduler time zone"
  type        = string
  default     = "America/Los_Angeles"
}

variable "cloud_run_region" {
  description = "Region for Cloud Run service"
  type        = string
  default     = "us-central1"
}

variable "vpc_connector_name" {
  description = "Optional VPC connector name for egress"
  type        = string
  default     = null
}

variable "create_vpc_connector" {
  description = "Create a Serverless VPC Access connector for Cloud Run private egress"
  type        = bool
  default     = true
}

variable "vpc_connector_cidr" {
  description = "CIDR range for Serverless VPC Access connector"
  type        = string
  default     = "10.8.0.0/28"
}

variable "cloud_run_image" {
  description = "Container image for Cloud Run service"
  type        = string
}

variable "vpc_network_name" {
  description = "VPC network name for Private Service Access"
  type        = string
  default     = "default"
}

variable "enable_private_service_access" {
  description = "Create Private Service Access peering for managed services (AlloyDB/Cloud SQL private networking)"
  type        = bool
  default     = false
}

variable "private_service_access_prefix_length" {
  description = "CIDR prefix length for allocated PSA range"
  type        = number
  default     = 16
}

variable "sql_enable_public_ip" {
  description = "Enable public IP on Cloud SQL (recommended false for private-only DMS setup)"
  type        = bool
  default     = false
}

variable "sql_use_private_ip" {
  description = "Attach Cloud SQL to VPC using private IP"
  type        = bool
  default     = true
}

variable "enable_alloydb" {
  description = "Create a small non-HA AlloyDB cluster for demo destination"
  type        = bool
  default     = false
}

variable "alloydb_cluster_id" {
  description = "AlloyDB cluster ID"
  type        = string
  default     = "retail-alloydb"
}

variable "alloydb_instance_id" {
  description = "AlloyDB primary instance ID"
  type        = string
  default     = "retail-alloydb-primary"
}

variable "alloydb_cpu_count" {
  description = "vCPU count for AlloyDB primary instance"
  type        = number
  default     = 2
}

variable "enable_dms_source_connection_profile" {
  description = "Create a DMS source connection profile for PostgreSQL automatically"
  type        = bool
  default     = true
}

variable "dms_source_connection_profile_id" {
  description = "Connection profile ID for DMS source PostgreSQL profile"
  type        = string
  default     = "retail-source-pg"
}

variable "dms_source_use_private_ip" {
  description = "Use Cloud SQL private IP as DMS source host (recommended true)"
  type        = bool
  default     = true
}

