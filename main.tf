###############################################################################
# Locals
#
# location_arns merges every location this module creates into one
# key -> ARN map so the keystone task can bind a source/destination by key.
# Keys are guaranteed unique across the four maps by a variable validation.
###############################################################################

locals {
 location_arns = merge({ for k, v in aws_datasync_location_s3.this: k => v.arn },
 { for k, v in aws_datasync_location_efs.this: k => v.arn },
 { for k, v in aws_datasync_location_nfs.this: k => v.arn },
 { for k, v in aws_datasync_location_smb.this: k => v.arn },)

 # Resolve each side of the task to an ARN: a raw ARN wins; otherwise look the
 # caller-supplied key up in the merged location map.
 source_location_arn = coalesce(var.task.source_location_arn,
 try(local.location_arns[var.task.source_location_key], null),)
 destination_location_arn = coalesce(var.task.destination_location_arn,
 try(local.location_arns[var.task.destination_location_key], null),)

 # Logging on by default when a log group is supplied; OFF when it is not so the
 # task does not fail on a TRANSFER log_level with no destination.
 effective_log_level = coalesce(var.task.options.log_level,
 var.task.cloudwatch_log_group_arn != null ? "TRANSFER": "OFF",)
}

###############################################################################
# DataSync agents (optional) — needed only for NFS/SMB on-prem locations
###############################################################################

resource "aws_datasync_agent" "this" {
 for_each = var.agents

 name = coalesce(each.value.name, each.key)
 activation_key = each.value.activation_key
 ip_address = each.value.ip_address
 security_group_arns = each.value.security_group_arns
 subnet_arns = each.value.subnet_arns
 vpc_endpoint_id = each.value.vpc_endpoint_id
 private_link_endpoint = each.value.private_link_endpoint

 tags = merge(var.tags, each.value.tags)
}

###############################################################################
# S3 locations
###############################################################################

resource "aws_datasync_location_s3" "this" {
 for_each = var.locations.s3

 s3_bucket_arn = each.value.s3_bucket_arn
 subdirectory = each.value.subdirectory
 s3_storage_class = each.value.s3_storage_class
 agent_arns = each.value.agent_arns

 s3_config {
 bucket_access_role_arn = each.value.s3_config.bucket_access_role_arn
 }

 tags = merge(var.tags, each.value.tags)
}

###############################################################################
# EFS locations
#
# The EFS mount target must exist before the location is created (AWS requirement).
###############################################################################

resource "aws_datasync_location_efs" "this" {
 for_each = var.locations.efs

 efs_file_system_arn = each.value.efs_file_system_arn
 subdirectory = each.value.subdirectory
 access_point_arn = each.value.access_point_arn
 file_system_access_role_arn = each.value.file_system_access_role_arn
 in_transit_encryption = each.value.in_transit_encryption

 ec2_config {
 subnet_arn = each.value.ec2_config.subnet_arn
 security_group_arns = each.value.ec2_config.security_group_arns
 }

 tags = merge(var.tags, each.value.tags)
}

###############################################################################
# NFS locations (require a deployed agent)
###############################################################################

resource "aws_datasync_location_nfs" "this" {
 for_each = var.locations.nfs

 server_hostname = each.value.server_hostname
 subdirectory = each.value.subdirectory

 on_prem_config {
 agent_arns = each.value.on_prem_config.agent_arns
 }

 dynamic "mount_options" {
 for_each = each.value.mount_options != null ? [each.value.mount_options]: []
 content {
 version = mount_options.value.version
 }
 }

 tags = merge(var.tags, each.value.tags)
}

###############################################################################
# SMB locations (require a deployed agent)
###############################################################################

resource "aws_datasync_location_smb" "this" {
 for_each = var.locations.smb

 server_hostname = each.value.server_hostname
 subdirectory = each.value.subdirectory
 user = each.value.user
 password = each.value.password
 domain = each.value.domain
 agent_arns = each.value.agent_arns

 dynamic "mount_options" {
 for_each = each.value.mount_options != null ? [each.value.mount_options]: []
 content {
 version = mount_options.value.version
 }
 }

 tags = merge(var.tags, each.value.tags)
}

###############################################################################
# DataSync task (keystone)
#
# Binds the resolved source and destination location ARNs. Preconditions surface
# a clear error when a referenced location key does not resolve to an ARN.
###############################################################################

resource "aws_datasync_task" "this" {
 name = var.name

 source_location_arn = local.source_location_arn
 destination_location_arn = local.destination_location_arn
 cloudwatch_log_group_arn = var.task.cloudwatch_log_group_arn
 task_mode = var.task.task_mode

 options {
 atime = var.task.options.atime
 bytes_per_second = var.task.options.bytes_per_second
 gid = var.task.options.gid
 log_level = local.effective_log_level
 mtime = var.task.options.mtime
 object_tags = var.task.options.object_tags
 overwrite_mode = var.task.options.overwrite_mode
 posix_permissions = var.task.options.posix_permissions
 preserve_deleted_files = var.task.options.preserve_deleted_files
 preserve_devices = var.task.options.preserve_devices
 security_descriptor_copy_flags = var.task.options.security_descriptor_copy_flags
 task_queueing = var.task.options.task_queueing
 transfer_mode = var.task.options.transfer_mode
 uid = var.task.options.uid
 verify_mode = var.task.options.verify_mode
 }

 dynamic "excludes" {
 for_each = var.task.excludes != null ? [var.task.excludes]: []
 content {
 filter_type = excludes.value.filter_type
 value = excludes.value.value
 }
 }

 dynamic "includes" {
 for_each = var.task.includes != null ? [var.task.includes]: []
 content {
 filter_type = includes.value.filter_type
 value = includes.value.value
 }
 }

 dynamic "schedule" {
 for_each = var.task.schedule != null ? [var.task.schedule]: []
 content {
 schedule_expression = schedule.value.schedule_expression
 status = schedule.value.status
 }
 }

 dynamic "task_report_config" {
 for_each = var.task.task_report_config != null ? [var.task.task_report_config]: []
 content {
 output_type = task_report_config.value.output_type
 report_level = task_report_config.value.report_level
 s3_object_versioning = task_report_config.value.s3_object_versioning

 s3_destination {
 bucket_access_role_arn = task_report_config.value.s3_destination.bucket_access_role_arn
 s3_bucket_arn = task_report_config.value.s3_destination.s3_bucket_arn
 subdirectory = task_report_config.value.s3_destination.subdirectory
 }

 dynamic "report_overrides" {
 for_each = task_report_config.value.report_overrides != null ? [task_report_config.value.report_overrides]: []
 content {
 deleted_override = report_overrides.value.deleted_override
 skipped_override = report_overrides.value.skipped_override
 transferred_override = report_overrides.value.transferred_override
 verified_override = report_overrides.value.verified_override
 }
 }
 }
 }

 tags = merge(var.tags, var.task.tags)

 dynamic "timeouts" {
 for_each = var.timeouts.create != null ? [var.timeouts]: []
 content {
 create = timeouts.value.create
 }
 }

 lifecycle {
 precondition {
 condition = local.source_location_arn != null
 error_message = "task.source_location_key did not resolve to a location ARN; check that the key exists in var.locations, or set task.source_location_arn instead."
 }
 precondition {
 condition = local.destination_location_arn != null
 error_message = "task.destination_location_key did not resolve to a location ARN; check that the key exists in var.locations, or set task.destination_location_arn instead."
 }
 }
}
