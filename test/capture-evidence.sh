#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

cat >"$WORK_DIR/plan.json" <<'EOF'
{
  "resource_changes": [
    {"change":{"actions":["no-op"],"before":{"secret":"SYNTHETIC_SECRET_MARKER"}}},
    {"change":{"actions":["update"],"after":{"password":"SYNTHETIC_SECRET_MARKER"}}}
  ],
  "prior_state":{"values":{"secret":"SYNTHETIC_SECRET_MARKER"}},
  "configuration":{"sensitive":"SYNTHETIC_SECRET_MARKER"}
}
EOF
cat >"$WORK_DIR/policy.json" <<'EOF'
[
  {"namespace":"compliance.hipaa.api_audit","successes":1,"warnings":[{"msg":"SYNTHETIC_SECRET_MARKER"}]},
  {"namespace":"compliance.hipaa.encryption_at_rest","successes":2},
  {"namespace":"compliance.hipaa.lambda_boundary","successes":1},
  {"namespace":"compliance.hipaa.lambda_resilience","successes":1},
  {"namespace":"compliance.hipaa.s3_transport","successes":1},
  {"namespace":"compliance.hipaa.s3_versioning","successes":1}
]
EOF
cat >"$WORK_DIR/verification.json" <<'EOF'
{
  "checks": {
    "uploads_encryption":{"ServerSideEncryptionConfiguration":{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"aws:kms"}}]}},
    "uploads_versioning":{"Status":"Enabled"},
    "dynamodb_encryption":{"Status":"ENABLED","SSEType":"KMS","KMSMasterKeyArn":"key"},
    "lambda_configuration":{
      "VpcConfig":{"SubnetIds":["subnet"],"SecurityGroupIds":["sg"]},
      "TracingConfig":{"Mode":"Active"},
      "DeadLetterConfig":{"TargetArn":"queue"},
      "Environment":{"Variables":{"PASSWORD":"SYNTHETIC_SECRET_MARKER"}}
    },
    "lambda_concurrency":{"ReservedConcurrentExecutions":10},
    "api_stage":{"AccessLogSettings":{"DestinationArn":"log"},"DefaultRouteSettings":{"ThrottlingBurstLimit":100,"ThrottlingRateLimit":50}},
    "evidence_object_lock":{"ObjectLockConfiguration":{"Rule":{"DefaultRetention":{"Mode":"GOVERNANCE","Days":30}}}},
    "cloudtrail_status":{"IsLogging":true},
    "kms_rotation":{"KeyRotationEnabled":true}
  }
}
EOF

capture() {
  "$ROOT_DIR/scripts/capture-evidence.sh" \
    --plan "$1" --policy-results "$2" --deployment-verification "$3" \
    --run-id 123 --commit 0123456789abcdef0123456789abcdef01234567 --output-dir "$4"
}

capture "$WORK_DIR/plan.json" "$WORK_DIR/policy.json" \
  "$WORK_DIR/verification.json" "$WORK_DIR/output"
BUNDLE="$WORK_DIR/output/evidence-123-0123456789abcdef0123456789abcdef01234567.tar.gz"
test "$(sha256sum "$BUNDLE" | awk '{print $1}')" = "$(<"$BUNDLE.sha256")"
mkdir "$WORK_DIR/unpacked"
tar -xzf "$BUNDLE" -C "$WORK_DIR/unpacked"
(cd "$WORK_DIR/unpacked/evidence" && sha256sum --check manifest.sha256)
if grep -R -F 'SYNTHETIC_SECRET_MARKER' "$WORK_DIR/unpacked"; then
  echo "Sensitive input leaked into the evidence bundle" >&2
  exit 1
fi
jq -e --arg sha "$(sha256sum "$WORK_DIR/plan.json" | awk '{print $1}')" '
  .plan_sha256 == $sha and .resource_actions == [
    {"actions":["no-op"],"count":1},
    {"actions":["update"],"count":1}
  ]
' "$WORK_DIR/unpacked/evidence/terraform-plan-summary.json" >/dev/null
jq -e 'length == 6 and .[0].warning_count == 1' \
  "$WORK_DIR/unpacked/evidence/policy-results.json" >/dev/null
jq -e '.checks | length == 12 and all(.[]; . == true)' \
  "$WORK_DIR/unpacked/evidence/deployment-verification.json" >/dev/null

jq '.resource_changes[0].change.actions = ["SYNTHETIC_SECRET_MARKER"]' \
  "$WORK_DIR/plan.json" >"$WORK_DIR/invalid-plan.json"
jq '.[0].successes = 0' "$WORK_DIR/policy.json" >"$WORK_DIR/invalid-policy.json"
jq 'del(.[-1])' "$WORK_DIR/policy.json" >"$WORK_DIR/missing-policy.json"
jq '.checks.lambda_configuration.TracingConfig.Mode = "PassThrough"' \
  "$WORK_DIR/verification.json" >"$WORK_DIR/invalid-verification.json"

for case_name in plan policy missing-policy verification; do
  plan="$WORK_DIR/plan.json"
  policy="$WORK_DIR/policy.json"
  verification="$WORK_DIR/verification.json"
  case "$case_name" in
    plan) plan="$WORK_DIR/invalid-plan.json" ;;
    policy) policy="$WORK_DIR/invalid-policy.json" ;;
    missing-policy) policy="$WORK_DIR/missing-policy.json" ;;
    verification) verification="$WORK_DIR/invalid-verification.json" ;;
  esac
  if capture "$plan" "$policy" "$verification" "$WORK_DIR/invalid-$case_name" \
    >"$WORK_DIR/error.log" 2>&1; then
    echo "Expected evidence capture to reject invalid $case_name" >&2
    exit 1
  fi
  test ! -e "$WORK_DIR/invalid-$case_name/evidence-123-0123456789abcdef0123456789abcdef01234567.tar.gz"
done
if "$ROOT_DIR/scripts/capture-evidence.sh" \
  --plan "$WORK_DIR/plan.json" --policy-results "$WORK_DIR/policy.json" \
  --deployment-verification "$WORK_DIR/verification.json" \
  --run-id SYNTHETIC_SECRET_MARKER --commit abc123 --output-dir "$WORK_DIR/invalid-metadata" \
  >"$WORK_DIR/error.log" 2>&1; then
  echo "Expected evidence capture to reject invalid run metadata" >&2
  exit 1
fi
test ! -e "$WORK_DIR/invalid-metadata"
echo "capture-evidence tests: PASS"
