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

for input_file in "$PLAN_JSON" "$POLICY_RESULTS" "$DEPLOYMENT_VERIFICATION"; do
  if [[ ! -f "$input_file" ]]; then
    echo "Evidence input does not exist: $input_file" >&2
    exit 2
  fi
done

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
mkdir -p "$WORK_DIR/evidence"

cp -- "$PLAN_JSON" "$WORK_DIR/evidence/terraform-plan.json"
cp -- "$POLICY_RESULTS" "$WORK_DIR/evidence/policy-results.json"
cp -- "$DEPLOYMENT_VERIFICATION" "$WORK_DIR/evidence/deployment-verification.json"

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
