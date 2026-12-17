# database-backups.tf

locals {
  backup_namespace = kubernetes_namespace_v1.demo.metadata[0].name
}

# --------------------------------------------------
# Secrets
# --------------------------------------------------

resource "kubernetes_secret_v1" "database_backups" {
  metadata {
    name      = "database-backups"
    namespace = local.backup_namespace
  }

  type = "Opaque"

  data = {
    MINIO_ENDPOINT   = var.minio_endpoint
    MINIO_ACCESS_KEY = var.minio_access_key
    MINIO_SECRET_KEY = var.minio_secret_key
    MINIO_BUCKET     = "database-backups"

    MYSQL_HOST     = "mysql"
    MYSQL_DATABASE = "cities"
    MYSQL_USER     = "shipping"
    MYSQL_PASSWORD = var.mysql_password

    MONGODB_HOST     = "mongodb"
    MONGODB_DATABASE = "users"
  }
}

# --------------------------------------------------
# MongoDB Backup
# --------------------------------------------------

resource "kubernetes_cron_job_v1" "mongodb_backup" {
  metadata {
    name      = "mongodb-backup"
    namespace = local.backup_namespace
  }

  spec {
    schedule           = "0 2 * * *"
    concurrency_policy = "Forbid"

    successful_jobs_history_limit = 3
    failed_jobs_history_limit     = 3

    job_template {
      metadata {}

      spec {
        backoff_limit = 2
        active_deadline_seconds = 1800

        template {
          metadata {}

          spec {
            restart_policy = "Never"

            # 1. Create MongoDB dump
            init_container {
              name  = "mongodump"
              image = "mongo:8.0"

              command = ["/bin/sh", "-c"]

              args = [<<-EOT
                set -eu

                TIMESTAMP=$(date -u +"%Y-%m-%d_%H-%M-%S")

                mongodump \
                  --host="$MONGODB_HOST" \
                  --port=27017 \
                  --db="$MONGODB_DATABASE" \
                  --archive="/backup/mongodb-$TIMESTAMP.archive.gz" \
                  --gzip

                echo "$TIMESTAMP" > /backup/timestamp
              EOT
              ]

              env_from {
                secret_ref {
                  name = kubernetes_secret_v1.database_backups.metadata[0].name
                }
              }

              volume_mount {
                name       = "backup"
                mount_path = "/backup"
              }
            }

            # 2. Upload to MinIO
            container {
              name  = "upload"
              image = "amazon/aws-cli:latest"

              command = ["/bin/sh", "-c"]

              args = [<<-EOT
                set -e

                export AWS_ACCESS_KEY_ID="$MINIO_ACCESS_KEY"
                export AWS_SECRET_ACCESS_KEY="$MINIO_SECRET_KEY"
                export AWS_DEFAULT_REGION="us-east-1"
                export AWS_EC2_METADATA_DISABLED=true

                TIMESTAMP=$(cat /backup/timestamp)

                aws s3 cp \
                  "/backup/mongodb-$TIMESTAMP.archive.gz" \
                  "s3://$MINIO_BUCKET/mongodb/mongodb-$TIMESTAMP.archive.gz" \
                  --endpoint-url "$MINIO_ENDPOINT"

                echo "MongoDB backup uploaded successfully"
              EOT
              ]

              env_from {
                secret_ref {
                  name = kubernetes_secret_v1.database_backups.metadata[0].name
                }
              }

              volume_mount {
                name       = "backup"
                mount_path = "/backup"
              }
            }

            volume {
              name = "backup"

              empty_dir {}
            }
          }
        }
      }
    }
  }

  depends_on = [
    helm_release.robot_shop,
    kubernetes_secret_v1.database_backups
  ]
}

# --------------------------------------------------
# MySQL Backup
# --------------------------------------------------

resource "kubernetes_cron_job_v1" "mysql_backup" {
  metadata {
    name      = "mysql-backup"
    namespace = local.backup_namespace
  }

  spec {
    schedule           = "15 2 * * *"
    concurrency_policy = "Forbid"

    successful_jobs_history_limit = 3
    failed_jobs_history_limit     = 3

    job_template {
      metadata {}

      spec {
        backoff_limit = 2
        active_deadline_seconds = 1800

        template {
          metadata {}

          spec {
            restart_policy = "Never"

            # 1. Create MySQL dump
            init_container {
              name  = "mysqldump"
              image = "mysql:8.0"

              command = ["/bin/sh", "-c"]

              args = [<<-EOT
                set -eu

                export MYSQL_PWD="$MYSQL_PASSWORD"

                until mysqladmin ping \
                  -h "$MYSQL_HOST" \
                  -u "$MYSQL_USER" \
                  --silent; do
                  echo "Waiting for MySQL..."
                  sleep 5
                done

                TIMESTAMP=$(date -u +"%Y-%m-%d_%H-%M-%S")

                mysqldump \
                  -h "$MYSQL_HOST" \
                  -u "$MYSQL_USER" \
                  --single-transaction \
                  --quick \
                  --no-tablespaces \
                  --routines \
                  --triggers \
                  --events \
                  "$MYSQL_DATABASE" \
                  > "/backup/mysql-$TIMESTAMP.sql"

                gzip -c "/backup/mysql-$TIMESTAMP.sql" > "/backup/mysql-$TIMESTAMP.sql.gz"

                echo "$TIMESTAMP" > /backup/timestamp
              EOT
              ]

              env_from {
                secret_ref {
                  name = kubernetes_secret_v1.database_backups.metadata[0].name
                }
              }

              volume_mount {
                name       = "backup"
                mount_path = "/backup"
              }
            }

            # 2. Upload to MinIO
            container {
              name  = "upload"
              image = "amazon/aws-cli:latest"

              command = ["/bin/sh", "-c"]

              args = [<<-EOT
                set -e

                export AWS_ACCESS_KEY_ID="$MINIO_ACCESS_KEY"
                export AWS_SECRET_ACCESS_KEY="$MINIO_SECRET_KEY"
                export AWS_DEFAULT_REGION="us-east-1"
                export AWS_EC2_METADATA_DISABLED=true

                TIMESTAMP=$(cat /backup/timestamp)

                aws s3 cp \
                  "/backup/mysql-$TIMESTAMP.sql.gz" \
                  "s3://$MINIO_BUCKET/mysql/mysql-$TIMESTAMP.sql.gz" \
                  --endpoint-url "$MINIO_ENDPOINT"

                echo "MySQL backup uploaded successfully"
              EOT
              ]

              env_from {
                secret_ref {
                  name = kubernetes_secret_v1.database_backups.metadata[0].name
                }
              }

              volume_mount {
                name       = "backup"
                mount_path = "/backup"
              }
            }

            volume {
              name = "backup"

              empty_dir {}
            }
          }
        }
      }
    }
  }

  depends_on = [
    helm_release.robot_shop,
    kubernetes_secret_v1.database_backups
  ]
}