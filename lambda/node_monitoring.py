import logging
import os
from datetime import datetime, timezone

import boto3


LOGGER = logging.getLogger()
LOGGER.setLevel(logging.INFO)

CLUSTER_NAME = os.environ["CLUSTER_NAME"]
METRIC_NAMESPACE = os.environ["METRIC_NAMESPACE"]
MONITORING_TAG_KEY = os.environ["MONITORING_TAG_KEY"]
NODE_GROUP_TAG_KEY = os.environ["NODE_GROUP_TAG_KEY"]
SNS_TOPIC_ARN = os.environ["SNS_TOPIC_ARN"]
UPTIME_ALERT_TAG_KEY = os.environ["UPTIME_ALERT_TAG_KEY"]
UPTIME_HOURS = float(os.environ["UPTIME_HOURS"])

autoscaling = boto3.client("autoscaling")
cloudwatch = boto3.client("cloudwatch")
ec2 = boto3.client("ec2")
sns = boto3.client("sns")


def _chunks(values, size):
    for index in range(0, len(values), size):
        yield values[index : index + size]


def _monitored_auto_scaling_groups():
    group_names = []
    paginator = autoscaling.get_paginator("describe_tags")
    pages = paginator.paginate(
        Filters=[
            {"Name": "key", "Values": [MONITORING_TAG_KEY]},
            {"Name": "value", "Values": [CLUSTER_NAME]},
            {"Name": "resource-type", "Values": ["auto-scaling-group"]},
        ]
    )
    for page in pages:
        group_names.extend(tag["ResourceId"] for tag in page["Tags"])

    groups = []
    for names in _chunks(sorted(set(group_names)), 50):
        response = autoscaling.describe_auto_scaling_groups(
            AutoScalingGroupNames=names
        )
        groups.extend(response["AutoScalingGroups"])
    return groups


def _running_instances(groups):
    instance_groups = {}
    for group in groups:
        tags = {tag["Key"]: tag["Value"] for tag in group.get("Tags", [])}
        logical_name = tags.get(NODE_GROUP_TAG_KEY, group["AutoScalingGroupName"])
        for instance in group["Instances"]:
            if instance["LifecycleState"] == "InService":
                instance_groups[instance["InstanceId"]] = logical_name

    instances = []
    instance_ids = list(instance_groups)
    for ids in _chunks(instance_ids, 1000):
        response = ec2.describe_instances(InstanceIds=ids)
        for reservation in response["Reservations"]:
            for instance in reservation["Instances"]:
                if instance["State"]["Name"] == "running":
                    instance["LogicalNodeGroup"] = instance_groups[instance["InstanceId"]]
                    instances.append(instance)
    return instances


def _publish_node_count(node_count):
    cloudwatch.put_metric_data(
        Namespace=METRIC_NAMESPACE,
        MetricData=[
            {
                "MetricName": "MonitoredNodeCount",
                "Dimensions": [{"Name": "ClusterName", "Value": CLUSTER_NAME}],
                "Timestamp": datetime.now(timezone.utc),
                "Value": node_count,
                "Unit": "Count",
            }
        ],
    )


def _publish_uptime_alert(instances):
    threshold_tag_value = str(UPTIME_HOURS)
    overdue = []
    now = datetime.now(timezone.utc)
    for instance in instances:
        tags = {tag["Key"]: tag["Value"] for tag in instance.get("Tags", [])}
        uptime_hours = (now - instance["LaunchTime"]).total_seconds() / 3600
        if (
            uptime_hours > UPTIME_HOURS
            and tags.get(UPTIME_ALERT_TAG_KEY) != threshold_tag_value
        ):
            overdue.append((instance, uptime_hours))

    if not overdue:
        return

    details = "\n".join(
        (
            f"- {instance['InstanceId']} "
            f"(node group: {instance['LogicalNodeGroup']}, "
            f"uptime: {uptime_hours:.1f} hours)"
        )
        for instance, uptime_hours in overdue
    )
    sns.publish(
        TopicArn=SNS_TOPIC_ARN,
        Subject=f"EKS node uptime alert for {CLUSTER_NAME}",
        Message=(
            f"The following monitored EKS nodes have exceeded the "
            f"{UPTIME_HOURS:g}-hour uptime threshold:\n\n{details}"
        ),
    )

    instance_ids = [instance["InstanceId"] for instance, _ in overdue]
    for ids in _chunks(instance_ids, 200):
        ec2.create_tags(
            Resources=ids,
            Tags=[{"Key": UPTIME_ALERT_TAG_KEY, "Value": threshold_tag_value}],
        )


def handler(_event, _context):
    groups = _monitored_auto_scaling_groups()
    if not groups:
        LOGGER.warning("No monitored Auto Scaling groups found for %s", CLUSTER_NAME)

    instances = _running_instances(groups)
    _publish_node_count(len(instances))
    _publish_uptime_alert(instances)

    result = {
        "cluster": CLUSTER_NAME,
        "monitored_auto_scaling_groups": len(groups),
        "running_nodes": len(instances),
    }
    LOGGER.info("Node monitoring completed: %s", result)
    return result
