terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

variable "db_instance_identifier" {
  description = "Identifier for the RDS instance. Must be unique within the AWS region. Must start with a letter, contain only lowercase letters, digits, and hyphens, and be at most 63 characters."
  type        = string
  # No default — callers must supply an environment-specific value to prevent
  # identifier collisions across deployments.

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,62}$", var.db_instance_identifier))
    error_message = "RDS identifier must start with a letter, contain only lowercase letters, digits, and hyphens, and be at most 63 characters."
  }
}

variable "kms_key_arn" {
  description = "ARN of the KMS key used for RDS storage encryption. Marked sensitive to avoid exposing the AWS account ID and region in plan output and CI/CD logs."
  type        = string
  sensitive   = true
}

variable "performance_insights_kms_key_arn" {
  description = "ARN of the KMS key used to encrypt Performance Insights data. A separate key from the storage KMS key to limit blast radius."
  type        = string
  sensitive   = true
}

variable "db_subnet_group_name" {
  description = "Name of the DB subnet group to place the RDS instance in."
  type        = string
}

variable "db_security_group_id" {
  description = "ID of the security group to associate with the RDS instance."
  type        = string
}

variable "environment" {
  description = "Deployment environment (e.g. dev, staging, prod)."
  type        = string
}

# Generates a unique suffix for the final snapshot identifier.
# keepers references var.db_instance_identifier so that a new suffix is
# produced whenever the instance identifier changes, preventing snapshot name
# collisions on destroy-and-recreate cycles.
resource "random_id" "snapshot_suffix" {
  byte_length = 4
  keepers = {
    instance_id = var.db_instance_identifier
  }
}

resource "aws_db_instance" "test" {
  identifier     = var.db_instance_identifier
  engine         = "mysql"
  engine_version = "8.0.36"
  instance_class = "db.t3.micro"

  allocated_storage = 20
  db_name           = "mydb"

  # Security
  publicly_accessible = false
  storage_encrypted   = true
  kms_key_id          = var.kms_key_arn
  deletion_protection = true

  # Credentials managed via AWS Secrets Manager (no plaintext password)
  manage_master_user_password = true

  # Networking
  db_subnet_group_name   = var.db_subnet_group_name
  vpc_security_group_ids = [var.db_security_group_id]

  # Backup & recovery
  backup_retention_period   = 7
  skip_final_snapshot       = false
  final_snapshot_identifier = "${var.db_instance_identifier}-final-snapshot-${random_id.snapshot_suffix.hex}"

  # High availability & maintenance
  # auto_minor_version_upgrade is set to false for explicit version control.
  # Security patches (minor versions) must be applied by bumping engine_version
  # in this file via a scheduled Terraform PR (e.g. monthly review cadence).
  multi_az                   = true
  auto_minor_version_upgrade = false

  # Observability — uses a dedicated KMS key separate from storage encryption
  # to limit blast radius in the event of key compromise or rotation.
  # Retention is set to 731 days (2 years) for production-grade audit history.
  performance_insights_enabled          = true
  performance_insights_kms_key_id       = var.performance_insights_kms_key_arn
  performance_insights_retention_period = 731

  tags = {
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}
