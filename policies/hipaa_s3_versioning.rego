# METADATA
# title: HIPAA contingency protection for S3 uploads
# description: "The PHI uploads bucket must have versioning enabled for recovery from overwrite or deletion."
# custom:
#   framework: hipaa
#   controls:
#     - "164.308(a)(7)"
#   severity: high
#   remediation: "Enable aws_s3_bucket_versioning for the uploads bucket."
package compliance.hipaa.s3_versioning

import rego.v1

deny contains msg if {
	not versioning_enabled
	msg := "[HIPAA 164.308(a)(7)] aws_s3_bucket.uploads must have versioning enabled."
}

versioning_enabled if {
	some resource in input.planned_values.root_module.resources
	resource.address == "aws_s3_bucket_versioning.uploads"
	resource.values.versioning_configuration[0].status == "Enabled"
}
