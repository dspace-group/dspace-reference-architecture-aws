locals {
  node_monitoring_metric_namespace     = "dSPACE/EKSNodeMonitoring"
  node_monitoring_tag_key              = "dspace:node-monitoring"
  node_monitoring_node_group_tag_key   = "dspace:node-group"
  node_monitoring_uptime_alert_tag_key = "dspace:node-uptime-alert-hours"
}

data "archive_file" "node_monitoring" {
  count       = var.node_monitoring_config.enable ? 1 : 0
  type        = "zip"
  source_file = "${path.module}/lambda/node_monitoring.py"
  output_path = "${path.module}/.terraform/node-monitoring.zip"
}

resource "aws_sns_topic" "node_monitoring" {
  count             = var.node_monitoring_config.enable ? 1 : 0
  name              = "${var.infrastructurename}-node-monitoring"
  kms_master_key_id = "alias/aws/sns"
  tags              = var.tags
}

resource "aws_sns_topic_subscription" "node_monitoring_email" {
  for_each  = var.node_monitoring_config.enable ? toset(var.node_monitoring_config.notification_emails) : toset([])
  topic_arn = aws_sns_topic.node_monitoring[0].arn
  protocol  = "email"
  endpoint  = each.value
}

resource "aws_cloudwatch_log_group" "node_monitoring" {
  count             = var.node_monitoring_config.enable ? 1 : 0
  name              = "/aws/lambda/${var.infrastructurename}-node-monitoring"
  retention_in_days = var.cloudwatch_retention
  kms_key_id        = var.aws_managed_kms ? null : aws_kms_key.kms_key_cloudwatch_log_group[0].arn
  tags              = var.tags
}

resource "aws_iam_role" "node_monitoring" {
  count = var.node_monitoring_config.enable ? 1 : 0
  name  = "${var.infrastructurename}-node-monitoring"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
  tags = var.tags
}

resource "aws_iam_role_policy" "node_monitoring" {
  count = var.node_monitoring_config.enable ? 1 : 0
  name  = "node-monitoring"
  role  = aws_iam_role.node_monitoring[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadNodeGroupsAndInstances"
        Effect = "Allow"
        Action = [
          "autoscaling:DescribeAutoScalingGroups",
          "autoscaling:DescribeTags",
          "ec2:DescribeInstances"
        ]
        Resource = "*"
      },
      {
        Sid      = "MarkUptimeAlertedInstances"
        Effect   = "Allow"
        Action   = "ec2:CreateTags"
        Resource = "arn:${local.aws_context.partition}:ec2:${local.region}:${local.account_id}:instance/*"
        Condition = {
          "ForAllValues:StringEquals" = {
            "aws:TagKeys" = [local.node_monitoring_uptime_alert_tag_key]
          }
          StringEquals = {
            "ec2:ResourceTag/kubernetes.io/cluster/${local.infrastructurename}" = "owned"
          }
        }
      },
      {
        Sid      = "PublishNodeCountMetric"
        Effect   = "Allow"
        Action   = "cloudwatch:PutMetricData"
        Resource = "*"
        Condition = {
          StringEquals = {
            "cloudwatch:namespace" = local.node_monitoring_metric_namespace
          }
        }
      },
      {
        Sid      = "PublishUptimeAlerts"
        Effect   = "Allow"
        Action   = "sns:Publish"
        Resource = aws_sns_topic.node_monitoring[0].arn
      },
      {
        Sid    = "WriteFunctionLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "${aws_cloudwatch_log_group.node_monitoring[0].arn}:*"
      }
    ]
  })
}

resource "aws_lambda_function" "node_monitoring" {
  count            = var.node_monitoring_config.enable ? 1 : 0
  function_name    = "${var.infrastructurename}-node-monitoring"
  description      = "Checks selected EKS node groups for node count and node uptime"
  filename         = data.archive_file.node_monitoring[0].output_path
  source_code_hash = data.archive_file.node_monitoring[0].output_base64sha256
  role             = aws_iam_role.node_monitoring[0].arn
  handler          = "node_monitoring.handler"
  runtime          = "python3.12"
  memory_size      = 128
  timeout          = 60

  environment {
    variables = {
      CLUSTER_NAME         = local.infrastructurename
      METRIC_NAMESPACE     = local.node_monitoring_metric_namespace
      MONITORING_TAG_KEY   = local.node_monitoring_tag_key
      NODE_GROUP_TAG_KEY   = local.node_monitoring_node_group_tag_key
      SNS_TOPIC_ARN        = aws_sns_topic.node_monitoring[0].arn
      UPTIME_ALERT_TAG_KEY = local.node_monitoring_uptime_alert_tag_key
      UPTIME_HOURS         = tostring(var.node_monitoring_config.node_uptime_hours)
    }
  }

  tags       = var.tags
  depends_on = [aws_cloudwatch_log_group.node_monitoring]
}

resource "aws_cloudwatch_metric_alarm" "node_count" {
  count               = var.node_monitoring_config.enable ? 1 : 0
  alarm_name          = "${var.infrastructurename}-monitored-node-count"
  alarm_description   = "Selected EKS node groups have more running nodes than configured"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  datapoints_to_alarm = 1
  threshold           = var.node_monitoring_config.node_count_threshold
  metric_name         = "MonitoredNodeCount"
  namespace           = local.node_monitoring_metric_namespace
  period              = var.node_monitoring_config.check_interval_minutes * 60
  statistic           = "Maximum"
  treat_missing_data  = "missing"
  alarm_actions       = [aws_sns_topic.node_monitoring[0].arn]

  dimensions = {
    ClusterName = local.infrastructurename
  }

  tags = var.tags
}

resource "aws_cloudwatch_event_rule" "node_monitoring" {
  count               = var.node_monitoring_config.enable ? 1 : 0
  name                = "${var.infrastructurename}-node-monitoring"
  description         = "Runs EKS node monitoring checks"
  schedule_expression = var.node_monitoring_config.check_interval_minutes == 1 ? "rate(1 minute)" : "rate(${var.node_monitoring_config.check_interval_minutes} minutes)"
  tags                = var.tags

  lifecycle {
    precondition {
      condition = alltrue([
        for name in var.node_monitoring_config.monitored_node_groups :
        contains(keys(local.base_node_pools), name)
      ])
      error_message = "node_monitoring_config.monitored_node_groups contains an unknown logical node group name. Available names: ${join(", ", sort(keys(local.base_node_pools)))}."
    }
  }

  depends_on = [module.eks]
}

resource "aws_cloudwatch_event_target" "node_monitoring" {
  count     = var.node_monitoring_config.enable ? 1 : 0
  rule      = aws_cloudwatch_event_rule.node_monitoring[0].name
  target_id = "node-monitoring"
  arn       = aws_lambda_function.node_monitoring[0].arn
}

resource "aws_lambda_permission" "node_monitoring_eventbridge" {
  count         = var.node_monitoring_config.enable ? 1 : 0
  statement_id  = "AllowExecutionFromEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.node_monitoring[0].function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.node_monitoring[0].arn
}
