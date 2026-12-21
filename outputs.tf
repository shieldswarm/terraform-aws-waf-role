output "role_arn" {
  description = "Paste this ARN into Verify connection in ShieldSwarm."
  value       = aws_iam_role.connection.arn
}
