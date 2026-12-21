output "role_arn" {
  description = "Paste this ARN into Verify connection in ShieldSwarm."
  value       = aws_iam_role.connection.arn
  # Verification needs the role's permissions, and destroy must keep them until
  # whatever consumes this ARN (enforcement points) has disconnected.
  depends_on = [aws_iam_role_policy.connection, aws_iam_role_policy.alert_centre]
}
