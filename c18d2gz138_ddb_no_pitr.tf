# Test fixture for TR Portable IaC remediation check c18d2gz138
# (DynamoDB table without Point-In-Time Recovery).
#
# Purpose: create a DynamoDB table with PITR DISABLED so the Trusted Advisor
# check c18d2gz138 flags it, then verify CodeKeeper's IaC remediation opens a
# PR that flips PITR to enabled. The iac_remediation block maps this to the
# CloudFormation property PointInTimeRecoverySpecification.PointInTimeRecoveryEnabled
# (current {false} -> target {true}); CodeKeeper translates that to the
# Terraform `point_in_time_recovery { enabled = true }` edit on this resource.

terraform {
  required_version = ">= 1.3"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  # Set to the member account's region under test (e.g. ap-southeast-2).
  region = "ap-southeast-2"
}

resource "aws_dynamodb_table" "pitr_test" {
  name         = "tr-iac-c18d2gz138-pitr-test"
  billing_mode = "PAY_PER_REQUEST" # on-demand: no read/write capacity to provision
  hash_key     = "Id"

  attribute {
    name = "Id"
    type = "S"
  }

  # PITR intentionally DISABLED -- this is the non-compliant state c18d2gz138
  # flags and the state the IaC remediation must change to enabled = true.
  # (Omitting this block also defaults to disabled, but declaring it explicitly
  # gives CodeKeeper an existing attribute to flip rather than insert.)
  point_in_time_recovery {
    enabled = false
  }

  tags = {
    Purpose = "tr-iac-remediation-e2e"
  }
}
