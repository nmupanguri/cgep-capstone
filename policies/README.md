# HIPAA policy suite

The policies evaluate Terraform plan JSON produced by `terraform show -json`.
Conftest passes that plan document to OPA, which denies plans that omit the
specific configuration resources and values listed below.

| Policy | Starter gap | HIPAA Security Rule reference |
|---|---|---|
| `hipaa_encryption_at_rest.rego` | GAP-01 and GAP-02 | 164.312(a)(2)(iv) |
| `hipaa_s3_transport.rego` | GAP-03 | 164.312(e)(1) |
| `hipaa_s3_versioning.rego` | GAP-04 | 164.308(a)(7) |
| `hipaa_lambda_boundary.rego` | GAP-05 | 164.312(e)(1) |
| `hipaa_lambda_resilience.rego` | GAP-06 | 164.308(a)(7) |
| `hipaa_api_audit.rego` | GAP-08 | 164.312(b) |

GAP-07 is remediated in Terraform by narrowing the Lambda role's data-store
actions. The policy suite currently concentrates on the six policies above.
The GAP-08 policy checks API access logging and throttling only; it does not
check for WAF protection. The WAF portion remains an open gap, as explained in
the [project README](../README.md#known-gap-api-web-application-firewall).

Each policy has a matching file under `tests/` with compliant and
non-compliant fixtures. Run the tests and check a saved plan with:

```bash
opa test policies -v
terraform -chdir=terraform plan -out=/tmp/capstone.tfplan
terraform -chdir=terraform show -json /tmp/capstone.tfplan > /tmp/capstone-plan.json
scripts/policy-gate.sh --plan /tmp/capstone-plan.json --results /tmp/capstone-policy-results.json
```

The gate selects each HIPAA namespace explicitly and fails if a required
namespace has no successful checks, avoiding an empty-policy pass.
The checks prove that the declared Terraform plan contains the expected
configuration. They do not prove that AWS has applied it or that a deployed
environment remains compliant; those require post-deployment verification and
ongoing monitoring.
