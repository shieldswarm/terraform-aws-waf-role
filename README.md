# ShieldSwarm AWS WAF connection role

Creates the IAM role that lets ShieldSwarm read and update the AWS WAF Web ACLs
you connect. Apply it in the AWS account you are connecting, then give its
`role_arn` to ShieldSwarm to verify the connection.

The role is named `ShieldSwarmAWSWAF-<connection_id>`. It trusts only the
ShieldSwarm principal for your connection, and `sts:AssumeRole` requires the
external ID ShieldSwarm generated for it.

## Usage with the ShieldSwarm provider

The `shieldswarm_aws_waf_connection` resource prepares a pending connection and
exports the values this module needs. `shieldswarm_aws_waf_connection_verification`
then verifies the role and activates the connection. Terraform orders the three
steps for you. Use Terraform 1.11 or later with the provider. Set
`SHIELDSWARM_API_KEY` and `SHIELDSWARM_WORKSPACE` in the environment.

```hcl
terraform {
  required_version = ">= 1.11"
  required_providers {
    shieldswarm = {
      source  = "shieldswarm/shieldswarm"
      version = "~> 0.1.0"
    }
  }
}

provider "aws" {
  region              = "eu-west-1"
  allowed_account_ids = ["123456789012"]
}

resource "shieldswarm_aws_waf_connection" "prod" {
  display_name       = "AWS prod"
  account_id         = "123456789012"
  regions            = ["eu-west-1"]
  include_cloudfront = true
  permission_profile = "tagged"
}

module "shieldswarm_role" {
  source  = "shieldswarm/waf-role/aws"
  version = "~> 0.1.0"

  principal_arn      = shieldswarm_aws_waf_connection.prod.trusted_principal_arn
  external_id        = shieldswarm_aws_waf_connection.prod.external_id
  connection_id      = shieldswarm_aws_waf_connection.prod.connection_id
  account_id         = "123456789012"
  regions            = ["eu-west-1"]
  include_cloudfront = true
  permission_profile = "tagged"
}

resource "shieldswarm_aws_waf_connection_verification" "prod" {
  connection_name = shieldswarm_aws_waf_connection.prod.name
  role_arn        = module.shieldswarm_role.role_arn
}
```

Pass the same `account_id`, `regions`, `include_cloudfront` and
`permission_profile` to the module as to the connection. ShieldSwarm checks the
role against the connection's settings when it verifies.

## Usage without the provider

Start the connection in the ShieldSwarm console. Supply its principal ARN,
external ID and connection ID as Terraform variables. Replace the example
account, region and Web ACL ARN with your own. After applying, paste
`role_arn` into **Verify connection**.

```hcl
variable "principal_arn" { type = string }
variable "connection_id" { type = string }
variable "external_id" {
  type      = string
  sensitive = true
}

module "shieldswarm_role" {
  source  = "shieldswarm/waf-role/aws"
  version = "~> 0.1.0"

  principal_arn        = var.principal_arn
  external_id          = var.external_id
  connection_id        = var.connection_id
  account_id           = "123456789012"
  regions              = ["eu-west-2"]
  permission_profile   = "exact_arns"
  allowed_web_acl_arns = ["arn:aws:wafv2:eu-west-2:123456789012:regional/webacl/api/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"]
}

output "shieldswarm_role_arn" {
  value = module.shieldswarm_role.role_arn
}
```

## Permission profiles

Every profile lets ShieldSwarm list and read Web ACLs in the selected account
and scopes. The profiles differ in which ACLs it may update.

| `permission_profile` | ShieldSwarm may update |
| --- | --- |
| `standard` (default) | Every Web ACL in the selected regions and scopes |
| `tagged` | The same ACLs, only when tagged `shieldswarm:connection=<connection_id>` |
| `exact_arns` | Only the ACL ARNs in `allowed_web_acl_arns` |

In `tagged` mode you apply the tag yourself. ShieldSwarm cannot create, delete,
associate or tag Web ACLs, or change logging. In every profile it can manage
rule groups named `shieldswarm-<connection_id>-*`, which it creates for its own
rules.

IAM authorises an update to the whole Web ACL, not only ShieldSwarm's rules.
Review `terraform plan` before you apply.

## Inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `principal_arn` | `string` | required | Trusted ShieldSwarm workload role from the connection setup. |
| `external_id` | `string` | required | External ID ShieldSwarm generated for the connection. Do not invent a replacement. |
| `connection_id` | `string` | required | UUIDv4 connection ID from ShieldSwarm. |
| `account_id` | `string` | required | Your 12-digit AWS account ID. Apply with credentials for this account. |
| `regions` | `list(string)` | `[]` | Regional WAF scopes, 1 to 64 commercial regions. May be empty only when `include_cloudfront` is true. |
| `include_cloudfront` | `bool` | `false` | Also allow the CloudFront (global) WAF scope at the `us-east-1` endpoint. |
| `permission_profile` | `string` | `"standard"` | `standard`, `tagged` or `exact_arns`. |
| `allowed_web_acl_arns` | `list(string)` | `[]` | 1 to 100 Web ACL ARNs within the selected scopes. Required with `exact_arns`; must be empty otherwise. |
| `alert_centre_enabled` | `bool` | `false` | Also allow `wafv2:GetSampledRequests` for Alert Centre. Enable only if Alert Centre is enabled on the connection. |

## Outputs

| Name | Description |
| --- | --- |
| `role_arn` | ARN of the connection role. Give it to ShieldSwarm to verify the connection. |

## Requirements

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` |
| `hashicorp/aws` | `>= 6.13.0, < 7.0.0` |

Supported: commercial AWS partitions, WAFv2 regional and CloudFront Web ACLs.

## Removal

Your Terraform owns the role. Disconnecting in ShieldSwarm does not delete it.
**Retire deployed Shields and confirm their rules are gone before you destroy
the role**, because removing access does not remove WAF rules already deployed.

## Development

This repository is a published copy of
`deploy/integrations/aws-waf/terraform` in `shieldswarm/platform`. Make changes
there; they are synced here.

```sh
mise install
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
terraform test
```

The tests use a mocked AWS provider and need no credentials.
