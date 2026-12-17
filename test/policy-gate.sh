#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

cat >"$WORK_DIR/conftest" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "${TEST_CASE:?}" in
  pass)
    printf '%s\n' '[
      {"namespace":"compliance.hipaa.api_audit","successes":1},
      {"namespace":"compliance.hipaa.encryption_at_rest","successes":2},
      {"namespace":"compliance.hipaa.lambda_boundary","successes":1},
      {"namespace":"compliance.hipaa.lambda_resilience","successes":1},
      {"namespace":"compliance.hipaa.s3_transport","successes":1},
      {"namespace":"compliance.hipaa.s3_versioning","successes":1}
    ]'
    ;;
  empty)
    printf '%s\n' '[{"namespace":"compliance.hipaa.*","successes":0}]'
    ;;
  missing)
    printf '%s\n' '[{"namespace":"compliance.hipaa.api_audit","successes":1}]'
    ;;
  error)
    printf '%s\n' '[]'
    exit 2
    ;;
esac
EOF
chmod +x "$WORK_DIR/conftest"
export PATH="$WORK_DIR:$PATH"
printf '{}\n' >"$WORK_DIR/plan.json"

TEST_CASE=pass "$ROOT_DIR/scripts/policy-gate.sh" \
  --plan "$WORK_DIR/plan.json" --results "$WORK_DIR/results.json"

for case_name in empty missing error; do
  if TEST_CASE="$case_name" "$ROOT_DIR/scripts/policy-gate.sh" \
    --plan "$WORK_DIR/plan.json" --results "$WORK_DIR/results.json" \
    >"$WORK_DIR/output.log" 2>&1; then
    echo "Expected the policy gate to reject: $case_name" >&2
    exit 1
  fi
  grep -q 'policy-gate: FAIL' "$WORK_DIR/output.log"
done
echo "policy-gate regression tests: PASS"
