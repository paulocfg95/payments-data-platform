# Glue Data Catalog: table definitions over the Parquet copy of bronze, so Athena
# can query the data lake with SQL.
#
# No Glue Crawler: the schema is known and lives in code (bronze_tables.json,
# checked against src/load/parquet.py by pytest). No Glue ETL jobs: dbt already
# does the transformations.

locals {
  bronze_tables = {
    for name, columns in jsondecode(file("${path.module}/bronze_tables.json")) :
    name => columns if name != "_comment"
  }
}

resource "aws_glue_catalog_database" "bronze" {
  name        = "payments_bronze"
  description = "Bronze layer of payments-data-platform (Parquet copy). Customer data is SYNTHETIC (fake)."
}

resource "aws_glue_catalog_table" "bronze" {
  for_each = local.bronze_tables

  name          = each.key
  database_name = aws_glue_catalog_database.bronze.name
  description   = "Parquet copy of bronze/${each.key}. Partitioned by processing day (dt)."
  table_type    = "EXTERNAL_TABLE"

  parameters = {
    EXTERNAL       = "TRUE"
    classification = "parquet"

    # Partition projection: Athena computes the partitions from this rule at
    # query time. A new day can be queried as soon as its files are in S3,
    # without a crawler or MSCK REPAIR TABLE.
    "projection.enabled"          = "true"
    "projection.dt.type"          = "date"
    "projection.dt.format"        = "yyyy-MM-dd"
    "projection.dt.range"         = "${var.projection_start_date},NOW"
    "projection.dt.interval"      = "1"
    "projection.dt.interval.unit" = "DAYS"
    "storage.location.template"   = "s3://${var.bucket_name}/bronze/parquet/${each.key}/dt=$${dt}/"
  }

  partition_keys {
    name = "dt"
    type = "string"
  }

  storage_descriptor {
    location      = "s3://${var.bucket_name}/bronze/parquet/${each.key}/"
    input_format  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"

    ser_de_info {
      serialization_library = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
    }

    dynamic "columns" {
      for_each = each.value
      content {
        name = columns.value.name
        type = columns.value.type
      }
    }
  }
}
