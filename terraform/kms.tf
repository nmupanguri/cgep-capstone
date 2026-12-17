resource "aws_kms_key" "workload" {
  description             = "Customer-managed key for Acme Health PHI and evidence"
  enable_key_rotation     = true
  deletion_window_in_days = 30

  tags = {
    Name = "${local.name_prefix}-workload-key"
  }
}

resource "aws_kms_alias" "workload" {
  name          = "alias/${local.name_prefix}-workload"
  target_key_id = aws_kms_key.workload.key_id
}
