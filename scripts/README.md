# Pipeline scripts and setup

## Required GitHub repository variables

Configure these variables before enabling the workflow:

- `AWS_PLAN_ROLE_ARN`: read-only role used by pull-request plans.
- `AWS_APPLY_ROLE_ARN`: deployment role trusted only for the protected `production` environment.
- `TF_STATE_BUCKET`: the name of the versioned, KMS-encrypted Terraform state bucket.
- `EVIDENCE_VAULT`: the name of the S3 Object Lock evidence bucket.

The AWS roles must trust GitHub Actions OIDC. The plan role needs read access to
the managed services and state plus permission to create/remove the S3 lock
file. The deployment role needs narrowly scoped permissions to update this
workload, access its state lock, and write evidence to the evidence vault.
Do not use long-lived AWS access keys or broad administrator permissions.

Protect the GitHub `production` environment with required reviewers. The deploy
job pauses at that environment before it receives deployment credentials or
runs Terraform.

The Terraform S3 backend uses native lock files and requires Terraform 1.10 or
newer. The state bucket must exist before the backend can initialize. Bootstrap
the infrastructure from a trusted local copy with the S3 backend block removed,
after reviewing the plan and obtaining deployment approval. Preserve that local
state securely, then migrate it into the state bucket using the configured S3
backend. Do not commit or upload local state as pipeline evidence. Set the
resulting bucket name as `TF_STATE_BUCKET`.

## Evidence and verification

`policy-gate.sh` runs the HIPAA Conftest namespaces and fails the workflow on a
policy denial. `verify-deployment.sh` reads live AWS configuration after apply
and emits a verification record. It checks API access logging and throttling,
but does not verify WAF protection; see the [known gap](../README.md#known-gap-api-web-application-firewall).
`capture-evidence.sh` packages the plan,
policy results, deployment verification, and checksums; it deliberately does
not package Terraform state. The workflow signs the bundle with keyless Cosign
and uploads the bundle plus signature and SHA-256 sidecars to the Object
Lock-enabled vault.

`verify-evidence.sh <bucket> <run-id> <commit-sha>` verifies the downloaded
bundle hash, GitHub OIDC signature identity, and active GOVERNANCE retention.
This proves integrity, origin, and retention of the evidence package; it does
not independently prove HIPAA compliance.
