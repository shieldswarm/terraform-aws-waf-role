locals {
  scope_arns = concat(
    [for region in sort(distinct(var.regions)) : "arn:aws:wafv2:${region}:${var.account_id}:regional"],
    var.include_cloudfront ? ["arn:aws:wafv2:us-east-1:${var.account_id}:global"] : []
  )
  requested_regions    = sort(distinct(concat(var.regions, var.include_cloudfront ? ["us-east-1"] : [])))
  web_acl_resources    = [for arn in local.scope_arns : "${arn}/webacl/*/*"]
  acl_update_resources = var.permission_profile == "exact_arns" ? sort(distinct(var.allowed_web_acl_arns)) : local.web_acl_resources
  region_condition     = { StringEquals = { "aws:RequestedRegion" = local.requested_regions } }
}

resource "aws_iam_role" "connection" {
  name = "ShieldSwarmAWSWAF-${var.connection_id}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = var.principal_arn }
      Condition = { StringEquals = { "sts:ExternalId" = var.external_id } }
      }, {
      # ExternalId applies to AssumeRole, not the TagSession permission check.
      Effect    = "Allow"
      Action    = "sts:TagSession"
      Principal = { AWS = var.principal_arn }
    }]
  })
}

resource "aws_iam_role_policy" "connection" {
  name = "ShieldSwarmAWSWAF"
  role = aws_iam_role.connection.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "ReadShieldTraffic", Effect = "Allow", Action = ["cloudwatch:GetMetricData", "elasticloadbalancing:DescribeWebACLAssociation"], Resource = "*"
        Condition = local.region_condition
      },
      {
        Sid      = "ReadApplicationAssociations", Effect = "Allow", Action = ["wafv2:ListResourcesForWebACL"]
        Resource = local.acl_update_resources
      },
      {
        Sid       = "Discover", Effect = "Allow", Action = ["wafv2:ListWebACLs", "wafv2:ListRuleGroups"], Resource = "*"
        Condition = local.region_condition
      },
      {
        Sid      = "ReadWebACLs", Effect = "Allow", Action = concat(["wafv2:GetWebACL", "wafv2:ListTagsForResource"], var.alert_centre_enabled && var.permission_profile != "exact_arns" ? ["wafv2:GetSampledRequests"] : [])
        Resource = local.web_acl_resources
      },
      merge({
        Sid      = "UpdateAuthorisedWebACLs", Effect = "Allow", Action = ["wafv2:UpdateWebACL"]
        Resource = local.acl_update_resources
        }, var.permission_profile == "tagged" ? {
        Condition = { StringEquals = { "aws:ResourceTag/shieldswarm:connection" = var.connection_id } }
      } : {}),
      {
        Sid      = "RetainWebACLReferences", Effect = "Allow", Action = ["wafv2:UpdateWebACL"]
        Resource = flatten([for arn in local.scope_arns : [for kind in ["ipset", "regexpatternset", "rulegroup", "managedruleset"] : "${arn}/${kind}/*/*"]])
      },
      {
        Sid      = "OwnedRuleGroups", Effect = "Allow"
        Action   = ["wafv2:CreateRuleGroup", "wafv2:GetRuleGroup", "wafv2:UpdateRuleGroup", "wafv2:DeleteRuleGroup", "wafv2:ListTagsForResource", "wafv2:TagResource"]
        Resource = [for arn in local.scope_arns : "${arn}/rulegroup/shieldswarm-${var.connection_id}-*/*"]
      },
      {
        Sid       = "CheckCapacity", Effect = "Allow", Action = ["wafv2:CheckCapacity"], Resource = "*"
        Condition = local.region_condition
      }
    ]
  })
}

resource "aws_iam_role_policy" "alert_centre" {
  count = var.alert_centre_enabled && var.permission_profile == "exact_arns" ? 1 : 0
  name  = "ShieldSwarmAlertCentre"
  role  = aws_iam_role.connection.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "ReadShieldSamples"
      Effect   = "Allow"
      Action   = ["wafv2:GetSampledRequests"]
      Resource = local.acl_update_resources
    }]
  })
}
