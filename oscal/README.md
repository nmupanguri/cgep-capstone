# OSCAL: HIPAA control mapping

OSCAL is a structured way to connect security requirements to implementation
and evidence. This project uses three documents:

1. [Catalog](catalogs/hipaa-security-rule.json): four **project-authored
   paraphrases** of selected HIPAA Security Rule provisions. This is not an
   official HIPAA or NIST OSCAL catalog and is not the complete regulation.
   The regulatory citations and
   [NIST SP 800-66 Rev. 2](https://csrc.nist.gov/pubs/sp/800/66/r2/final)
   identify the authoritative sources to consult.
2. [Profile](profiles/cge-p-minimum.json): explicitly selects those four
   controls from the catalog.
3. [Component](components/acme-health-intake.json): maps the selected controls
   to Terraform resources and a signed pipeline evidence bundle. All four
   mappings are partial, not claims of complete HIPAA compliance.

The Lab 6.1 component informed the structure, but its NIST 800-53 mappings
were replaced with this workload's HIPAA mappings. Unlike the lab's local
`include-all` profile, this profile selects specific controls. The course
requires the component to cite the primary framework's catalog; because this
catalog is project-authored rather than an official publication, whether it
satisfies the grader's catalog interpretation remains uncertain.

## Validate and resolve locally

Install `compliance-trestle` in a Python environment, then from the repository
root run:

```bash
ROOT="$PWD"
WORK="$(mktemp -d)"
trestle init --local -tr "$WORK"
trestle import -f "$ROOT/oscal/catalogs/hipaa-security-rule.json" -o hipaa-security-rule -tr "$WORK"
trestle import -f "$ROOT/oscal/profiles/cge-p-minimum.json" -o cge-p-minimum -tr "$WORK"
trestle import -f "$ROOT/oscal/components/acme-health-intake.json" -o acme-health-intake -tr "$WORK"
trestle validate -a -tr "$WORK"
cp "$ROOT/oscal/catalogs/hipaa-security-rule.json" "$WORK/catalogs/hipaa-security-rule.json"
(
  cd "$WORK/profiles"
  trestle author profile-resolve -n cge-p-minimum -o cge-p-minimum-resolved -tr "$WORK"
)
```

Trestle uses its own workspace layout and resolves this relative catalog
reference from the current directory. The extra catalog copy preserves the
repository's relative link without modifying the profile. The resolved
catalog is in `$WORK/catalogs/cge-p-minimum-resolved/catalog.json`. Model
validation checks structure, not the truth or completeness of the claims.

## Evidence

The component links to the successful pipeline run `50138759634` at commit
`69002bbe540e19b9e8005be21ef721f8a531c475`. The private S3 URI requires
authorized S3 and KMS access; it is not a public download. Its minimized
bundle contains policy outcome counts, an action summary and digest of the
plan, and selected live deployment checks. It does not contain the raw plan,
reconstruct it, or independently verify the live S3 transport policy. Evidence
is a snapshot of that run, not proof of present-day configuration.

The [local evidence package](../evidence/capstone/README.md) provides
AWS-free signature and hash verification for later run `50161259250`. It is
not the object linked by the component and cannot independently verify current
retention of either object.

To check the linked evidence, with AWS credentials permitted to read the
objects, use the KMS key, and read retention, plus AWS CLI, `jq`, and Cosign:

```bash
AWS_DEFAULT_REGION=us-east-1 bash scripts/verify-evidence.sh \
  acme-health-intake-evidence-e7e9df04 50138759634 \
  69002bbe540e19b9e8005be21ef721f8a531c475
```

The script checks the bundle hash, its GitHub OIDC-backed Cosign signature,
and active GOVERNANCE retention. These checks support integrity, origin, and
retention, not the truth of every control claim or overall HIPAA compliance.
GOVERNANCE retention can be bypassed by appropriately privileged principals.

The API's WAF protection remains an open risk; access logging and throttling
are not substitutes. See the [known gap](../README.md#known-gap-api-web-application-firewall).
