#!/usr/bin/env bash
set -euo pipefail

PLAN_JSON=""
POLICY_RESULTS=""
DEPLOYMENT_VERIFICATION=""
RUN_ID=""
COMMIT_SHA=""
OUTPUT_DIR=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --plan) PLAN_JSON="${2:?--plan requires a path}"; shift 2 ;;
    --policy-results) POLICY_RESULTS="${2:?--policy-results requires a path}"; shift 2 ;;
    --deployment-verification) DEPLOYMENT_VERIFICATION="${2:?--deployment-verification requires a path}"; shift 2 ;;
    --run-id) RUN_ID="${2:?--run-id requires a value}"; shift 2 ;;
    --commit) COMMIT_SHA="${2:?--commit requires a value}"; shift 2 ;;
    --output-dir) OUTPUT_DIR="${2:?--output-dir requires a path}"; shift 2 ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

if [[ -z "$PLAN_JSON" || -z "$POLICY_RESULTS" || -z "$DEPLOYMENT_VERIFICATION" ||
      -z "$RUN_ID" || -z "$COMMIT_SHA" || -z "$OUTPUT_DIR" ]]; then
  echo "Usage: $0 --plan <plan.json> --policy-results <results.json> --deployment-verification <verification.json> --run-id <id> --commit <sha> --output-dir <dir>" >&2
  exit 2
fi

if [[ ! "$RUN_ID" =~ ^[0-9]+$ || ! "$COMMIT_SHA" =~ ^[a-fA-F0-9]{40}$ ]]; then
  echo "Evidence requires a numeric run ID and a full 40-character commit SHA." >&2
  exit 2
fi

for input_file in "$PLAN_JSON" "$POLICY_RESULTS" "$DEPLOYMENT_VERIFICATION"; do
  if [[ ! -f "$input_file" ]]; then
    echo "Evidence input does not exist: $input_file" >&2
    exit 2
  fi
done

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
mkdir -p "$WORK_DIR/evidence"

PLAN_SHA256="$(sha256sum "$PLAN_JSON" | awk '{print $1}')"
jq -e --arg sha256 "$PLAN_SHA256" '
  if (.resource_changes | type) != "array" then
    error("plan must contain resource_changes")
  else
    [.resource_changes[].change.actions |
      if type == "array" and length > 0 and
        all(.[]; . == "no-op" or . == "create" or . == "read" or
          . == "update" or . == "delete" or . == "forget") then .
      else error("invalid plan actions") end
    ] | {
      plan_sha256: $sha256,
      resource_actions: (group_by(.) | map({actions: .[0], count: length}))
    }
  end
' "$PLAN_JSON" >"$WORK_DIR/evidence/terraform-plan-summary.json"

jq -e '
  [
    "compliance.hipaa.api_audit",
    "compliance.hipaa.encryption_at_rest",
    "compliance.hipaa.lambda_boundary",
    "compliance.hipaa.lambda_resilience",
    "compliance.hipaa.s3_transport",
    "compliance.hipaa.s3_versioning"
  ] as $required |
  if type != "array" then error("policy results must be an array")
  elif ([.[].namespace] | sort) != $required then
    error("policy results must contain all required namespaces")
  elif any(.[]; (.successes | type) != "number" or .successes < 1 or
    ((.failures // []) | type) != "array" or
    ((.failures // []) | length) != 0 or
    ((.warnings // []) | type) != "array" or
    ((.exceptions // []) | type) != "array") then
    error("policy results must contain successful checks and no failures")
  else
    map({
      namespace,
      successful_checks: .successes,
      warning_count: ((.warnings // []) | length),
      exception_count: ((.exceptions // []) | length)
    })
  end
' "$POLICY_RESULTS" >"$WORK_DIR/evidence/policy-results.json"

jq -e '
  .checks as $c |
  {
    uploads_kms_encryption: any($c.uploads_encryption.ServerSideEncryptionConfiguration.Rules[];
      .ApplyServerSideEncryptionByDefault.SSEAlgorithm == "aws:kms"),
    uploads_versioning: ($c.uploads_versioning.Status == "Enabled"),
    dynamodb_kms_encryption: ($c.dynamodb_encryption.Status == "ENABLED" and
      $c.dynamodb_encryption.SSEType == "KMS" and
      ($c.dynamodb_encryption.KMSMasterKeyArn | type) == "string" and
      ($c.dynamodb_encryption.KMSMasterKeyArn | length) > 0),
    lambda_vpc: (($c.lambda_configuration.VpcConfig.SubnetIds | type) == "array" and
      ($c.lambda_configuration.VpcConfig.SubnetIds | length) > 0 and
      ($c.lambda_configuration.VpcConfig.SecurityGroupIds | type) == "array" and
      ($c.lambda_configuration.VpcConfig.SecurityGroupIds | length) > 0),
    lambda_tracing: ($c.lambda_configuration.TracingConfig.Mode == "Active"),
    lambda_dead_letter_queue: (($c.lambda_configuration.DeadLetterConfig.TargetArn | type) == "string" and
      ($c.lambda_configuration.DeadLetterConfig.TargetArn | length) > 0),
    lambda_concurrency: (($c.lambda_concurrency.ReservedConcurrentExecutions | type) == "number" and
      $c.lambda_concurrency.ReservedConcurrentExecutions > 0),
    api_access_logging: (($c.api_stage.AccessLogSettings.DestinationArn | type) == "string" and
      ($c.api_stage.AccessLogSettings.DestinationArn | length) > 0),
    api_throttling: (($c.api_stage.DefaultRouteSettings.ThrottlingBurstLimit | type) == "number" and
      ($c.api_stage.DefaultRouteSettings.ThrottlingRateLimit | type) == "number" and
      $c.api_stage.DefaultRouteSettings.ThrottlingBurstLimit > 0 and
      $c.api_stage.DefaultRouteSettings.ThrottlingRateLimit > 0),
    evidence_governance_retention: ($c.evidence_object_lock.ObjectLockConfiguration.Rule.DefaultRetention.Mode == "GOVERNANCE" and
      ($c.evidence_object_lock.ObjectLockConfiguration.Rule.DefaultRetention.Days | type) == "number" and
      $c.evidence_object_lock.ObjectLockConfiguration.Rule.DefaultRetention.Days > 0),
    cloudtrail_logging: ($c.cloudtrail_status.IsLogging == true),
    kms_rotation: ($c.kms_rotation.KeyRotationEnabled == true)
  } as $checks |
  if all($checks[]; . == true) then {checks: $checks}
  else error("deployment verification is incomplete or failed") end
' "$DEPLOYMENT_VERIFICATION" >"$WORK_DIR/evidence/deployment-verification.json"

jq -n \
  --arg run_id "$RUN_ID" \
  --arg commit "$COMMIT_SHA" \
  --arg captured_at_utc "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  '{run_id: $run_id, commit: $commit, captured_at_utc: $captured_at_utc}' \
  >"$WORK_DIR/evidence/metadata.json"

(cd "$WORK_DIR/evidence" && sha256sum ./*.json > manifest.sha256)

mkdir -p "$OUTPUT_DIR"
BUNDLE="$OUTPUT_DIR/evidence-${RUN_ID}-${COMMIT_SHA}.tar.gz"
tar -czf "$BUNDLE" -C "$WORK_DIR" evidence
sha256sum "$BUNDLE" | awk '{print $1}' >"${BUNDLE}.sha256"

echo "Evidence bundle created: $BUNDLE"
