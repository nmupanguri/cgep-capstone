# METADATA
# title: HIPAA audit controls for API Gateway
# description: "The intake API stage must emit access logs and enforce request throttling."
# custom:
#   framework: hipaa
#   controls:
#     - "164.312(b)"
#   severity: high
#   remediation: "Configure API Gateway access_log_settings and positive throttling limits."
package compliance.hipaa.api_audit

import rego.v1

deny contains msg if {
	not api_stage_is_audited
	msg := "[HIPAA 164.312(b)] aws_apigatewayv2_stage.default must have access logging and throttling."
}

api_stage_is_audited if {
	some resource in input.planned_values.root_module.resources
	resource.address == "aws_apigatewayv2_stage.default"
	count(resource.values.access_log_settings) == 1
	settings := resource.values.default_route_settings[0]
	settings.throttling_burst_limit > 0
	settings.throttling_rate_limit > 0
	some association in input.planned_values.root_module.resources
	association.address == "aws_wafv2_web_acl_association.api"
}
