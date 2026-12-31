variable "project_id" {
  type = string
}

variable "region" {
  type    = string
  default = "us-west1"
}

variable "zone" {
  type    = string
  default = "us-west1-b"
}

# The repository that deploys. It has to be a private one: see docs/google-cloud.md. So neither has a default.
variable "github_owner" {
  type = string
}

variable "github_repository" {
  type = string
}

# With another value for a VM that is already there, Terraform makes it anew, without what is on it.
variable "name" {
  description = "The VM's name, and what the names of its address, accounts and roles begin with"
  type        = string
  default     = "kataru"

  validation {
    # An account's name has at most 30 characters, and a role's no hyphen.
    condition     = can(regex("^[a-z][a-z0-9]{2,16}$", var.name))
    error_message = "3 to 17 lowercase letters and digits, beginning with a letter."
  }
}

variable "articles_bucket" {
  description = "The articles' bucket, which the server then has to be told as KATARU_BUCKET; <project_id>-kataru when null"
  type        = string
  default     = null
}
