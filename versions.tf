terraform {
  required_version = ">= 1.10.0, < 2"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.75.0"
    }
  }
}

variable "name" {
  description = "Unique name for this isolated lab. Keep it unchanged until cleanup."
  type        = string
  validation {
    condition     = can(regex("^nxenvoy-[a-z0-9]{6,12}$", var.name))
    error_message = "Use nxenvoy- followed by 6 to 12 lowercase letters or digits."
  }
}

variable "account_id" {
  type        = string
  description = "Only deploy in this explicitly selected sandbox."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "Supply the numeric 12-digit sandbox account ID."
  }
}

provider "aws" {
  region              = "eu-west-1"
  allowed_account_ids = [var.account_id]
  default_tags {
    tags = {
      Project = var.name
      Purpose = "ephemeral-envoy-route-lab"
    }
  }
}
