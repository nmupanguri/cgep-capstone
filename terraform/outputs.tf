output "api_url" {
  value       = "${aws_apigatewayv2_api.intake.api_endpoint}/intake"
  description = "POST /intake endpoint."
}

output "intake_table" {
  value       = aws_dynamodb_table.intake.name
  description = "DynamoDB table holding patient submissions."
}

output "uploads_bucket" {
  value       = aws_s3_bucket.uploads.id
  description = "S3 bucket where intake attachments land."
}

output "lambda_function_name" {
  value = aws_lambda_function.intake.function_name
}

output "api_id" {
  value       = aws_apigatewayv2_api.intake.id
  description = "API Gateway identifier used for deployed configuration verification."
}

output "github_plan_role_arn" {
  value       = aws_iam_role.github_plan.arn
  description = "GitHub Actions OIDC role for pull-request Terraform plans."
}

output "github_apply_role_arn" {
  value       = aws_iam_role.github_deploy.arn
  description = "GitHub Actions OIDC role for approved no-change deployment and evidence upload."
}

output "vpc_id" {
  value = aws_vpc.main.id
}

output "private_subnet_ids" {
  value = aws_subnet.private[*].id
}

output "evidence_bucket" {
  value       = aws_s3_bucket.evidence.id
  description = "S3 Object Lock bucket for signed evidence bundles."
}

output "cloudtrail_bucket" {
  value       = aws_s3_bucket.cloudtrail.id
  description = "S3 bucket receiving CloudTrail management logs."
}

output "terraform_state_bucket" {
  value       = aws_s3_bucket.terraform_state.id
  description = "Versioned, KMS-encrypted S3 bucket used by the Terraform S3 backend."
}

output "cloudtrail_name" {
  value       = aws_cloudtrail.management.name
  description = "Multi-region CloudTrail name used for deployed status verification."
}

output "kms_key_arn" {
  value       = aws_kms_key.workload.arn
  description = "Customer-managed KMS key used by PHI, state, and evidence storage."
}
