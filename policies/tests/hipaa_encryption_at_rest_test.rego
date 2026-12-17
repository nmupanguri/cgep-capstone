package compliance.hipaa_encryption_at_rest_test

import rego.v1
import data.compliance.hipaa.encryption_at_rest

compliant_input := {
	"planned_values": {"root_module": {"resources": [
		{"address": "aws_dynamodb_table.intake", "values": {"server_side_encryption": [{"enabled": true}]}},
		{"address": "aws_s3_bucket_server_side_encryption_configuration.uploads", "values": {
			"rule": [{"apply_server_side_encryption_by_default": [{"sse_algorithm": "aws:kms"}]}]
		}}
	]}},
	"configuration": {"root_module": {"resources": [
		{"address": "aws_dynamodb_table.intake", "expressions": {
			"server_side_encryption": [{"kms_key_arn": {"references": ["aws_kms_key.workload.arn"]}}]
		}},
		{"address": "aws_s3_bucket_server_side_encryption_configuration.uploads", "expressions": {
			"rule": [{"apply_server_side_encryption_by_default": [{"kms_master_key_id": {"references": ["aws_kms_key.workload.arn"]}}]}]
		}}
	]}}
}

noncompliant_input := {
	"planned_values": {"root_module": {"resources": [
		{"address": "aws_dynamodb_table.intake", "values": {"server_side_encryption": []}},
		{"address": "aws_s3_bucket_server_side_encryption_configuration.uploads", "values": {
			"rule": [{"apply_server_side_encryption_by_default": [{"sse_algorithm": "AES256"}]}]
		}}
	]}},
	"configuration": {"root_module": {"resources": []}}
}

test_compliant_passes if { count(encryption_at_rest.deny) == 0 with input as compliant_input }

test_noncompliant_fails if {
	some msg in encryption_at_rest.deny with input as noncompliant_input
	contains(msg, "164.312(a)(2)(iv)")
}
