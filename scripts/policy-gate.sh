#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLAN_JSON=""
RESULTS_JSON=""
NAMESPACES=(
  compliance.hipaa.api_audit
  compliance.hipaa.encryption_at_rest
  compliance.hipaa.lambda_boundary
  compliance.hipaa.lambda_resilience
  compliance.hipaa.s3_transport
  compliance.hipaa.s3_versioning
)

while [[ $# -gt 0 ]]; do
  case "$1" in
    --plan)
      PLAN_JSON="${2:?--plan requires a path}"
      shift 2
      ;;
    --results)
      RESULTS_JSON="${2:?--results requires a path}"
      shift 2
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

if [[ -z "$PLAN_JSON" || -z "$RESULTS_JSON" ]]; then
  echo "Usage: $0 --plan <terraform-plan.json> --results <conftest-results.json>" >&2
  exit 2
fi

if [[ ! -f "$PLAN_JSON" ]]; then
  echo "Terraform plan JSON does not exist: $PLAN_JSON" >&2
  exit 2
fi

mkdir -p "$(dirname "$RESULTS_JSON")"
namespace_args=()
for namespace in "${NAMESPACES[@]}"; do
  namespace_args+=(--namespace "$namespace")
done

if conftest test \
  --policy "$ROOT_DIR/policies" \
  "${namespace_args[@]}" \
  --output json \
  "$PLAN_JSON" >"$RESULTS_JSON"; then
  if ! jq -e --arg namespaces "$(printf '%s\n' "${NAMESPACES[@]}")" '
    ($namespaces | split("\n") | map(select(length > 0))) as $required |
    . as $results |
    all($required[]; . as $namespace |
      any($results[]; .namespace == $namespace and (.successes // 0) > 0))
  ' "$RESULTS_JSON" >/dev/null; then
    echo "policy-gate: FAIL: one or more required namespaces had no successful checks" >&2
    exit 1
  fi
else
  status=$?
  cat "$RESULTS_JSON" >&2
  echo "policy-gate: FAIL" >&2
  exit "$status"
fi
echo "policy-gate: PASS"
