locals {
  github_plan_role_name   = "${local.name_prefix}-github-plan-${local.suffix}"
  github_deploy_role_name = "${local.name_prefix}-github-deploy-${local.suffix}"
}

resource "aws_iam_role" "github_plan" {
  name = local.github_plan_role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/token.actions.githubusercontent.com"
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:nmupanguri@40227479/cgep-capstone@1497023807:pull_request"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "github_plan" {
  name = "terraform-plan"
  role = aws_iam_role.github_plan.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadRegionalInfrastructureMetadata"
        Effect = "Allow"
        Action = [
          "ec2:Describe*",
          "logs:DescribeLogGroups",
          "cloudtrail:DescribeTrails",
          "cloudtrail:GetEventSelectors",
          "cloudtrail:GetTrail",
          "cloudtrail:GetTrailStatus",
          "cloudtrail:ListTags",
        ]
        Resource = "*"
        Condition = {
          StringEquals = { "aws:RequestedRegion" = var.aws_region }
        }
      },
      {
        Sid      = "ReadApiMetadata"
        Effect   = "Allow"
        Action   = "apigateway:GET"
        Resource = "arn:aws:apigateway:${var.aws_region}::/*"
      },
      {
        Sid    = "ReadBucketMetadata"
        Effect = "Allow"
        Action = ["s3:Get*", "s3:ListBucket"]
        Resource = [
          aws_s3_bucket.uploads.arn,
          aws_s3_bucket.evidence.arn,
          aws_s3_bucket.cloudtrail.arn,
          aws_s3_bucket.terraform_state.arn,
        ]
      },
      {
        Sid    = "ReadStateAndLock"
        Effect = "Allow"
        Action = "s3:GetObject"
        Resource = [
          "${aws_s3_bucket.terraform_state.arn}/acme-health-intake/terraform.tfstate",
          "${aws_s3_bucket.terraform_state.arn}/acme-health-intake/terraform.tfstate.tflock",
        ]
      },
      {
        Sid      = "ManageOnlyStateLock"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:DeleteObject"]
        Resource = "${aws_s3_bucket.terraform_state.arn}/acme-health-intake/terraform.tfstate.tflock"
      },
      {
        Sid      = "UseStateKeyThroughS3"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource = aws_kms_key.workload.arn
        Condition = {
          StringEquals = {
            "kms:ViaService"                   = "s3.${var.aws_region}.amazonaws.com"
            "kms:EncryptionContext:aws:s3:arn" = aws_s3_bucket.terraform_state.arn
          }
        }
      },
      {
        Sid    = "ReadWorkloadKeyMetadata"
        Effect = "Allow"
        Action = [
          "kms:DescribeKey",
          "kms:GetKeyPolicy",
          "kms:GetKeyRotationStatus",
          "kms:ListResourceTags",
        ]
        Resource = aws_kms_key.workload.arn
      },
      {
        Sid      = "ListKeyAliases"
        Effect   = "Allow"
        Action   = "kms:ListAliases"
        Resource = "*"
      },
      {
        Sid    = "ReadWorkloadRoles"
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:GetRolePolicy",
          "iam:ListAttachedRolePolicies",
          "iam:ListInstanceProfilesForRole",
          "iam:ListRolePolicies",
        ]
        Resource = [
          aws_iam_role.lambda.arn,
          "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${local.github_plan_role_name}",
          "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${local.github_deploy_role_name}",
        ]
      },
      {
        Sid    = "ReadLambdaManagedPolicies"
        Effect = "Allow"
        Action = ["iam:GetPolicy", "iam:GetPolicyVersion"]
        Resource = [
          "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
          "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole",
        ]
      },
      {
        Sid    = "ReadLambdaMetadata"
        Effect = "Allow"
        Action = [
          "lambda:GetFunction",
          "lambda:GetFunctionCodeSigningConfig",
          "lambda:GetFunctionConcurrency",
          "lambda:GetFunctionConfiguration",
          "lambda:GetPolicy",
          "lambda:ListTags",
          "lambda:ListVersionsByFunction",
        ]
        Resource = aws_lambda_function.intake.arn
      },
      {
        Sid      = "ReadTableMetadata"
        Effect   = "Allow"
        Action   = ["dynamodb:DescribeContinuousBackups", "dynamodb:DescribeTable", "dynamodb:DescribeTimeToLive", "dynamodb:ListTagsOfResource"]
        Resource = aws_dynamodb_table.intake.arn
      },
      {
        Sid      = "ReadQueueMetadata"
        Effect   = "Allow"
        Action   = ["sqs:GetQueueAttributes", "sqs:GetQueueUrl", "sqs:ListQueueTags"]
        Resource = aws_sqs_queue.lambda_dlq.arn
      },
      {
        Sid      = "ReadLogGroupTags"
        Effect   = "Allow"
        Action   = ["logs:ListTagsForResource", "logs:ListTagsLogGroup"]
        Resource = [aws_cloudwatch_log_group.api_access.arn, "${aws_cloudwatch_log_group.api_access.arn}:*"]
      },
    ]
  })
}
