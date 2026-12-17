# METADATA
# title: HIPAA encryption at rest for PHI stores
# description: "DynamoDB and S3 PHI stores must use a customer-managed KMS key."
# custom:
#   framework: hipaa
#   controls:
#     - "164.312(a)(2)(iv)"
#   severity: high
#   remediation: "Configure both PHI stores with a customer-managed KMS key."
package compliance.hipaa.encryption_at_rest

import rego.v1

deny contains msg if {
	not dynamodb_uses_cmk
	msg := "[HIPAA 164.312(a)(2)(iv)] aws_dynamodb_table.intake must use a customer-managed KMS key."
}

deny contains msg if {
	not uploads_use_cmk
	msg := "[HIPAA 164.312(a)(2)(iv)] aws_s3_bucket.uploads must use SSE-KMS with a customer-managed KMS key."
}

dynamodb_uses_cmk if {
	table := planned_resource("aws_dynamodb_table.intake")
	sse := table.values.server_side_encryption[_]
	sse.enabled == true
	config := configured_resource("aws_dynamodb_table.intake")
	some ref in config.expressions.server_side_encryption[0].kms_key_arn.references
	startswith(ref, "aws_kms_key.")
}

uploads_use_cmk if {
	encryption_resource := planned_resource("aws_s3_bucket_server_side_encryption_configuration.uploads")
	rule := encryption_resource.values.rule[0]
	encryption := rule.apply_server_side_encryption_by_default[0]
	encryption.sse_algorithm == "aws:kms"
	config := configured_resource("aws_s3_bucket_server_side_encryption_configuration.uploads")
	some ref in config.expressions.rule[0].apply_server_side_encryption_by_default[0].kms_master_key_id.references
	startswith(ref, "aws_kms_key.")
}

planned_resource(address) := resource if {
	some resource in input.planned_values.root_module.resources
	resource.address == address
}

configured_resource(address) := resource if {
	some resource in input.configuration.root_module.resources
	resource.address == address
}
