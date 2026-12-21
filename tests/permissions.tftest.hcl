mock_provider "aws" {}

variables {
  principal_arn = "arn:aws:iam::987654321098:role/platform-regional-task"
  external_id   = "server-generated-external-id"
  connection_id = "11111111-1111-4111-8111-111111111111"
  account_id    = "123456789012"
  regions       = ["eu-west-2"]
}

run "session_tagging_keeps_exact_principal_and_external_id" {
  command = plan
  assert {
    condition = one([for statement in jsondecode(aws_iam_role_policy.connection.policy).Statement : statement if statement.Sid == "ReadShieldTraffic"]) == {
      Sid       = "ReadShieldTraffic"
      Effect    = "Allow"
      Action    = ["cloudwatch:GetMetricData", "elasticloadbalancing:DescribeWebACLAssociation"]
      Resource  = "*"
      Condition = { StringEquals = { "aws:RequestedRegion" = ["eu-west-2"] } }
    }
    error_message = "Every permission profile must grant read-only traffic metrics in the configured regions."
  }
  assert {
    condition = jsondecode(aws_iam_role.connection.assume_role_policy) == {
      Version = "2012-10-17"
      Statement = [{
        Effect    = "Allow"
        Action    = "sts:AssumeRole"
        Principal = { AWS = var.principal_arn }
        Condition = { StringEquals = { "sts:ExternalId" = var.external_id } }
        }, {
        Effect    = "Allow"
        Action    = "sts:TagSession"
        Principal = { AWS = var.principal_arn }
      }]
    }
    error_message = "Role assumption must require the exact external ID; the separate tag-only grant must use the same principal and must not grant role assumption."
  }
}

run "exact_arns_do_not_expand_acl_writes" {
  command = plan
  assert {
    condition = one([for statement in jsondecode(aws_iam_role_policy.connection.policy).Statement : statement if statement.Sid == "ReadShieldTraffic"]) == {
      Sid       = "ReadShieldTraffic"
      Effect    = "Allow"
      Action    = ["cloudwatch:GetMetricData", "elasticloadbalancing:DescribeWebACLAssociation"]
      Resource  = "*"
      Condition = { StringEquals = { "aws:RequestedRegion" = ["eu-west-2"] } }
    }
    error_message = "Every permission profile must grant read-only traffic metrics in the configured regions."
  }
  variables {
    permission_profile   = "exact_arns"
    allowed_web_acl_arns = ["arn:aws:wafv2:eu-west-2:123456789012:regional/webacl/api/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"]
  }
  assert {
    condition     = tolist(one([for statement in jsondecode(aws_iam_role_policy.connection.policy).Statement : statement if statement.Sid == "UpdateAuthorisedWebACLs"]).Resource) == tolist(["arn:aws:wafv2:eu-west-2:123456789012:regional/webacl/api/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"])
    error_message = "Exact-ARN writes must not include a wildcard or unlisted ACL."
  }
  assert {
    condition     = alltrue([for resource in one([for statement in jsondecode(aws_iam_role_policy.connection.policy).Statement : statement if statement.Sid == "RetainWebACLReferences"]).Resource : !strcontains(resource, "/webacl/")])
    error_message = "Reference authorisation must not bypass the ACL allowlist."
  }
}

run "tagged_acl_and_owned_group_boundaries_are_separate" {
  command = plan
  assert {
    condition = one([for statement in jsondecode(aws_iam_role_policy.connection.policy).Statement : statement if statement.Sid == "ReadShieldTraffic"]) == {
      Sid       = "ReadShieldTraffic"
      Effect    = "Allow"
      Action    = ["cloudwatch:GetMetricData", "elasticloadbalancing:DescribeWebACLAssociation"]
      Resource  = "*"
      Condition = { StringEquals = { "aws:RequestedRegion" = ["eu-west-2"] } }
    }
    error_message = "Every permission profile must grant read-only traffic metrics in the configured regions."
  }
  variables { permission_profile = "tagged" }
  assert {
    condition     = one([for statement in jsondecode(aws_iam_role_policy.connection.policy).Statement : statement if statement.Sid == "UpdateAuthorisedWebACLs"]).Condition.StringEquals["aws:ResourceTag/shieldswarm:connection"] == "11111111-1111-4111-8111-111111111111"
    error_message = "ACL writes must require this connection's customer-owned opt-in tag."
  }
  assert {
    condition     = alltrue([for resource in one([for statement in jsondecode(aws_iam_role_policy.connection.policy).Statement : statement if statement.Sid == "OwnedRuleGroups"]).Resource : strcontains(resource, "/rulegroup/shieldswarm-11111111-1111-4111-8111-111111111111-")])
    error_message = "Group mutation/tagging must only match this connection's owned groups."
  }
}

run "standard_default_supports_cloudfront_without_tag" {
  command = plan
  assert {
    condition     = tolist(one([for statement in jsondecode(aws_iam_role_policy.connection.policy).Statement : statement if statement.Sid == "ReadShieldTraffic"]).Condition.StringEquals["aws:RequestedRegion"]) == tolist(["eu-west-2", "us-east-1"])
    error_message = "CloudFront traffic metrics must be readable in us-east-1."
  }
  variables { include_cloudfront = true }
  assert {
    condition     = contains(one([for statement in jsondecode(aws_iam_role_policy.connection.policy).Statement : statement if statement.Sid == "UpdateAuthorisedWebACLs"]).Resource, "arn:aws:wafv2:us-east-1:123456789012:global/webacl/*/*") && !can(one([for statement in jsondecode(aws_iam_role_policy.connection.policy).Statement : statement if statement.Sid == "UpdateAuthorisedWebACLs"]).Condition.StringEquals["aws:ResourceTag/shieldswarm:connection"])
    error_message = "Standard must support the chosen CloudFront scope without a tag condition."
  }
}

run "empty_allowlist_is_rejected" {
  command = plan
  variables { permission_profile = "exact_arns" }
  expect_failures = [var.allowed_web_acl_arns]
}


run "health_association_read_respects_exact_acl_allowlist" {
  command = plan
  variables {
    permission_profile   = "exact_arns"
    allowed_web_acl_arns = ["arn:aws:wafv2:eu-west-2:123456789012:regional/webacl/api/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"]
  }
  assert {
    condition     = tolist(one([for statement in jsondecode(aws_iam_role_policy.connection.policy).Statement : statement if statement.Sid == "ReadApplicationAssociations"]).Resource) == tolist(var.allowed_web_acl_arns)
    error_message = "Health association reads must not broaden the exact ACL allowlist."
  }
}
