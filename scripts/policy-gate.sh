#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLAN_JSON=""
RESULTS_JSON=""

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
if conftest test \
  --policy "$ROOT_DIR/policies" \
  --namespace 'compliance.hipaa.*' \
  --output json \
  "$PLAN_JSON" >"$RESULTS_JSON"; then
  echo "policy-gate: PASS"
else
  cat "$RESULTS_JSON" >&2
  echo "policy-gate: FAIL" >&2
  exit 1
fi
