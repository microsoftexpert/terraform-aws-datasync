###############################################################################
# Identity
###############################################################################

variable "name" {
 description = <<EOT
Name of the DataSync task (the keystone resource). Optional — leave null to let
AWS generate one — but a stable, human-meaningful name is strongly recommended so
the task is identifiable in the console, CloudWatch, and EventBridge triggers.
EOT
 type = string
 default = null
}

###############################################################################
# Task (keystone) — aws_datasync_task.this
#
# The task binds exactly one source location and one destination location. Each
# side is resolved EITHER from a location key created by this module
# (source_location_key / destination_location_key, looked up in the merged
# location-ARN map) OR from a raw ARN of a location managed elsewhere
# (source_location_arn / destination_location_arn). Supply exactly one form per
# side.
###############################################################################

variable "task" {
 description = <<EOT
Configuration for the keystone DataSync task (aws_datasync_task.this).

Binding (supply exactly one form per side):
 - source_location_key / destination_location_key: key of a location defined in
 var.locations (s3/efs/nfs/smb). Resolved to an ARN within the module.
 - source_location_arn / destination_location_arn: ARN of a pre-existing
 DataSync location managed outside this module.

 - cloudwatch_log_group_arn: ARN of a CloudWatch Log Group DataSync logs to.
 Wire from tf_mod_aws_cloudwatch_log_group. Required for log_level BASIC/TRANSFER.
 - task_mode: "BASIC" (default) or "ENHANCED" (S3<->S3 only, richer metrics).

 - excludes / includes: a single SIMPLE_PATTERN filter rule each. value is a
 "|"-delimited pattern string (e.g. "/folder1|/folder2").

 - schedule: periodic execution. schedule_expression is a cron/rate expression
 (e.g. "cron(0 12 ? * SUN,WED *)"); status defaults to ENABLED.

 - options: default execution behavior. Secure defaults are baked in
 (verify_mode = ONLY_FILES_TRANSFERRED for integrity; metadata preserved).
 log_level defaults to TRANSFER when a log group is supplied, else OFF.

 - task_report_config: optional task report written to an S3 bucket. Requires an
 IAM role (bucket_access_role_arn) able to write the report bucket.

 - tags: extra tags merged over var.tags for the task only.
EOT
 type = object({
 source_location_key = optional(string)
 source_location_arn = optional(string)
 destination_location_key = optional(string)
 destination_location_arn = optional(string)

 cloudwatch_log_group_arn = optional(string)
 task_mode = optional(string, "BASIC")

 excludes = optional(object({
 filter_type = optional(string, "SIMPLE_PATTERN")
 value = string
 }))
 includes = optional(object({
 filter_type = optional(string, "SIMPLE_PATTERN")
 value = string
 }))

 schedule = optional(object({
 schedule_expression = string
 status = optional(string)
 }))

 options = optional(object({
 atime = optional(string, "BEST_EFFORT")
 bytes_per_second = optional(number, -1)
 gid = optional(string, "INT_VALUE")
 log_level = optional(string)
 mtime = optional(string, "PRESERVE")
 object_tags = optional(string, "PRESERVE")
 overwrite_mode = optional(string, "ALWAYS")
 posix_permissions = optional(string, "PRESERVE")
 preserve_deleted_files = optional(string, "PRESERVE")
 preserve_devices = optional(string, "NONE")
 security_descriptor_copy_flags = optional(string)
 task_queueing = optional(string, "ENABLED")
 transfer_mode = optional(string, "CHANGED")
 uid = optional(string, "INT_VALUE")
 verify_mode = optional(string, "ONLY_FILES_TRANSFERRED")
 }), {})

 task_report_config = optional(object({
 s3_destination = object({
 bucket_access_role_arn = string
 s3_bucket_arn = string
 subdirectory = optional(string)
 })
 output_type = optional(string, "STANDARD")
 report_level = optional(string, "ERRORS_ONLY")
 s3_object_versioning = optional(string)
 report_overrides = optional(object({
 deleted_override = optional(string)
 skipped_override = optional(string)
 transferred_override = optional(string)
 verified_override = optional(string)
 }))
 }))

 tags = optional(map(string), {})
 })

 validation {
 condition = ((var.task.source_location_key != null) != (var.task.source_location_arn != null))
 error_message = "Set exactly one of task.source_location_key or task.source_location_arn."
 }

 validation {
 condition = ((var.task.destination_location_key != null) != (var.task.destination_location_arn != null))
 error_message = "Set exactly one of task.destination_location_key or task.destination_location_arn."
 }

 validation {
 condition = contains(["BASIC", "ENHANCED"], var.task.task_mode)
 error_message = "task.task_mode must be one of: BASIC, ENHANCED."
 }

 validation {
 condition = var.task.options.bytes_per_second >= -1
 error_message = "task.options.bytes_per_second must be -1 (unlimited) or a positive byte count."
 }

 validation {
 condition = contains(["BEST_EFFORT", "NONE"], var.task.options.atime)
 error_message = "task.options.atime must be one of: BEST_EFFORT, NONE."
 }

 validation {
 condition = contains(["NONE", "PRESERVE"], var.task.options.mtime)
 error_message = "task.options.mtime must be one of: NONE, PRESERVE."
 }

 validation {
 # AWS rule: atime BEST_EFFORT requires mtime PRESERVE; atime NONE requires mtime NONE.
 condition = ((var.task.options.atime == "BEST_EFFORT" && var.task.options.mtime == "PRESERVE") ||
 (var.task.options.atime == "NONE" && var.task.options.mtime == "NONE"))
 error_message = "Invalid atime/mtime combination: use atime=BEST_EFFORT with mtime=PRESERVE, or atime=NONE with mtime=NONE."
 }

 validation {
 condition = contains(["BOTH", "INT_VALUE", "NAME", "NONE"], var.task.options.gid)
 error_message = "task.options.gid must be one of: BOTH, INT_VALUE, NAME, NONE."
 }

 validation {
 condition = contains(["BOTH", "INT_VALUE", "NAME", "NONE"], var.task.options.uid)
 error_message = "task.options.uid must be one of: BOTH, INT_VALUE, NAME, NONE."
 }

 validation {
 condition = var.task.options.log_level == null || contains(["OFF", "BASIC", "TRANSFER"], coalesce(var.task.options.log_level, "OFF"))
 error_message = "task.options.log_level must be one of: OFF, BASIC, TRANSFER."
 }

 validation {
 condition = contains(["PRESERVE", "NONE"], var.task.options.object_tags)
 error_message = "task.options.object_tags must be one of: PRESERVE, NONE."
 }

 validation {
 condition = contains(["ALWAYS", "NEVER"], var.task.options.overwrite_mode)
 error_message = "task.options.overwrite_mode must be one of: ALWAYS, NEVER."
 }

 validation {
 condition = contains(["NONE", "PRESERVE"], var.task.options.posix_permissions)
 error_message = "task.options.posix_permissions must be one of: NONE, PRESERVE."
 }

 validation {
 condition = contains(["PRESERVE", "REMOVE"], var.task.options.preserve_deleted_files)
 error_message = "task.options.preserve_deleted_files must be one of: PRESERVE, REMOVE."
 }

 validation {
 condition = contains(["NONE", "PRESERVE"], var.task.options.preserve_devices)
 error_message = "task.options.preserve_devices must be one of: NONE, PRESERVE."
 }

 validation {
 condition = (var.task.options.security_descriptor_copy_flags == null ||
 contains(["NONE", "OWNER_DACL", "OWNER_DACL_SACL"], coalesce(var.task.options.security_descriptor_copy_flags, "NONE")))
 error_message = "task.options.security_descriptor_copy_flags must be one of: NONE, OWNER_DACL, OWNER_DACL_SACL."
 }

 validation {
 condition = contains(["ENABLED", "DISABLED"], var.task.options.task_queueing)
 error_message = "task.options.task_queueing must be one of: ENABLED, DISABLED."
 }

 validation {
 condition = contains(["CHANGED", "ALL"], var.task.options.transfer_mode)
 error_message = "task.options.transfer_mode must be one of: CHANGED, ALL."
 }

 validation {
 condition = contains(["NONE", "POINT_IN_TIME_CONSISTENT", "ONLY_FILES_TRANSFERRED"], var.task.options.verify_mode)
 error_message = "task.options.verify_mode must be one of: NONE, POINT_IN_TIME_CONSISTENT, ONLY_FILES_TRANSFERRED."
 }

 validation {
 condition = (var.task.schedule == null ||
 try(var.task.schedule.status, null) == null ||
 contains(["ENABLED", "DISABLED"], coalesce(try(var.task.schedule.status, null), "ENABLED")))
 error_message = "task.schedule.status must be one of: ENABLED, DISABLED."
 }

 validation {
 condition = (var.task.task_report_config == null ||
 contains(["SUMMARY_ONLY", "STANDARD"], coalesce(try(var.task.task_report_config.output_type, null), "STANDARD")))
 error_message = "task.task_report_config.output_type must be one of: SUMMARY_ONLY, STANDARD."
 }

 validation {
 condition = (var.task.task_report_config == null ||
 contains(["ERRORS_ONLY", "SUCCESSES_AND_ERRORS"], coalesce(try(var.task.task_report_config.report_level, null), "ERRORS_ONLY")))
 error_message = "task.task_report_config.report_level must be one of: ERRORS_ONLY, SUCCESSES_AND_ERRORS."
 }
}

###############################################################################
# Locations (child collections) — keyed for_each over map(object(...))
#
# Keys must be UNIQUE ACROSS all four location maps: the module merges them into
# a single key -> ARN map (the location_arns output) that the task binds against.
###############################################################################

variable "locations" {
 description = <<EOT
The DataSync locations this module creates, grouped by location type. Each group
is a map keyed by a stable, caller-chosen string; keys must be unique across ALL
four groups (they are merged into one key -> ARN map for task binding).

s3 — aws_datasync_location_s3
 - s3_bucket_arn: ARN of the S3 bucket (or access point). FORCE-NEW. From tf_mod_aws_s3_bucket.
 - subdirectory: prefix to read/write (e.g. "/data"). FORCE-NEW.
 - s3_config: { bucket_access_role_arn } — IAM role DataSync assumes to reach
 the bucket. From tf_mod_aws_iam_role; caller needs iam:PassRole.
 - s3_storage_class: storage class when used as a destination (optional).
 - agent_arns: S3-on-Outposts only (optional).

efs — aws_datasync_location_efs (EFS mount target must exist first)
 - efs_file_system_arn: ARN of the EFS file system. FORCE-NEW. From tf_mod_aws_efs.
 - ec2_config: { subnet_arn, security_group_arns } — where DataSync
 places ENIs. From tf_mod_aws_vpc / tf_mod_aws_security_group.
 - subdirectory: path within the file system (default "/"). FORCE-NEW.
 - access_point_arn: optional EFS access point ARN.
 - file_system_access_role_arn: optional IAM role for mount; required for TLS.
 - in_transit_encryption: "TLS1_2" or "NONE"; TLS1_2 requires file_system_access_role_arn.

nfs — aws_datasync_location_nfs (requires a deployed agent)
 - server_hostname: NFS server IP/DNS. FORCE-NEW.
 - subdirectory: exported path. FORCE-NEW.
 - on_prem_config: { agent_arns } — agent ARNs reaching the NFS server.
 - mount_options: { version } — AUTOMATIC | NFS3 | NFS4_0 | NFS4_1.

smb — aws_datasync_location_smb (requires a deployed agent)
 - server_hostname: SMB server IP/DNS. FORCE-NEW.
 - subdirectory: share path. FORCE-NEW.
 - user / password: credentials to mount the share. password is sensitive — prefer
 sourcing it from tf_mod_aws_secrets_manager via a sensitive var.
 - agent_arns: agent ARNs reaching the SMB server.
 - domain: optional Windows domain.
 - mount_options: { version } — AUTOMATIC | SMB2 | SMB3.

Each location also accepts a per-item tags map, merged over var.tags.
EOT
 type = object({
 s3 = optional(map(object({
 s3_bucket_arn = string
 subdirectory = string
 s3_config = object({
 bucket_access_role_arn = string
 })
 s3_storage_class = optional(string)
 agent_arns = optional(list(string))
 tags = optional(map(string), {})
 })), {})

 efs = optional(map(object({
 efs_file_system_arn = string
 ec2_config = object({
 subnet_arn = string
 security_group_arns = list(string)
 })
 subdirectory = optional(string, "/")
 access_point_arn = optional(string)
 file_system_access_role_arn = optional(string)
 in_transit_encryption = optional(string)
 tags = optional(map(string), {})
 })), {})

 nfs = optional(map(object({
 server_hostname = string
 subdirectory = string
 on_prem_config = object({
 agent_arns = list(string)
 })
 mount_options = optional(object({
 version = optional(string, "AUTOMATIC")
 }))
 tags = optional(map(string), {})
 })), {})

 smb = optional(map(object({
 server_hostname = string
 subdirectory = string
 user = string
 password = string
 agent_arns = list(string)
 domain = optional(string)
 mount_options = optional(object({
 version = optional(string, "AUTOMATIC")
 }))
 tags = optional(map(string), {})
 })), {})
 })
 default = {}

 validation {
 condition = length(setintersection(keys(var.locations.s3),
 keys(var.locations.efs),
 keys(var.locations.nfs),
 keys(var.locations.smb),)) == 0 && length(distinct(concat(keys(var.locations.s3),
 keys(var.locations.efs),
 keys(var.locations.nfs),
 keys(var.locations.smb),))) == length(concat(keys(var.locations.s3),
 keys(var.locations.efs),
 keys(var.locations.nfs),
 keys(var.locations.smb),))
 error_message = "Location keys must be unique across the s3, efs, nfs, and smb maps (they are merged into one key -> ARN map for task binding)."
 }

 validation {
 condition = alltrue([
 for k, v in var.locations.s3:
 v.s3_storage_class == null || contains(["STANDARD", "STANDARD_IA", "ONEZONE_IA", "INTELLIGENT_TIERING", "GLACIER", "GLACIER_INSTANT_RETRIEVAL", "DEEP_ARCHIVE", "OUTPOSTS"],
 coalesce(v.s3_storage_class, "STANDARD"))
 ])
 error_message = "locations.s3[*].s3_storage_class must be a valid S3 storage class (e.g. STANDARD, STANDARD_IA, GLACIER, DEEP_ARCHIVE)."
 }

 validation {
 condition = alltrue([
 for k, v in var.locations.efs:
 v.in_transit_encryption == null || contains(["NONE", "TLS1_2"], coalesce(v.in_transit_encryption, "NONE"))
 ])
 error_message = "locations.efs[*].in_transit_encryption must be NONE or TLS1_2."
 }

 validation {
 condition = alltrue([
 for k, v in var.locations.nfs:
 try(v.mount_options, null) == null || contains(["AUTOMATIC", "NFS3", "NFS4_0", "NFS4_1"], coalesce(try(v.mount_options.version, null), "AUTOMATIC"))
 ])
 error_message = "locations.nfs[*].mount_options.version must be one of: AUTOMATIC, NFS3, NFS4_0, NFS4_1."
 }

 validation {
 condition = alltrue([
 for k, v in var.locations.smb:
 try(v.mount_options, null) == null || contains(["AUTOMATIC", "SMB2", "SMB3"], coalesce(try(v.mount_options.version, null), "AUTOMATIC"))
 ])
 error_message = "locations.smb[*].mount_options.version must be one of: AUTOMATIC, SMB2, SMB3."
 }
}

###############################################################################
# Agents (optional child collection) — aws_datasync_agent
#
# Needed only for NFS/SMB (on-prem) locations. Cloud-only S3<->EFS transfers need
# no agent. Agent activation is one-time and the appliance must already be running
# and reachable (port 80) when Terraform supplies an ip_address.
###############################################################################

variable "agents" {
 description = <<EOT
Map of optional DataSync agents keyed by a stable caller string, each rendered as
one aws_datasync_agent. Leave empty for cloud-only (S3<->EFS) transfers.

 - activation_key: agent activation key. Conflicts with ip_address.
 - ip_address: agent IP from which Terraform retrieves the activation
 key during creation (port 80 reachable from the runner).
 - name: agent name. Defaults to the map key.
 - security_group_arns: SG ARNs protecting the agent's data-transfer ENIs (VPC endpoint).
 - subnet_arns: subnet ARNs for the agent's data-transfer ENIs (VPC endpoint).
 - vpc_endpoint_id: ID of the DataSync VPC interface endpoint the agent uses.
 - private_link_endpoint: private IP of the VPC endpoint used to fetch the activation key.
 - tags: extra tags merged over var.tags.

Supply exactly one of activation_key or ip_address per agent.
EOT
 type = map(object({
 activation_key = optional(string)
 ip_address = optional(string)
 name = optional(string)
 security_group_arns = optional(list(string))
 subnet_arns = optional(list(string))
 vpc_endpoint_id = optional(string)
 private_link_endpoint = optional(string)
 tags = optional(map(string), {})
 }))
 default = {}

 validation {
 condition = alltrue([
 for k, v in var.agents:
 (v.activation_key != null) != (v.ip_address != null)
 ])
 error_message = "Each agent must set exactly one of activation_key or ip_address."
 }
}

###############################################################################
# Universal tail
###############################################################################

variable "tags" {
 description = <<EOT
A map of tags to assign to all taggable resources created by this module (the
task, every location, and every agent). These merge with provider-level
default_tags; resource tags win on key conflict. Per-item tags (on a location,
agent, or the task) merge over and win against this map. The computed tags_all
output reflects the merged set on the task.
EOT
 type = map(string)
 default = {}
}

variable "timeouts" {
 description = <<EOT
Optional Terraform operation timeout for the DataSync task. DataSync task and
agent resources support only a create timeout (e.g. "10m").
EOT
 type = object({
 create = optional(string)
 })
 default = {}
}
