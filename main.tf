data "aws_region" "current" {}

data "aws_caller_identity" "current" {}

data "crowdstrike_cloud_aws_account" "target" {
  account_id      = var.account_id
  organization_id = length(var.account_id) != 0 ? null : var.organization_id
}

locals {
  # Prefer caller-supplied values over the data source reads. Terraform requires count to be
  # known at plan time, and it defers data source reads to apply whenever this module has
  # pending-change dependencies (for example, a depends_on on the module call). Reading the
  # region and account ID from configuration keeps the count expressions below resolvable.
  #
  # account_id selects which Falcon registration to look up above - it is not this instance's
  # AWS identity. Organization registrations pass the same account_id to every per-account
  # module call, so it must never be a fallback for aws_account.
  aws_region        = var.region != null ? var.region : data.aws_region.current.id
  aws_account       = coalesce(var.current_account_id, data.aws_caller_identity.current.account_id)
  is_primary_region = var.is_primary_region != null ? var.is_primary_region : local.aws_region == var.primary_region
  is_gov_commercial = var.is_gov && var.account_type == "commercial"

  agentless_scanning_enabled = (var.enable_dspm || var.enable_vulnerability_scanning)

  # Use agentless_scanning_regions if customized, otherwise fall back to dspm_regions for backward compatibility
  agentless_scanning_regions_is_custom = var.agentless_scanning_regions != tolist(["us-east-1"])
  agentless_scanning_regions = local.agentless_scanning_regions_is_custom ? var.agentless_scanning_regions : (
    length(var.dspm_regions) > 0 ? var.dspm_regions : var.agentless_scanning_regions
  )

  # Use agentless custom role name if provided, with DSPM role name as fallback for backward compatibility
  dspm_role_name_is_set     = var.dspm_role_name != ""
  agentless_role_is_default = var.agentless_scanning_role_name == "CrowdStrikeAgentlessScanningIntegrationRole"

  agentless_scanning_role_name = !local.agentless_role_is_default ? var.agentless_scanning_role_name : (
    local.dspm_role_name_is_set ? var.dspm_role_name : var.agentless_scanning_role_name
  )

  # Scanner role follows same precedence pattern. CrowdStrike stores a generated scanner role for new
  # registrations, but old ones only get it after the first health check, so the provider can return
  # an empty name. Treat empty as the default, which is the name those registrations deploy
  agentless_scanning_scanner_role_name_input = coalesce(var.agentless_scanning_scanner_role_name, "CrowdStrikeAgentlessScanningScannerRole")
  dspm_scanner_role_is_set                   = var.dspm_scanner_role_name != ""
  agentless_scanner_role_is_default          = local.agentless_scanning_scanner_role_name_input == "CrowdStrikeAgentlessScanningScannerRole"

  agentless_scanning_scanner_role_name = !local.agentless_scanner_role_is_default ? local.agentless_scanning_scanner_role_name_input : (
    local.dspm_scanner_role_is_set ? var.dspm_scanner_role_name : local.agentless_scanning_scanner_role_name_input
  )

  # Organization templates pass the provider scanner role name as the host scanner, which is also empty
  # until the first health check for registrations without resource affixes
  agentless_scanning_host_scanner_role_name = coalesce(var.agentless_scanning_host_scanner_role_name, "CrowdStrikeAgentlessScanningScannerRole")

  agentless_scanning_integration_role_unique_id = var.agentless_scanning_integration_role_unique_id != "" ? var.agentless_scanning_integration_role_unique_id : var.dspm_integration_role_unique_id

  agentless_scanning_scanner_role_unique_id = var.agentless_scanning_scanner_role_unique_id != "" ? var.agentless_scanning_scanner_role_unique_id : var.dspm_scanner_role_unique_id

  # Boolean AND logic for create_nat_gateway:
  # If either variable is false, result is false
  agentless_scanning_create_nat_gateway = var.agentless_scanning_create_nat_gateway && var.dspm_create_nat_gateway

  # if we target by account_id, it will be the only account returned
  # if we target by organization_id, we pick the first one because all accounts will have the same settings
  account = try(
    data.crowdstrike_cloud_aws_account.target.accounts[0],
    {
      account_id             = ""
      external_id            = ""
      intermediate_role_arn  = ""
      iam_role_name          = ""
      eventbus_arn           = ""
      cloudtrail_bucket_name = ""
    }
  )

  external_id            = coalesce(var.external_id, local.account.external_id)
  intermediate_role_arn  = coalesce(var.intermediate_role_arn, local.account.intermediate_role_arn)
  iam_role_name          = coalesce(var.iam_role_name, local.account.iam_role_name)
  eventbus_arn           = local.is_gov_commercial ? "" : coalesce(var.eventbus_arn, local.account.eventbus_arn)
  cloudtrail_bucket_name = "" # DEPRECATED: CrowdStrike no longer provisions CloudTrail resources
}

# The region and account overrides above exist so count expressions resolve at plan time, which
# means nothing compares them against the provider they are supposed to describe. A caller that
# supplies the wrong value would build resources with the wrong region or account baked into
# names, ARNs and IAM policy conditions, and the plan would look correct.
#
# These run at apply, once the data source reads have happened, so they catch a mismatch without
# reintroducing the plan-time dependency the overrides were added to remove.
check "region_override_matches_provider" {
  assert {
    condition     = var.region == null || var.region == data.aws_region.current.id
    error_message = "var.region does not match the region of the aws provider passed to this module. Resources will be created with the wrong region in their names and policies."
  }
}

check "current_account_id_matches_provider" {
  assert {
    condition     = var.current_account_id == null || var.current_account_id == data.aws_caller_identity.current.account_id
    error_message = "var.current_account_id does not match the account of the aws provider passed to this module. Resources will be created with the wrong account ID in their policies."
  }
}

module "asset_inventory" {
  count                        = local.is_primary_region ? 1 : 0
  source                       = "./modules/asset-inventory/"
  external_id                  = local.external_id
  intermediate_role_arn        = local.intermediate_role_arn
  role_name                    = local.iam_role_name
  permissions_boundary         = var.permissions_boundary
  use_existing_iam_reader_role = var.use_existing_iam_reader_role
  tags                         = var.tags

  depends_on = [
    data.crowdstrike_cloud_aws_account.target
  ]

}

module "sensor_management" {
  count                           = (local.is_primary_region && var.enable_sensor_management) ? 1 : 0
  source                          = "./modules/sensor-management/"
  falcon_client_id                = var.falcon_client_id
  falcon_client_secret            = var.falcon_client_secret
  falcon_client_secret_wo         = var.falcon_client_secret_wo
  falcon_client_secret_wo_version = var.falcon_client_secret_wo_version
  external_id                     = local.external_id
  intermediate_role_arn           = local.intermediate_role_arn
  permissions_boundary            = var.permissions_boundary
  account_type                    = var.account_type
  is_gov                          = var.is_gov
  cs_address                      = var.cs_address
  resource_prefix                 = var.resource_prefix
  resource_suffix                 = var.resource_suffix
  tags                            = var.tags

  depends_on = [
    data.crowdstrike_cloud_aws_account.target
  ]

  providers = {
    aws = aws
  }
}

module "realtime_visibility" {
  count                   = (var.enable_realtime_visibility || var.enable_idp) ? 1 : 0
  source                  = "./modules/realtime-visibility/"
  use_existing_cloudtrail = var.use_existing_cloudtrail
  cloudtrail_bucket_name  = local.cloudtrail_bucket_name
  eventbridge_role_name   = var.eventbridge_role_name
  eventbus_arn            = local.eventbus_arn
  is_organization_trail   = length(var.organization_id) > 0
  is_gov                  = var.is_gov
  is_gov_commercial       = local.is_gov_commercial
  is_primary_region       = local.is_primary_region
  region                  = local.aws_region
  account_id              = local.aws_account
  create_rules            = var.create_rtvd_rules
  primary_region          = var.primary_region
  permissions_boundary    = var.permissions_boundary
  falcon_client_id        = var.falcon_client_id
  falcon_client_secret    = var.falcon_client_secret
  resource_prefix         = var.resource_prefix
  resource_suffix         = var.resource_suffix
  tags                    = var.tags
  # S3 Log Ingestion Variables
  log_ingestion_method           = var.log_ingestion_method
  log_ingestion_s3_bucket_name   = var.log_ingestion_s3_bucket_name
  log_ingestion_sns_topic_arn    = var.log_ingestion_sns_topic_arn
  log_ingestion_s3_bucket_prefix = var.log_ingestion_s3_bucket_prefix
  log_ingestion_kms_key_arn      = var.log_ingestion_kms_key_arn
  external_id                    = local.external_id
  intermediate_role_arn          = local.intermediate_role_arn

  depends_on = [
    data.crowdstrike_cloud_aws_account.target,
  ]

  providers = {
    aws = aws
  }
}

module "agentless_scanning_roles" {
  count                                       = (local.is_primary_region && local.agentless_scanning_enabled) ? 1 : 0
  source                                      = "./modules/agentless-scanning-roles/"
  falcon_client_id                            = var.falcon_client_id
  falcon_client_secret                        = var.falcon_client_secret
  falcon_client_secret_wo                     = var.falcon_client_secret_wo
  falcon_client_secret_wo_version             = var.falcon_client_secret_wo_version
  agentless_scanning_role_name                = local.agentless_scanning_role_name
  agentless_scanning_scanner_role_name        = local.agentless_scanning_scanner_role_name
  intermediate_role_arn                       = local.intermediate_role_arn
  external_id                                 = local.external_id
  agentless_scanning_regions                  = local.agentless_scanning_regions
  agentless_scanning_use_custom_vpc           = var.agentless_scanning_use_custom_vpc
  agentless_scanning_custom_vpc_resources_map = var.agentless_scanning_custom_vpc_resources_map
  dspm_s3_access                              = var.dspm_s3_access
  dspm_dynamodb_access                        = var.dspm_dynamodb_access
  dspm_rds_access                             = var.dspm_rds_access
  dspm_redshift_access                        = var.dspm_redshift_access
  dspm_ebs_access                             = var.dspm_ebs_access
  enable_dspm                                 = var.enable_dspm
  enable_vulnerability_scanning               = var.enable_vulnerability_scanning
  tags                                        = var.tags
  account_id                                  = local.aws_account
  agentless_scanning_host_account_id          = var.agentless_scanning_host_account_id
  agentless_scanning_host_scanner_role_name   = local.agentless_scanning_host_scanner_role_name
  permissions_boundary                        = var.permissions_boundary
  agentless_use_resource_affixes              = var.agentless_use_resource_affixes
  resource_prefix                             = var.resource_prefix
  resource_suffix                             = var.resource_suffix
}

module "agentless_scanning_environments" {
  count                                 = local.agentless_scanning_enabled && contains(local.agentless_scanning_regions, local.aws_region) ? 1 : 0
  source                                = "./modules/agentless-scanning-environments/"
  integration_role_unique_id            = local.is_primary_region ? module.agentless_scanning_roles[0].integration_role_unique_id : local.agentless_scanning_integration_role_unique_id
  scanner_role_unique_id                = local.is_primary_region ? module.agentless_scanning_roles[0].scanner_role_unique_id : local.agentless_scanning_scanner_role_unique_id
  agentless_scanning_create_nat_gateway = local.agentless_scanning_create_nat_gateway
  account_id                            = local.aws_account
  agentless_scanning_host_account_id    = var.agentless_scanning_host_account_id
  agentless_scanning_host_role_name     = var.agentless_scanning_host_role_name
  agentless_use_resource_affixes        = var.agentless_use_resource_affixes
  resource_prefix                       = var.resource_prefix
  resource_suffix                       = var.resource_suffix

  # Pass explicit boolean decision and region-specific VPC config
  use_custom_vpc    = var.agentless_scanning_use_custom_vpc
  region_vpc_config = var.agentless_scanning_use_custom_vpc ? lookup(var.agentless_scanning_custom_vpc_resources_map, local.aws_region, null) : null

  tags           = var.tags
  vpc_cidr_block = var.vpc_cidr_block

  depends_on = [module.agentless_scanning_roles]

  providers = {
    aws = aws
  }
}

# Handle module renames
moved {
  from = module.dspm_roles
  to   = module.agentless_scanning_roles
}

moved {
  from = module.dspm_environments
  to   = module.agentless_scanning_environments
}
