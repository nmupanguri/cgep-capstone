# Local capstone evidence

This package contains the original minimized evidence bundle from GitHub Actions
run `50161259250`, its SHA-256 digest and its Sigstore signature bundle. It also
contains a Lab 2.5-style receipt and a separately recorded S3 retention
observation. No AWS credentials are needed to verify the local bundle.

## Verify the bundle

Run these commands from this directory with `sha256sum` and Cosign installed.
Cosign v2.2.4 was used for the test. Cosign may require internet access to
obtain or refresh its trust and transparency materials.

```bash
B=evidence-50161259250-62334aa7a63ca22f22254acc70cd7224de30b8cc.tar.gz
test "$(sha256sum "$B" | awk '{print $1}')" = "$(cat "$B.sha256")" \
  && echo "SHA-256 matches" || { echo "SHA-256 mismatch" >&2; exit 1; }
cosign verify-blob \
  --bundle "$B.sigstore.json" \
  --certificate-identity-regexp '^https://github\.com/nmupanguri/cgep-capstone/\.github/workflows/grc-gate\.yml@refs/heads/main$' \
  --certificate-oidc-issuer 'https://token.actions.githubusercontent.com' \
  "$B"
```

The digest detects changes relative to the accompanying digest file. The
signature independently authenticates the bundle and its GitHub Actions
workflow identity. Neither proves that the underlying controls are compliant.

## Retention and scope

`retention-observation.json` records an AWS response for the exact bundle
version at the stated time. It is an **unsigned project-recorded observation**,
not independent proof of current retention. GOVERNANCE retention allows
authorized bypass; it is not equivalent to COMPLIANCE mode. Independently
confirming current retention requires access to the S3 object version or an
independently trusted attestation. This package alone does not satisfy a
requirement for a live, independent retention check.

The bundle contains summarized plan actions, policy outcomes, deployment
checks, metadata, and internal checksums; it does not contain the raw Terraform
plan or state. The summary cannot be used to rerun policy checks against the
original plan. The OSCAL component refers to a different, earlier run
`50138759634`; this package does not replace that linked evidence.

Only the specifically allowlisted files in this package are eligible for Git
tracking; other evidence files remain ignored. Review the package and its
infrastructure-identifying metadata before sharing it with a grader.
