package compliance.hipaa_lambda_resilience_test

import rego.v1
import data.compliance.hipaa.lambda_resilience

compliant_input := {
	"planned_values": {"root_module": {"resources": [
	{"address": "aws_lambda_function.intake", "values": {
		"reserved_concurrent_executions": 10
	}}
]}},
	"configuration": {"root_module": {"resources": [
		{"address": "aws_lambda_function.intake", "expressions": {
			"dead_letter_config": [{"target_arn": {"references": ["aws_sqs_queue.lambda_dlq.arn"]}}]
		}}
	]}}
}

noncompliant_input := {
	"planned_values": {"root_module": {"resources": [
	{"address": "aws_lambda_function.intake", "values": {
		"reserved_concurrent_executions": -1
	}}
]}},
	"configuration": {"root_module": {"resources": [
		{"address": "aws_lambda_function.intake", "expressions": {"dead_letter_config": []}}
	]}}
}

test_compliant_passes if { count(lambda_resilience.deny) == 0 with input as compliant_input }

test_noncompliant_fails if {
	some msg in lambda_resilience.deny with input as noncompliant_input
	contains(msg, "164.308(a)(7)")
}
