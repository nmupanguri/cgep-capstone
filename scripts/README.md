# Pipeline scripts and setup

## Required GitHub repository variables

Configure these variables before enabling the workflow:

- `AWS_PLAN_ROLE_ARN`: read-only role used by pull-request plans.
- `AWS_APPLY_ROLE_ARN`: deployment role trusted only for the protected `production` environment.
- `TF_STATE_BUCKET`: the name of the versioned, KMS-encrypted Terraform state bucket.
- `TF_STATE_KMS_KEY_ARN`: the customer-managed KMS key ARN used to encrypt Terraform state.
- `EVIDENCE_VAULT`: the name of the S3 Object Lock evidence bucket.

The AWS roles must trust GitHub Actions OIDC. The plan role needs read access to
the managed services and state plus permission to create/remove the S3 lock
file. Both roles also need permission to use the state KMS key. The deployment
role needs narrowly scoped permissions to update this
workload, access its state lock, and write evidence to the evidence vault.
Do not use long-lived AWS access keys or broad administrator permissions.

The plan role in `terraform/github-plan-role.tf` reuses the existing GitHub OIDC
provider and trusts this repository's immutable owner and repository IDs for
pull-request jobs only. It can read the sensitive Terraform state and
account-wide regional infrastructure metadata, and can write only the state
lock object. Do not run untrusted pull-request code with this role. The role
does not grant access to workload S3 objects or DynamoDB table items.
After deployment, set `AWS_PLAN_ROLE_ARN` to the `github_plan_role_arn` output.

The initial deployment role in `terraform/github-deploy-role.tf` trusts only
jobs using this repository's `production` environment. In addition to the plan
role's read and locking access, it can write Terraform state and upload evidence
under the vault's `runs/` prefix. It cannot change workload infrastructure.
This supports a no-change apply to demonstrate the pipeline; infrastructure
changes require separately reviewed role permissions before the apply can
succeed. After deployment, set `AWS_APPLY_ROLE_ARN` to the
`github_apply_role_arn` output.

The Lambda archive uses a fixed `0644` file mode so source-file permissions do
not cause its package hash to differ between local and GitHub runners.

Protect the GitHub `production` environment with required reviewers. The deploy
job pauses at that environment before it receives deployment credentials or
runs Terraform.

The Terraform S3 backend uses native lock files and requires Terraform 1.10 or
newer. The state bucket must exist before the backend can initialize. Bootstrap
the infrastructure from a trusted local copy with the S3 backend block removed,
after reviewing the plan and obtaining deployment approval. Preserve that local
state securely, then migrate it into the state bucket using the configured S3
backend. Do not commit or upload local state as pipeline evidence. Set the
resulting bucket name as `TF_STATE_BUCKET` and the workload key ARN as
`TF_STATE_KMS_KEY_ARN`. Always provide both `bucket` and `kms_key_id` backend
configuration values to `terraform init`: `encrypt = true` alone causes the S3
backend to request S3-managed AES256 encryption rather than the customer key.

## Evidence and verification

`policy-gate.sh` runs each HIPAA Conftest namespace and fails the workflow on a
policy denial or a namespace with no successful checks. Run its regression
checks with `bash test/policy-gate.sh`. `verify-deployment.sh` reads live AWS
configuration after apply and emits a verification record. It checks API access
logging and throttling,
but does not verify WAF protection; see the [known gap](../README.md#known-gap-api-web-application-firewall).
Lambda reserved concurrency is verified separately using `get-function-concurrency`.
Run its local regression checks with `bash test/verify-deployment.sh`.
`capture-evidence.sh` packages an allowlisted plan-action summary and digest,
policy outcome counts, selected deployment-check results, and checksums. It
does not package the raw plan or the full deployment-verification record: a
Terraform plan can contain prior state and sensitive values, and Lambda
configuration can contain environment variables. These raw inputs still exist
temporarily on the runner. Run the minimization tests with
`bash test/capture-evidence.sh`.

The plan digest can identify the original plan if it is separately available;
the summary cannot reconstruct the plan or rerun the policy checks. The workflow
signs the bundle with keyless Cosign and uploads the bundle plus signature and
SHA-256 sidecars to the Object Lock-enabled vault. When adding a HIPAA policy,
update the required namespace lists in both `policy-gate.sh` and
`capture-evidence.sh`.

`verify-evidence.sh <bucket> <run-id> <commit-sha>` verifies the downloaded
bundle hash, GitHub OIDC signature identity, and active GOVERNANCE retention.
This proves integrity, origin, and retention of the evidence package; it does
not independently prove HIPAA compliance.
