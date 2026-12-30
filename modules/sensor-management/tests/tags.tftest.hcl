mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = jsonencode({
        Version   = "2012-10-17"
        Statement = []
      })
    }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_region" {
    defaults = { id = "us-east-1" }
  }
}

variables {
  external_id           = "fixture"
  intermediate_role_arn = "arn:aws:iam::123456789012:role/fixture"
  falcon_client_id      = "fixture"
  falcon_client_secret  = "fixture"
  tags                  = { Owner = "fixture", ManagedBy = "terraform" }
}

run "sensor_management_resources_inherit_tags" {
  command = plan

  assert {
    condition     = aws_cloudwatch_log_group.crowdstrike_sensor_management.tags == var.tags
    error_message = "Log group does not propagate the module tags."
  }
  assert {
    condition     = aws_secretsmanager_secret.this.tags == var.tags
    error_message = "Secret does not propagate the module tags."
  }
  assert {
    condition     = aws_lambda_function.this.tags == var.tags
    error_message = "Lambda does not propagate the module tags."
  }
}
