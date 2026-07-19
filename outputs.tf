###############################################################################
# Primary outputs (id + arn) — the keystone DataSync task
###############################################################################

output "id" {
 description = "The DataSync task id (its ARN; the task's id attribute equals its ARN)."
 value = aws_datasync_task.this.id
}

output "arn" {
 description = <<EOT
The ARN of the DataSync task (cross-resource reference type:
arn:aws:datasync:<region>:<account>:task/task-xxxxxxxxxxxxxxxxx). Consumed by IAM
policies, EventBridge rules, and monitoring that start or watch task executions.
EOT
 value = aws_datasync_task.this.arn
}

output "name" {
 description = "The name of the DataSync task (null if AWS generated it)."
 value = aws_datasync_task.this.name
}

###############################################################################
# Task binding
###############################################################################

output "source_location_arn" {
 description = "ARN of the location bound as the task's source."
 value = aws_datasync_task.this.source_location_arn
}

output "destination_location_arn" {
 description = "ARN of the location bound as the task's destination."
 value = aws_datasync_task.this.destination_location_arn
}

###############################################################################
# Locations (child collections)
###############################################################################

output "location_arns" {
 description = <<EOT
Map of location key -> location ARN for every location this module created
(across the s3, efs, nfs, and smb maps). This is the lookup the task binds
against and the handle for reusing a location in another task.
EOT
 value = local.location_arns
}

output "location_ids" {
 description = "Map of location key -> location id for every location created (id equals the location ARN)."
 value = merge({ for k, v in aws_datasync_location_s3.this: k => v.id },
 { for k, v in aws_datasync_location_efs.this: k => v.id },
 { for k, v in aws_datasync_location_nfs.this: k => v.id },
 { for k, v in aws_datasync_location_smb.this: k => v.id },)
}

output "s3_location_arns" {
 description = "Map of key -> ARN for the S3 locations created by this module."
 value = { for k, v in aws_datasync_location_s3.this: k => v.arn }
}

output "efs_location_arns" {
 description = "Map of key -> ARN for the EFS locations created by this module."
 value = { for k, v in aws_datasync_location_efs.this: k => v.arn }
}

output "nfs_location_arns" {
 description = "Map of key -> ARN for the NFS locations created by this module."
 value = { for k, v in aws_datasync_location_nfs.this: k => v.arn }
}

output "smb_location_arns" {
 description = "Map of key -> ARN for the SMB locations created by this module."
 value = { for k, v in aws_datasync_location_smb.this: k => v.arn }
}

###############################################################################
# Agents (optional child collection)
###############################################################################

output "agent_arns" {
 description = "Map of agent key -> agent ARN for every agent created (empty for cloud-only transfers). Consumed by NFS/SMB on_prem_config / agent_arns."
 value = { for k, v in aws_datasync_agent.this: k => v.arn }
}

output "agent_ids" {
 description = "Map of agent key -> agent id (the agent ARN) for every agent created."
 value = { for k, v in aws_datasync_agent.this: k => v.id }
}

###############################################################################
# Tags
###############################################################################

output "tags_all" {
 description = "All tags on the DataSync task, including those inherited from provider default_tags (resource tags win on key conflict)."
 value = aws_datasync_task.this.tags_all
}
