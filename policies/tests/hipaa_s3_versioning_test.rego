package compliance.hipaa_s3_versioning_test

import rego.v1
import data.compliance.hipaa.s3_versioning

compliant_input := {"planned_values": {"root_module": {"resources": [
	{"address": "aws_s3_bucket_versioning.uploads", "values": {
		"versioning_configuration": [{"status": "Enabled"}]
	}}
]}}}

noncompliant_input := {"planned_values": {"root_module": {"resources": [
	{"address": "aws_s3_bucket_versioning.uploads", "values": {
		"versioning_configuration": [{"status": "Suspended"}]
	}}
]}}}

test_compliant_passes if { count(s3_versioning.deny) == 0 with input as compliant_input }

test_noncompliant_fails if {
	some msg in s3_versioning.deny with input as noncompliant_input
	contains(msg, "164.308(a)(7)")
}
