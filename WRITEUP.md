# Acme Health: GRC Engineering Capstone

## Primary framework

The primary framework is the **HIPAA Security Rule**. The Patient Intake API
is a fictional telehealth workload intended to handle electronic protected
health information (ePHI), so HIPAA's safeguards are directly relevant. SOC 2
and CMMC also contain useful security requirements, but this project does not
claim to implement or assess either framework. This is a learning environment:
use synthetic data only. The controls below are partial technical support, not
a HIPAA compliance determination.

## System and control coverage

The starter API uses API Gateway, Lambda, DynamoDB, and an S3 uploads bucket.
Terraform retains the starter VPC and places Lambda in its existing private
subnets. The governance layer adds a customer-managed KMS key, a protected
evidence bucket, a CloudTrail management trail, policy checks, and an evidence
pipeline. The [starter gaps](GAPS.md) and [policy mapping](policies/README.md)
provide the starting point for the table below.

| Gap | HIPAA mapping | Implemented configuration and policy coverage | Important limit |
|---|---|---|---|
| GAP-01: uploads encryption | 164.312(a)(2)(iv) | S3 uploads use SSE-KMS with the workload key; the encryption policy checks the algorithm and a Terraform KMS-key reference. | Encryption at rest alone does not satisfy the full specification. |
| GAP-02: DynamoDB encryption | 164.312(a)(2)(iv) | The intake table uses a customer-managed KMS key; the same policy checks encryption and a KMS-key reference. | The check does not assess encryption of every system handling ePHI. |
| GAP-03: insecure S3 transport | 164.312(e)(1) | The uploads bucket policy denies requests with `aws:SecureTransport=false`; the transport policy checks the corresponding Terraform configuration. | This covers the uploads bucket, not every connection in the system. |
| GAP-04: no upload versioning | 164.308(a)(7) | Uploads versioning is enabled in Terraform and checked by policy. | Versioning can assist recovery but is not a complete backup or tested contingency plan. |
| GAP-05: Lambda outside the VPC | 164.312(e)(1) | Lambda references the starter's private subnets and dedicated security group; the boundary policy checks those references. | VPC placement alone does not establish encryption in transit or satisfy transmission security. |
| GAP-06: missing resilience features | 164.308(a)(7) | Terraform configures reserved concurrency, a dead-letter queue, and X-Ray tracing. Policy checks concurrency and the queue reference; deployment verification also checks tracing. | These are recovery and observability aids, not a complete contingency plan. The policy does not enforce tracing. |
| GAP-07: broad data-store permissions | 164.312(a)(1) | Lambda's inline workload policy narrows data-store actions to DynamoDB `PutItem` and S3 `PutObject`, plus specified KMS and queue actions. | No dedicated Rego policy checks this gap; attached AWS-managed policies also grant permissions. Access reviews remain necessary. |
| GAP-08: API audit and protection | 164.312(b) | API access logging and throttling are configured and checked by policy; CloudTrail records management events. | **WAF is not implemented.** Logging and throttling are not WAF substitutes, and logs alone do not prove review. |

Terraform declares the intended configuration; the policies examine a
Terraform plan before merge. Neither alone proves that the resources were
applied or remain effective. The post-apply script queries selected live
settings, but those point-in-time checks are not a full assessment. The
[OSCAL component](oscal/components/acme-health-intake.json) describes four
selected control areas as partial and links them to a signed evidence record.
Its [catalog](oscal/catalogs/hipaa-security-rule.json) is project-authored,
not an official HIPAA or NIST catalog; its acceptance by the grader is
uncertain. See the [OSCAL guide](oscal/README.md) for validation and limits.

## Design decisions

- **Region:** `us-east-1` keeps the learning deployment and pipeline
  consistent. This is an operational choice, not a conclusion that a
  particular region by itself meets any data-residency obligation.
- **Evidence retention:** The S3 vault is versioned, KMS-encrypted, and uses
  Object Lock in **GOVERNANCE** mode with a 30-day default. Governance mode
  deters ordinary deletion but authorized principals can bypass retention;
  COMPLIANCE mode would be stronger but less flexible for a short-lived lab.
- **One account:** Workload, state, and evidence are in the same AWS account.
  This is simpler and cheaper to manage than a separate evidence account, but
  account compromise has a larger potential impact on both system and
  evidence. A separate account with independently controlled access would
  improve separation of duties.
- **Manual production checkpoint:** A push to `main` starts the production
  workflow, but the `production` environment requires a reviewer before its
  job starts. It allows self-approval, so this is not independent review.
  After approval the job creates a fresh plan, checks it, and applies it
  without a second plan-specific approval. Drift can make that plan differ
  from the PR plan.
- **Terraform and policy:** Terraform defines the safeguards; six Rego
  policies check selected plan properties so that regressions can block a PR.
  GAP-07 is narrowed in Terraform but lacks a dedicated policy. The checks
  intentionally cover concrete resources, not the entire HIPAA rule.
- **Credentials and state:** GitHub Actions uses OIDC to obtain temporary AWS
  role credentials. The PR role can read sensitive Terraform state and
  infrastructure metadata and manage the state lock; untrusted PR code must
  not receive it. The deployment role additionally writes state and evidence
  but lacks workload mutation permissions, so future infrastructure changes
  need separately reviewed permissions. State is stored in a versioned,
  KMS-encrypted S3 backend, not committed to Git.

## Pipeline and evidence

The [GRC workflow](.github/workflows/grc-gate.yml) runs a Terraform plan and
Conftest policy gate on pull requests. The gate selects each policy namespace
explicitly and fails if a required namespace has no successful checks. Main
branch protection requires the PR check, including for administrators, but
requires no approving code review; administrators can still change
protection settings.

The [passing integration PR #1](https://github.com/nmupanguri/cgep-capstone/pull/1)
was merged. In [negative PR #2](https://github.com/nmupanguri/cgep-capstone/pull/2),
upload versioning was deliberately disabled: after correcting the gate's
namespace selection, the policy check failed and branch protection blocked
the PR. It was closed without merging. This demonstrates that specific
versioning regression, not every possible misconfiguration. The
[OSCAL PR #4](https://github.com/nmupanguri/cgep-capstone/pull/4) also passed
its gate before merge.

After an approved merge, the production job plans, checks policy, applies,
and queries selected deployed settings. It then generates a minimized bundle,
hashes it, signs it with keyless Cosign using the GitHub OIDC identity, and
uploads the bundle, hash, and signature to the Object Lock vault. It retains
the plan's action summary and digest, policy outcome counts, and selected
verification facts, not the raw plan or full Lambda configuration. A digest
can identify a separately retained original plan; it cannot reconstruct one
or rerun the policy checks. Raw inputs still exist temporarily on the runner.

Production [run 50153046312](https://github.com/nmupanguri/cgep-capstone/actions/runs/50153046312)
completed successfully for commit `69da85ae593911499800cca295ed40627809dadc`.
Its plan reported no changes and apply reported zero resources added, changed,
or destroyed. The resulting evidence bundle's SHA-256, GitHub OIDC-backed
Cosign signature, and active GOVERNANCE retention were independently
verified; retention was active until `2027-01-16T20:44:30.843Z` at that
check. This verifies integrity, origin, and retention, not whether the
underlying system is compliant or remains unchanged.

Local validation also passed 13 Rego tests, including non-compliant fixtures.
Trestle validated the catalog, profile, and component and resolved the four
selected controls; an intentionally malformed catalog without a UUID was
rejected. A synthetic intake request previously succeeded against the
deployed API. These tests demonstrate the cases exercised, not complete
security or continuous availability.

The OSCAL component links to the separately verified earlier
[run 50138759634](https://github.com/nmupanguri/cgep-capstone/actions/runs/50138759634).
Both bundles are private S3 objects: an assessor needs authorized S3 and KMS
access and retention-read permissions to reproduce verification. The
[verification script and setup](scripts/README.md#evidence-and-verification)
explain the command and its limits.

## Trade-offs and another sprint

1. Design and test a supported WAF architecture, including protection
   against bypassing it. Putting CloudFront and WAF before the HTTP API is a
   candidate, but adds cost and complexity and requires separate review and
   deployment approval.
2. Replace the local automation identity's temporary `AdministratorAccess`
   with reviewed least-privilege permissions. Expand the deployment role only
   for separately approved infrastructure changes.
3. Add independently reviewed production approvals, a plan-specific approval
   before apply, stronger protection for workflow and policy changes, and
   assessment of untrusted PR access to sensitive state.
4. Develop and exercise backup, recovery, log-review, and incident-response
   procedures; test control effectiveness rather than relying only on
   configuration. Consider additional live checks and monitoring for drift.
5. Improve separation of evidence custody, clarify the grader's catalog
   requirement, and arrange appropriate read-only evidence access without
   making protected objects public.

## What remains incomplete

The WAF portion of GAP-08 remains open; the system is not production-ready or
certified HIPAA compliant. Controls and OSCAL mappings are partial, with no
complete organizational risk analysis, tested contingency plan, ongoing
monitoring, or independent compliance assessment demonstrated here. The
project-authored catalog's grading acceptance is unconfirmed. The repository
defines its KMS and S3 resources in the root Terraform configuration rather
than the reusable module suggested in the companion guide. It still needs
concise grader-facing verification instructions and a final submission
review. Existing AWS resources and retained evidence may incur ongoing
charges; retention and safe teardown need separate consideration and approval.
