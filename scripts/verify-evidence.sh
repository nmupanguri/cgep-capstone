#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 3 ]]; then
  echo "Usage: $0 <evidence-bucket> <run-id> <commit-sha>" >&2
  exit 2
fi

BUCKET="$1"
RUN_ID="$2"
COMMIT_SHA="$3"
FILENAME="evidence-${RUN_ID}-${COMMIT_SHA}.tar.gz"
KEY_PREFIX="runs/${RUN_ID}"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

aws s3api get-object --bucket "$BUCKET" --key "${KEY_PREFIX}/${FILENAME}" \
  "$WORK_DIR/$FILENAME" >/dev/null
aws s3api get-object --bucket "$BUCKET" --key "${KEY_PREFIX}/${FILENAME}.sha256" \
  "$WORK_DIR/${FILENAME}.sha256" >/dev/null
aws s3api get-object --bucket "$BUCKET" --key "${KEY_PREFIX}/${FILENAME}.sigstore.json" \
  "$WORK_DIR/${FILENAME}.sigstore.json" >/dev/null

EXPECTED_SHA="$(<"$WORK_DIR/${FILENAME}.sha256")"
ACTUAL_SHA="$(sha256sum "$WORK_DIR/$FILENAME" | awk '{print $1}')"
if [[ "$EXPECTED_SHA" != "$ACTUAL_SHA" ]]; then
  echo "FAIL: evidence SHA-256 mismatch" >&2
  exit 1
fi
echo "SHA-256 integrity: verified"

cosign verify-blob \
  --bundle "$WORK_DIR/${FILENAME}.sigstore.json" \
  --certificate-identity-regexp '^https://github\.com/nmupanguri/cgep-capstone/\.github/workflows/grc-gate\.yml@refs/heads/main$' \
  --certificate-oidc-issuer 'https://token.actions.githubusercontent.com' \
  "$WORK_DIR/$FILENAME"
echo "Cosign signature and GitHub OIDC identity: verified"

RETENTION="$(aws s3api get-object-retention \
  --bucket "$BUCKET" \
  --key "${KEY_PREFIX}/${FILENAME}" \
  --query Retention \
  --output json)"
MODE="$(jq -r '.Mode' <<<"$RETENTION")"
RETAIN_UNTIL="$(jq -r '.RetainUntilDate' <<<"$RETENTION")"
if [[ "$MODE" != "GOVERNANCE" ]] || (( "$(date -u -d "$RETAIN_UNTIL" +%s)" <= "$(date -u +%s)" )); then
  echo "FAIL: expected active GOVERNANCE retention; got $MODE until $RETAIN_UNTIL" >&2
  exit 1
fi

echo "Object Lock retention: active until $RETAIN_UNTIL"
echo "CHAIN INTACT for run $RUN_ID"
