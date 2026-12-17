# METADATA
# title: HIPAA contingency recovery support for Lambda
# description: "The intake Lambda must have bounded concurrency and a dead-letter queue for failure recovery."
# custom:
#   framework: hipaa
#   controls:
#     - "164.308(a)(7)"
#   severity: medium
#   remediation: "Configure reserved concurrency and dead_letter_config. X-Ray tracing is separately enabled in Terraform."
package compliance.hipaa.lambda_resilience

import rego.v1

deny contains msg if {
	not lambda_has_resilience
	msg := "[HIPAA 164.308(a)(7)] intake Lambda must define bounded concurrency and a dead-letter queue."
}

lambda_has_resilience if {
	some resource in input.planned_values.root_module.resources
	resource.address == "aws_lambda_function.intake"
	resource.values.reserved_concurrent_executions > 0
	config := configured_resource("aws_lambda_function.intake")
	some ref in config.expressions.dead_letter_config[0].target_arn.references
	startswith(ref, "aws_sqs_queue.")
}

configured_resource(address) := resource if {
	some resource in input.configuration.root_module.resources
	resource.address == address
}
