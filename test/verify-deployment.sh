#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

cat >"$WORK_DIR/terraform" <<'EOF'
#!/usr/bin/env bash
echo "test-resource"
EOF

cat >"$WORK_DIR/aws" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "s3api get-bucket-encryption")
    echo '{"ServerSideEncryptionConfiguration":{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"aws:kms"}}]}}'
    ;;
  "s3api get-bucket-versioning")
    echo '{"Status":"Enabled"}'
    ;;
  "s3api get-bucket-policy")
    echo '{"Statement":[{"Effect":"Deny","Condition":{"Bool":{"aws:SecureTransport":"false"}}}]}'
    ;;
  "dynamodb describe-table")
    echo '{"Status":"ENABLED","SSEType":"KMS","KMSMasterKeyArn":"test-key"}'
    ;;
  "lambda get-function-configuration")
    echo '{"VpcConfig":{"SubnetIds":["subnet"],"SecurityGroupIds":["sg"]},"TracingConfig":{"Mode":"Active"},"DeadLetterConfig":{"TargetArn":"queue"}}'
    ;;
  "lambda get-function-concurrency")
    printf '{"ReservedConcurrentExecutions":%s}\n' "${TEST_CONCURRENCY:?}"
    ;;
  "apigatewayv2 get-stage")
    echo '{"AccessLogSettings":{"DestinationArn":"log"},"DefaultRouteSettings":{"ThrottlingBurstLimit":100,"ThrottlingRateLimit":50}}'
    ;;
  "s3api get-object-lock-configuration")
    echo '{"ObjectLockConfiguration":{"Rule":{"DefaultRetention":{"Mode":"GOVERNANCE","Days":30}}}}'
    ;;
  "cloudtrail get-trail-status")
    echo '{"IsLogging":true}'
    ;;
  "kms get-key-rotation-status")
    echo '{"KeyRotationEnabled":true}'
    ;;
  *)
    echo "Unexpected AWS command: $1 $2" >&2
    exit 1
    ;;
esac
EOF
chmod +x "$WORK_DIR/terraform" "$WORK_DIR/aws"
export PATH="$WORK_DIR:$PATH" AWS_REGION=us-east-1

TEST_CONCURRENCY=10 "$ROOT_DIR/scripts/verify-deployment.sh" "$WORK_DIR/result.json"
jq -e '.checks.lambda_concurrency.ReservedConcurrentExecutions == 10' "$WORK_DIR/result.json" >/dev/null

for value in 0 null; do
  if TEST_CONCURRENCY="$value" "$ROOT_DIR/scripts/verify-deployment.sh" "$WORK_DIR/invalid-result.json" >"$WORK_DIR/invalid.log" 2>&1; then
    echo "Expected verification to reject reserved concurrency: $value" >&2
    exit 1
  fi
  grep -q 'Lambda reserved concurrency is missing or not positive' "$WORK_DIR/invalid.log"
  test ! -e "$WORK_DIR/invalid-result.json"
done
echo "verify-deployment concurrency tests: PASS"
