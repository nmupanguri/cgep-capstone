# METADATA
# title: HIPAA transmission boundary for Lambda
# description: "The intake Lambda must run inside the workload VPC private subnets."
# custom:
#   framework: hipaa
#   controls:
#     - "164.312(e)(1)"
#   severity: high
#   remediation: "Configure vpc_config with the existing private subnet IDs and a dedicated security group."
package compliance.hipaa.lambda_boundary

import rego.v1

deny contains msg if {
	not lambda_has_vpc
	msg := "[HIPAA 164.312(e)(1)] aws_lambda_function.intake must run inside the workload VPC."
}

lambda_has_vpc if {
	some resource in input.configuration.root_module.resources
	resource.address == "aws_lambda_function.intake"
	vpc := resource.expressions.vpc_config[0]
	"aws_subnet.private" in vpc.subnet_ids.references
	"aws_security_group.lambda.id" in vpc.security_group_ids.references
}
