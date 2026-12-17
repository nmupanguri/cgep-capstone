package compliance.hipaa_lambda_boundary_test

import rego.v1
import data.compliance.hipaa.lambda_boundary

compliant_input := {"configuration": {"root_module": {"resources": [
	{"address": "aws_lambda_function.intake", "expressions": {
		"vpc_config": [{"subnet_ids": {"references": ["aws_subnet.private"]},
			"security_group_ids": {"references": ["aws_security_group.lambda.id"]}}]
	}}
]}}}

noncompliant_input := {"configuration": {"root_module": {"resources": [
	{"address": "aws_lambda_function.intake", "expressions": {"vpc_config": []}}
]}}}

test_compliant_passes if { count(lambda_boundary.deny) == 0 with input as compliant_input }

test_noncompliant_fails if {
	some msg in lambda_boundary.deny with input as noncompliant_input
	contains(msg, "164.312(e)(1)")
}
