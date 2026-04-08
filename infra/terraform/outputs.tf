output "cloud_run_url" {
  value = google_cloud_run_v2_service.mutator.uri
}

output "sql_connection_name" {
  value = google_sql_database_instance.mysql.connection_name
}

output "sql_instance_name" {
  value = google_sql_database_instance.mysql.name
}

output "sql_private_ip" {
  value = google_sql_database_instance.mysql.private_ip_address
}

output "sql_public_ip" {
  value = google_sql_database_instance.mysql.public_ip_address
}

output "gcs_bucket" {
  value = google_storage_bucket.seed.url
}

output "dms_source_connection_profile_name" {
  value = var.enable_dms_source_connection_profile ? google_database_migration_service_connection_profile.dms_source_pg[0].name : null
}

output "alloydb_cluster_name" {
  value = var.enable_alloydb ? google_alloydb_cluster.retail[0].name : null
}

output "alloydb_primary_instance_name" {
  value = var.enable_alloydb ? google_alloydb_instance.retail_primary[0].name : null
}

