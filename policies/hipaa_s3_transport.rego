# METADATA
# title: HIPAA transmission security for S3 uploads
# description: "The PHI uploads bucket must have an explicit policy denying non-TLS requests."
# custom:
#   framework: hipaa
#   controls:
#     - "164.312(e)(1)"
#   severity: high
#   remediation: "Add an aws:SecureTransport=false deny statement to the uploads bucket policy."
package compliance.hipaa.s3_transport

import rego.v1

deny contains msg if {
	not uploads_policy_enforces_tls
	msg := "[HIPAA 164.312(e)(1)] aws_s3_bucket.uploads must deny non-TLS requests with aws:SecureTransport."
}

uploads_policy_enforces_tls if {
	bucket_policy := configured_resource("aws_s3_bucket_policy.uploads")
	"aws_s3_bucket.uploads.id" in bucket_policy.expressions.bucket.references
	"data.aws_iam_policy_document.uploads.json" in bucket_policy.expressions.policy.references
	document := configured_resource("data.aws_iam_policy_document.uploads")
	some statement in document.expressions.statement
	statement.effect.constant_value == "Deny"
	"s3:*" in statement.actions.constant_value
	some principal in statement.principals
	principal.type.constant_value == "*"
	"*" in principal.identifiers.constant_value
	"aws_s3_bucket.uploads.arn" in statement.resources.references
	some condition in statement.condition
	condition.test.constant_value == "Bool"
	condition.variable.constant_value == "aws:SecureTransport"
	"false" in condition.values.constant_value
}

configured_resource(address) := resource if {
	some resource in input.configuration.root_module.resources
	resource.address == address
}
