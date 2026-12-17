package compliance.hipaa_s3_transport_test

import rego.v1
import data.compliance.hipaa.s3_transport

compliant_input := {"configuration": {"root_module": {"resources": [
	{"address": "aws_s3_bucket_policy.uploads", "expressions": {
		"bucket": {"references": ["aws_s3_bucket.uploads.id"]},
		"policy": {"references": ["data.aws_iam_policy_document.uploads.json"]}
	}},
	{"address": "data.aws_iam_policy_document.uploads", "expressions": {
		"statement": [{
			"actions": {"constant_value": ["s3:*"]},
			"condition": [{
				"test": {"constant_value": "Bool"},
				"variable": {"constant_value": "aws:SecureTransport"},
				"values": {"constant_value": ["false"]}
			}],
			"effect": {"constant_value": "Deny"},
			"principals": [{"type": {"constant_value": "*"}, "identifiers": {"constant_value": ["*"]}}],
			"resources": {"references": ["aws_s3_bucket.uploads.arn"]}
		}]
	}}
]}}}

noncompliant_input := {"configuration": {"root_module": {"resources": [
	{"address": "aws_s3_bucket_policy.uploads", "expressions": {
		"bucket": {"references": ["aws_s3_bucket.uploads.id"]},
		"policy": {"references": ["local.unsecured_policy"]}
	}},
	{"address": "data.aws_iam_policy_document.uploads", "expressions": {
		"statement": [{
			"actions": {"constant_value": ["s3:*"]},
			"condition": [{
				"test": {"constant_value": "Bool"},
				"variable": {"constant_value": "aws:SecureTransport"},
				"values": {"constant_value": ["true"]}
			}],
			"effect": {"constant_value": "Allow"},
			"principals": [{"type": {"constant_value": "*"}, "identifiers": {"constant_value": ["*"]}}],
			"resources": {"references": ["aws_s3_bucket.uploads.arn"]}
		}]
	}}
]}}}

test_compliant_passes if { count(s3_transport.deny) == 0 with input as compliant_input }

test_noncompliant_fails if {
	some msg in s3_transport.deny with input as noncompliant_input
	contains(msg, "164.312(e)(1)")
}
