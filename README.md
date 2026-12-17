# Acme Health: GRC Engineering Capstone

This project governs a fictional Patient Intake API using the **HIPAA Security
Rule** as its primary framework. Terraform configures AWS infrastructure, Rego
policies check plans, GitHub Actions produces signed evidence, and OSCAL links
selected controls to resources and evidence. See [WRITEUP.md](WRITEUP.md) for
the design decisions, control coverage, and outstanding work.

This is a learning environment, not a HIPAA compliance determination or a
production-ready system. Use synthetic data only.

## Grader verification

From the repository root, with [OPA](https://www.openpolicyagent.org/docs/latest/#running-opa)
and `jq` installed:

```bash
opa test policies -v
bash test/policy-gate.sh
```

The first command runs compliant and non-compliant Rego fixtures. The second
tests that the gate rejects missing policy evaluations. These are local tests;
they do not verify deployed AWS controls. The
[policy guide](policies/README.md) explains the plan checks.

- [Passing integration PR #1](https://github.com/nmupanguri/cgep-capstone/pull/1)
  and [blocked negative PR #2](https://github.com/nmupanguri/cgep-capstone/pull/2)
  demonstrate the GitHub gate. PR #2 was closed without merging.
- The [OSCAL guide](oscal/README.md) explains catalog, profile, and component
  validation with Trestle. The catalog is project-authored, not an official
  HIPAA or NIST catalog; grader acceptance is unconfirmed.
- The [production run](https://github.com/nmupanguri/cgep-capstone/actions/runs/50156977447)
  completed its plan, policy check, apply, verification, signing, and upload.
  Its apply reported no infrastructure changes.

For verification without AWS access, use the [local evidence package](evidence/capstone/README.md)
from later run `50161259250`. Its instructions check the bundle's SHA-256 and
Cosign signature. Its unsigned retention observation is a point-in-time record,
not independent proof of current Object Lock retention. The OSCAL component
links to a different, earlier run; see the [OSCAL evidence guide](oscal/README.md#evidence).

To verify the earlier production run `50156977447` directly in AWS, install
AWS CLI, `jq`, and Cosign. The S3
objects are **private**: the assessor needs authorized access to read the
objects, use the KMS key, and read Object Lock retention. Access must be
arranged by the account owner; do not make the vault public.

```bash
AWS_DEFAULT_REGION=us-east-1 bash scripts/verify-evidence.sh \
  acme-health-intake-evidence-e7e9df04 50156977447 \
  e6e1511ebdb9194c36e2de7ef3181ef098b94456
```

The script checks the bundle hash, Cosign signature and GitHub OIDC identity,
and active GOVERNANCE retention. Retention for this bundle was verified until
January 16, 2027, 21:09 UTC; it must still be active when rechecked. A valid
signature proves integrity and origin, not control effectiveness or HIPAA
compliance. See [evidence setup and limitations](scripts/README.md#evidence-and-verification).

## Known gap: API web application firewall

GAP-08 is **partially addressed**: the HTTP API has access logging and
throttling, but no web application firewall (WAF). AWS does not support
attaching WAF directly to an API Gateway HTTP API. The incompatible
configuration was removed rather than claim protection that cannot work.
[AWS compares HTTP and REST API WAF support here](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-vs-rest.html).

Logging records requests and throttling limits request rates; neither filters
malicious requests as a WAF can. A future option is CloudFront with WAF and
separately tested protection against direct API bypass, subject to cost,
security review, and deployment approval.

## Operational safety

Deployed AWS resources and retained evidence can incur ongoing charges.
Terraform state and plans can contain sensitive data. Do not commit them, and
do not apply or destroy infrastructure without reviewing the plan and
obtaining approval. See [pipeline setup](scripts/README.md) for role, state,
and evidence details.

## License

MIT. The original starter is
[GRCEngClub/cgep-app-starter](https://github.com/GRCEngClub/cgep-app-starter).
