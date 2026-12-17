package compliance.hipaa_api_audit_test

import rego.v1
import data.compliance.hipaa.api_audit

compliant_input := {"planned_values": {"root_module": {"resources": [
	{"address": "aws_apigatewayv2_stage.default", "values": {
		"access_log_settings": [{"format": "{}"}],
		"default_route_settings": [{"throttling_burst_limit": 100, "throttling_rate_limit": 50}]
	}}
]}}}

missing_logging_input := {"planned_values": {"root_module": {"resources": [
	{"address": "aws_apigatewayv2_stage.default", "values": {
		"access_log_settings": [],
		"default_route_settings": [{"throttling_burst_limit": 100, "throttling_rate_limit": 50}]
	}}
]}}}

missing_throttling_input := {"planned_values": {"root_module": {"resources": [
	{"address": "aws_apigatewayv2_stage.default", "values": {
		"access_log_settings": [{"format": "{}"}],
		"default_route_settings": [{"throttling_burst_limit": 0, "throttling_rate_limit": 0}]
	}}
]}}}

test_compliant_passes if { count(api_audit.deny) == 0 with input as compliant_input }

test_missing_logging_fails if {
	some msg in api_audit.deny with input as missing_logging_input
	contains(msg, "164.312(b)")
}

test_missing_throttling_fails if {
	some msg in api_audit.deny with input as missing_throttling_input
	contains(msg, "164.312(b)")
}
