locals {
  target_id = "CrowdStrikeCentralizeEvents"
  rule_name = "${var.resource_prefix}cs-cloudtrail-events-ioa-rule${var.resource_suffix}"
  event_pattern = jsonencode({
    source = [
      {
        "prefix" : "aws."
      }
    ],
    detail-type = [
      {
        suffix = "via CloudTrail"
      }
    ],
    detail = {
      "eventName" : [
        {
          "anything-but" : [
            "InvokeExecution",
            "Invoke",
            "UploadPart",
            "PutObject",
            "InitiateReplication",
            "Publish"
          ]
        }
      ],
      "readOnly" : [
        false
      ]
    }
  })

  ro_rule_name = "${var.resource_prefix}cs-cloudtrail-events-readonly-rule${var.resource_suffix}"
  # The read-only rule stays ENABLED, so it never receives read-only events named Describe*, Get* or List* and keeps the legacy delivery.
  # With ingest_readonly_events on, it also excludes the sources below, which the ro_all rule forwards in full. No event matches two rules.
  ro_event_pattern = var.ingest_readonly_events ? local.ro_event_pattern_other_services : local.ro_event_pattern_filtered

  ro_all_event_sources = [
    "access-analyzer.amazonaws.com",
    "account.amazonaws.com",
    "backup.amazonaws.com",
    "bcm-data-exports.amazonaws.com",
    "bedrock.amazonaws.com",
    "billing.amazonaws.com",
    "billingconsole.amazonaws.com",
    "budgets.amazonaws.com",
    "ce.amazonaws.com",
    "cloudtrail.amazonaws.com",
    "cognito-identity.amazonaws.com",
    "cognito-idp.amazonaws.com",
    "config.amazonaws.com",
    "consolidatedbilling.amazonaws.com",
    "cur.amazonaws.com",
    "detective.amazonaws.com",
    "ecr.amazonaws.com",
    "eks.amazonaws.com",
    "events.amazonaws.com",
    "fms.amazonaws.com",
    "freetier.amazonaws.com",
    "guardduty.amazonaws.com",
    "iam.amazonaws.com",
    "identitystore.amazonaws.com",
    "inspector2.amazonaws.com",
    "invoicing.amazonaws.com",
    "kms.amazonaws.com",
    "logs.amazonaws.com",
    "macie2.amazonaws.com",
    "monitoring.amazonaws.com",
    "oam.amazonaws.com",
    "organizations.amazonaws.com",
    "payments.amazonaws.com",
    "secretsmanager.amazonaws.com",
    "security-ir.amazonaws.com",
    "securityhub.amazonaws.com",
    "securitylake.amazonaws.com",
    "servicequotas.amazonaws.com",
    "ses.amazonaws.com",
    "signin.amazonaws.com",
    "ssm.amazonaws.com",
    "sso-directory.amazonaws.com",
    "sso.amazonaws.com",
    "sts.amazonaws.com",
  ]

  # Matches every read-only event from the services in ro_all_event_sources.
  ro_event_pattern_all = jsonencode({
    "source" = [
      {
        "prefix" = "aws."
      }
    ]
    "detail-type" = [
      {
        "suffix" = "via CloudTrail"
      }
    ]
    "detail" = {
      "readOnly"    = [true]
      "eventSource" = local.ro_all_event_sources
    }
    # Excludes the high-volume kms crypto calls Decrypt and GenerateDataKey, and AssumeRole calls that an AWS service makes with its own identity.
    "$or" = [
      {
        "detail" = {
          "eventName" = [
            {
              "anything-but" = ["Decrypt", "GenerateDataKey", "AssumeRole"]
            }
          ]
        }
      },
      {
        "detail" = {
          "eventName" = ["AssumeRole"]
          "userIdentity" = {
            "type" = [
              {
                "anything-but" = ["AWSService"]
              }
            ]
          }
        }
      }
    ]
  })

  # Matches read-only events from every service outside ro_all_event_sources, except a few high-volume event names.
  ro_event_pattern_other_services = jsonencode({
    "source" = [
      {
        "prefix" = "aws."
      }
    ]
    "detail-type" = [
      {
        "suffix" = "via CloudTrail"
      }
    ]
    "detail" = {
      "readOnly" = [true]
      "eventSource" = [
        {
          "anything-but" = local.ro_all_event_sources
        }
      ]
      "eventName" = [
        {
          "anything-but" = [
            "Encrypt",
            "Decrypt",
            "GenerateDataKey",
            "Sign",
            "GetObject",
            "HeadObject",
            "ListObjects",
            "GetObjectTagging",
            "GetObjectAcl"
          ]
        }
      ]
    }
  })

  # Matches named Describe, Get and List read-only events for these services, split across patterns to stay under the 2048 character EventBridge limit.
  ro_event_patterns_named = [
    jsonencode({
      "source" = [
        {
          "prefix" = "aws."
        }
      ]
      "detail-type" = [
        {
          "suffix" = "via CloudTrail"
        }
      ]
      "detail" = {
        "readOnly" = [
          true
        ]
      }
      "$or" = [
        {
          "detail" = {
            "eventSource" = [
              "ec2.amazonaws.com"
            ]
            "eventName" = [
              "DescribeAccountAttributes",
              "DescribeAddresses",
              "DescribeAvailabilityZones",
              "DescribeClientVpnEndpoints",
              "DescribeFlowLogs",
              "DescribeIamInstanceProfileAssociations",
              "DescribeImages",
              "DescribeInstanceAttribute",
              "DescribeInstanceStatus",
              "DescribeInstanceTypes",
              "DescribeInstances",
              "DescribeInternetGateways",
              "DescribeKeyPairs",
              "DescribeLaunchTemplateVersions",
              "DescribeLaunchTemplates",
              "DescribeNatGateways",
              "DescribeNetworkAcls",
              "DescribeNetworkInterfaces",
              "DescribeRegions",
              "DescribeRouteTables",
              "DescribeSecurityGroupRules",
              "DescribeSecurityGroups",
              "DescribeSnapshotAttribute",
              "DescribeSnapshots",
              "DescribeSpotInstanceRequests",
              "DescribeSubnets",
              "DescribeTags",
              "DescribeTransitGateways",
              "DescribeVolumes",
              "DescribeVpcEndpoints",
              "DescribeVpcPeeringConnections",
              "DescribeVpcs",
              "DescribeVpnConnections",
              "DescribeVpnGateways",
              "GetConsoleOutput",
              "GetConsoleScreenshot",
              "GetLaunchTemplateData",
              "GetPasswordData"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "rds.amazonaws.com"
            ]
            "eventName" = [
              "DescribeDBClusterSnapshots",
              "DescribeDBClusters",
              "DescribeDBInstances",
              "DescribeDBLogFiles",
              "DescribeDBProxies",
              "DescribeDBSnapshotAttributes",
              "DescribeDBSnapshots"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "s3.amazonaws.com"
            ]
            "eventName" = [
              "GetAccountPublicAccessBlock",
              "GetBucketAcl",
              "GetBucketEncryption",
              "GetBucketLifecycle",
              "GetBucketLocation",
              "GetBucketLogging",
              "GetBucketNotification",
              "GetBucketPolicy",
              "GetBucketPolicyStatus",
              "GetBucketPublicAccessBlock",
              "GetBucketReplication",
              "GetBucketTagging",
              "GetBucketVersioning",
              "GetBucketWebsite",
              "ListBuckets"
            ]
          }
        }
      ]
    }),
    jsonencode({
      "source" = [
        {
          "prefix" = "aws."
        }
      ]
      "detail-type" = [
        {
          "suffix" = "via CloudTrail"
        }
      ]
      "detail" = {
        "readOnly" = [
          true
        ]
      }
      "$or" = [
        {
          "detail" = {
            "eventSource" = [
              "cloudformation.amazonaws.com"
            ]
            "eventName" = [
              "DescribeStackResources",
              "DescribeStacks",
              "GetTemplate",
              "GetTemplateSummary",
              "ListExports",
              "ListStacks"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "codebuild.amazonaws.com"
            ]
            "eventName" = [
              "ListBuilds",
              "ListProjects",
              "ListSourceCredentials"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "ecs.amazonaws.com"
            ]
            "eventName" = [
              "DescribeClusters",
              "DescribeServices",
              "DescribeTaskDefinition",
              "DescribeTasks",
              "ListClusters",
              "ListServices",
              "ListTaskDefinitions",
              "ListTasks"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "elasticloadbalancing.amazonaws.com"
            ]
            "eventName" = [
              "DescribeListeners",
              "DescribeLoadBalancers",
              "DescribeTargetGroups",
              "DescribeTargetHealth"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "lambda.amazonaws.com"
            ]
            "eventName" = [
              { "wildcard" = "Get*" },
              { "wildcard" = "List*" }
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "lightsail.amazonaws.com"
            ]
            "eventName" = [
              "GetInstanceAccessDetails",
              "GetInstances",
              "GetKeyPairs",
              "GetRelationalDatabaseMasterUserPassword"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "route53.amazonaws.com"
            ]
            "eventName" = [
              "GetHostedZone",
              "ListHostedZones",
              "ListHostedZonesByName",
              "ListQueryLoggingConfigs",
              "ListResourceRecordSets"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "sagemaker.amazonaws.com"
            ]
            "eventName" = [
              "DescribeNotebookInstance",
              "ListEndpoints",
              "ListModels",
              "ListNotebookInstances"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "sns.amazonaws.com"
            ]
            "eventName" = [
              "GetSMSAttributes",
              "GetTopicAttributes",
              "ListPlatformApplications",
              "ListSubscriptions",
              "ListSubscriptionsByTopic",
              "ListTopics"
            ]
          }
        }
      ]
    }),
    jsonencode({
      "source" = [
        {
          "prefix" = "aws."
        }
      ]
      "detail-type" = [
        {
          "suffix" = "via CloudTrail"
        }
      ]
      "detail" = {
        "readOnly" = [
          true
        ]
      }
      "$or" = [
        {
          "detail" = {
            "eventSource" = [
              "acm.amazonaws.com"
            ]
            "eventName" = [
              "DescribeCertificate",
              "ListCertificates"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "apigateway.amazonaws.com"
            ]
            "eventName" = [
              "GetApiKey",
              "GetApiKeys",
              "GetExport",
              "GetRestApis",
              "GetStages",
              "GetUsagePlans"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "comprehend.amazonaws.com"
            ]
            "eventName" = [
              "ListEndpoints"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "dynamodb.amazonaws.com"
            ]
            "eventName" = [
              "DescribeTable",
              "ListBackups",
              "ListTables"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "elasticache.amazonaws.com"
            ]
            "eventName" = [
              "DescribeCacheClusters"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "elasticbeanstalk.amazonaws.com"
            ]
            "eventName" = [
              "DescribeApplications",
              "DescribeConfigurationSettings",
              "DescribeEnvironments"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "glue.amazonaws.com"
            ]
            "eventName" = [
              "GetConnection",
              "GetConnections"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "redshift.amazonaws.com"
            ]
            "eventName" = [
              "DescribeClusters",
              "GetClusterCredentials",
              "GetClusterCredentialsWithIAM"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "route53domains.amazonaws.com"
            ]
            "eventName" = [
              "GetDomainDetail",
              "ListDomains"
            ]
          }
        },
        {
          "detail" = {
            "eventSource" = [
              "tagging.amazonaws.com"
            ]
            "eventName" = [
              "GetResources"
            ]
          }
        }
      ]
    }),
  ]

  ro_event_pattern_filtered = jsonencode({
    source = [
      {
        "prefix" : "aws."
      }
    ],
    detail-type = [
      {
        "suffix" : "via CloudTrail"
      }
    ],
    detail = {
      "readOnly" : [
        true
      ]
    },
    "$or" : [
      {
        "detail" : {
          "eventName" : [
            {
              "anything-but" : [
                "Encrypt",
                "Decrypt",
                "GenerateDataKey",
                "Sign",
                "GetObject",
                "HeadObject",
                "ListObjects",
                "GetObjectTagging",
                "GetObjectAcl",
                "AssumeRole"
              ]
            }
          ]
        }
      },
      {
        "detail" : {
          "eventName" : [
            "AssumeRole"
          ],
          "userIdentity" : {
            "type" : [
              {
                "anything-but" : [
                  "AWSService"
                ]
              }
            ]
          }
        }
      }
    ]
  })

  default_eventbus_arn = "arn:${local.aws_partition}:events:${var.primary_region}:${local.account_id}:event-bus/default"
  eventbus_arn = (
    var.is_gov_commercial ?
    (
      var.is_primary_region ?
      aws_lambda_alias.eventbridge[0].arn :
      local.default_eventbus_arn
    ) : var.is_gov ?
    coalesce(
      try(
        one([
          for value in split(",", var.eventbus_arn) : trimspace(value)
          if strcontains(trimspace(value), local.aws_region)
        ]),
        null
      ),
      local.default_eventbus_arn
    ) :
    var.eventbus_arn
  )
  eventbridge_role_arn = (
    var.is_gov_commercial && var.is_primary_region ?
    null :
    "arn:${local.aws_partition}:iam::${local.account_id}:role/${var.resource_prefix}${var.eventbridge_role_name}${var.resource_suffix}"
  )
}

resource "aws_cloudwatch_event_rule" "rw" {
  count         = local.use_eventbridge_method && var.create_rules ? 1 : 0
  name          = local.rule_name
  event_pattern = local.event_pattern
}

resource "aws_cloudwatch_event_target" "rw" {
  count     = local.use_eventbridge_method && var.create_rules ? 1 : 0
  target_id = local.target_id
  arn       = local.eventbus_arn
  rule      = aws_cloudwatch_event_rule.rw[0].name
  role_arn  = local.eventbridge_role_arn

  depends_on = [
    aws_lambda_alias.eventbridge,
    aws_iam_role_policy.inline_policy,
  ]
}


# The extra read-only rules use state ENABLED_WITH_ALL_CLOUDTRAIL_MANAGEMENT_EVENTS, which is only valid on the default event bus, so do not add event_bus_name to the read-only rules.
resource "aws_cloudwatch_event_rule" "ro" {
  count         = local.use_eventbridge_method && var.create_rules ? 1 : 0
  name          = local.ro_rule_name
  event_pattern = local.ro_event_pattern
  # Pinned to ENABLED only when opted in, so it never receives the Describe/Get/List events the extra rules forward.
  # Left unset when opted out, as before, so a rule paused by hand stays paused.
  state = var.ingest_readonly_events ? "ENABLED" : null
}

resource "aws_cloudwatch_event_target" "ro" {
  count     = local.use_eventbridge_method && var.create_rules ? 1 : 0
  target_id = local.target_id
  arn       = local.eventbus_arn
  rule      = aws_cloudwatch_event_rule.ro[0].name
  role_arn  = local.eventbridge_role_arn

  depends_on = [
    aws_lambda_alias.eventbridge,
    aws_iam_role_policy.inline_policy,
  ]
}

# Extra read-only rules, created only when ingest_readonly_events is true: ro_all forwards every read-only event from ro_all_event_sources, ro_named forwards named events for other services.
resource "aws_cloudwatch_event_rule" "ro_all" {
  count         = local.use_eventbridge_method && var.create_rules && var.ingest_readonly_events ? 1 : 0
  name          = "${var.resource_prefix}cs-cloudtrail-events-readonly-rule-5${var.resource_suffix}"
  event_pattern = local.ro_event_pattern_all
  state         = "ENABLED_WITH_ALL_CLOUDTRAIL_MANAGEMENT_EVENTS"
}

resource "aws_cloudwatch_event_target" "ro_all" {
  count     = length(aws_cloudwatch_event_rule.ro_all)
  target_id = local.target_id
  arn       = local.eventbus_arn
  rule      = aws_cloudwatch_event_rule.ro_all[count.index].name
  role_arn  = local.eventbridge_role_arn

  depends_on = [
    aws_lambda_alias.eventbridge,
    aws_iam_role_policy.inline_policy,
  ]
}

resource "aws_cloudwatch_event_rule" "ro_named" {
  count         = local.use_eventbridge_method && var.create_rules && var.ingest_readonly_events ? length(local.ro_event_patterns_named) : 0
  name          = "${var.resource_prefix}cs-cloudtrail-events-readonly-rule-${count.index + 2}${var.resource_suffix}"
  event_pattern = local.ro_event_patterns_named[count.index]
  state         = "ENABLED_WITH_ALL_CLOUDTRAIL_MANAGEMENT_EVENTS"
}

resource "aws_cloudwatch_event_target" "ro_named" {
  count     = length(aws_cloudwatch_event_rule.ro_named)
  target_id = local.target_id
  arn       = local.eventbus_arn
  rule      = aws_cloudwatch_event_rule.ro_named[count.index].name
  role_arn  = local.eventbridge_role_arn

  depends_on = [
    aws_lambda_alias.eventbridge,
    aws_iam_role_policy.inline_policy,
  ]
}
