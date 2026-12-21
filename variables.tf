variable "principal_arn" {
  type        = string
  description = "Trusted ShieldSwarm workload role from the connection setup."
  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:role/[a-zA-Z0-9/+=,.@_-]+$", var.principal_arn))
    error_message = "Use the commercial AWS IAM role ARN supplied by ShieldSwarm."
  }
}

variable "external_id" {
  type        = string
  description = "Server-generated external ID from the connection setup; do not invent a replacement."
  validation {
    condition     = length(var.external_id) >= 2 && length(var.external_id) <= 1224 && can(regex("^[a-zA-Z0-9+=,.@:/_-]+$", var.external_id))
    error_message = "External ID must be a valid STS external ID."
  }
}

variable "connection_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$", var.connection_id))
    error_message = "Use the UUIDv4 connection ID supplied by ShieldSwarm."
  }
}

variable "account_id" {
  type        = string
  description = "Your AWS account ID; apply with credentials for this account."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "Account ID must contain exactly 12 digits."
  }
}

variable "regions" {
  type        = list(string)
  default     = []
  description = "Regional WAF scopes chosen in the connection setup."
  validation {
    condition     = length(var.regions) <= 64 && alltrue([for region in var.regions : can(regex("^(af|ap|ca|eu|il|me|mx|sa|us)-(central|east|north|northeast|northwest|south|southeast|southwest|west)-[1-9][0-9]*$", region))]) && (length(var.regions) > 0 || var.include_cloudfront)
    error_message = "Choose 1–64 commercial regions, or enable CloudFront."
  }
}

variable "include_cloudfront" {
  type        = bool
  default     = false
  description = "Also allow the global WAF scope at the us-east-1 endpoint."
}

variable "permission_profile" {
  type    = string
  default = "standard"
  validation {
    condition     = contains(["standard", "tagged", "exact_arns"], var.permission_profile)
    error_message = "Use standard, tagged, or exact_arns."
  }
}

variable "allowed_web_acl_arns" {
  type        = list(string)
  default     = []
  description = "Exact ACL update allowlist; only valid with exact_arns. Listing and reads still cover the selected scopes."
  validation {
    condition = var.permission_profile == "exact_arns" ? (
      length(var.allowed_web_acl_arns) > 0 && length(var.allowed_web_acl_arns) <= 100 && alltrue([
        for arn in var.allowed_web_acl_arns : length(arn) <= 512 && anytrue([
          for scope in local.scope_arns : can(regex("^${scope}/webacl/[a-zA-Z0-9_-]+/[0-9a-f-]{36}$", arn))
        ])
      ])
    ) : length(var.allowed_web_acl_arns) == 0
    error_message = "Exact mode needs 1–100 literal ACL ARNs within the selected account/scopes; other profiles require an empty allowlist."
  }
}

variable "alert_centre_enabled" {
  description = "Opt in to reading and storing request samples for Alert Centre."
  type        = bool
  default     = false
}
