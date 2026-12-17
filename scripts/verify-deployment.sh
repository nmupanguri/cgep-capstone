#!/usr/bin/env bash
set -euo pipefail

OUTPUT="${1:?Usage: verify-deployment.sh <output.json>}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REGION="${AWS_REGION:-us-east-1}"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

UPLOADS_BUCKET="$(terraform -chdir="$ROOT_DIR/terraform" output -raw uploads_bucket)"
EVIDENCE_BUCKET="$(terraform -chdir="$ROOT_DIR/terraform" output -raw evidence_bucket)"
INTAKE_TABLE="$(terraform -chdir="$ROOT_DIR/terraform" output -raw intake_table)"
LAMBDA_NAME="$(terraform -chdir="$ROOT_DIR/terraform" output -raw lambda_function_name)"
API_ID="$(terraform -chdir="$ROOT_DIR/terraform" output -raw api_id)"
TRAIL_NAME="$(terraform -chdir="$ROOT_DIR/terraform" output -raw cloudtrail_name)"
KMS_KEY_ARN="$(terraform -chdir="$ROOT_DIR/terraform" output -raw kms_key_arn)"

aws s3api get-bucket-encryption --bucket "$UPLOADS_BUCKET" >"$WORK_DIR/s3-encryption.json"
aws s3api get-bucket-versioning --bucket "$UPLOADS_BUCKET" >"$WORK_DIR/s3-versioning.json"
aws s3api get-bucket-policy --bucket "$UPLOADS_BUCKET" --query Policy --output text |
  jq -e '
    [.Statement[] | select(
      .Effect == "Deny" and
      .Condition.Bool["aws:SecureTransport"] == "false"
    )] | length > 0
  ' >/dev/null
aws dynamodb describe-table --table-name "$INTAKE_TABLE" --query Table.SSEDescription --output json \
  >"$WORK_DIR/dynamodb-encryption.json"
aws lambda get-function-configuration --function-name "$LAMBDA_NAME" \
  >"$WORK_DIR/lambda-configuration.json"
aws lambda get-function-concurrency --function-name "$LAMBDA_NAME" \
  >"$WORK_DIR/lambda-concurrency.json"
aws apigatewayv2 get-stage --api-id "$API_ID" --stage-name '$default' \
  >"$WORK_DIR/api-stage.json"
aws s3api get-object-lock-configuration --bucket "$EVIDENCE_BUCKET" \
  >"$WORK_DIR/evidence-object-lock.json"
aws cloudtrail get-trail-status --name "$TRAIL_NAME" \
  >"$WORK_DIR/cloudtrail-status.json"
aws kms get-key-rotation-status --key-id "$KMS_KEY_ARN" \
  >"$WORK_DIR/kms-rotation.json"

jq -e '
  any(.ServerSideEncryptionConfiguration.Rules[];
    .ApplyServerSideEncryptionByDefault.SSEAlgorithm == "aws:kms")
' "$WORK_DIR/s3-encryption.json" >/dev/null
jq -e '.Status == "Enabled"' "$WORK_DIR/s3-versioning.json" >/dev/null
jq -e '.Status == "ENABLED" and .SSEType == "KMS" and .KMSMasterKeyArn != null' \
  "$WORK_DIR/dynamodb-encryption.json" >/dev/null
jq -e '
  (.VpcConfig.SubnetIds | length > 0) and
  (.VpcConfig.SecurityGroupIds | length > 0) and
  .TracingConfig.Mode == "Active" and
  (.DeadLetterConfig.TargetArn | length > 0)
' "$WORK_DIR/lambda-configuration.json" >/dev/null
if ! jq -e '.ReservedConcurrentExecutions > 0' "$WORK_DIR/lambda-concurrency.json" >/dev/null; then
  echo "deployment-verification: Lambda reserved concurrency is missing or not positive" >&2
  exit 1
fi
jq -e '
  (.AccessLogSettings.DestinationArn | length > 0) and
  .DefaultRouteSettings.ThrottlingBurstLimit > 0 and
  .DefaultRouteSettings.ThrottlingRateLimit > 0
' "$WORK_DIR/api-stage.json" >/dev/null
jq -e '
  .ObjectLockConfiguration.Rule.DefaultRetention.Mode == "GOVERNANCE" and
  .ObjectLockConfiguration.Rule.DefaultRetention.Days > 0
' "$WORK_DIR/evidence-object-lock.json" >/dev/null
jq -e '.IsLogging == true' "$WORK_DIR/cloudtrail-status.json" >/dev/null
jq -e '.KeyRotationEnabled == true' "$WORK_DIR/kms-rotation.json" >/dev/null

mkdir -p "$(dirname "$OUTPUT")"
jq -n \
  --arg verified_at_utc "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --arg region "$REGION" \
  --slurpfile s3 "$WORK_DIR/s3-encryption.json" \
  --slurpfile versioning "$WORK_DIR/s3-versioning.json" \
  --slurpfile dynamodb "$WORK_DIR/dynamodb-encryption.json" \
  --slurpfile lambda "$WORK_DIR/lambda-configuration.json" \
  --slurpfile lambda_concurrency "$WORK_DIR/lambda-concurrency.json" \
  --slurpfile api "$WORK_DIR/api-stage.json" \
  --slurpfile object_lock "$WORK_DIR/evidence-object-lock.json" \
  --slurpfile cloudtrail "$WORK_DIR/cloudtrail-status.json" \
  --slurpfile kms "$WORK_DIR/kms-rotation.json" \
  '{
    verified_at_utc: $verified_at_utc,
    region: $region,
    checks: {
      uploads_encryption: $s3[0],
      uploads_versioning: $versioning[0],
      dynamodb_encryption: $dynamodb[0],
      lambda_configuration: $lambda[0],
      lambda_concurrency: $lambda_concurrency[0],
      api_stage: $api[0],
      evidence_object_lock: $object_lock[0],
      cloudtrail_status: $cloudtrail[0],
      kms_rotation: $kms[0]
    }
  }' >"$OUTPUT"

echo "deployment-verification: PASS ($OUTPUT)"
