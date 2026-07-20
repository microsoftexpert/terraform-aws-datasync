# terraform-aws-datasync — SCOPE

Composite module for an AWS DataSync transfer: a DataSync task plus its source and
destination locations (S3 / EFS / NFS / SMB) and an optional on-prem agent. A
single module call wires a complete, encrypted-in-transit data-movement pipeline
aligned with the Casey's (NPI / GLBA / FCA) baseline.

- **Module type:** Composite
- **Primary resource (keystone):** `aws_datasync_task.this`

## In-scope resources

The module manages **all** of the following (allow-list):

- `aws_datasync_task` — keystone (binds a source and destination location)
- `aws_datasync_location_s3` — S3 location (keyed `for_each`)
- `aws_datasync_location_efs` — EFS location (keyed `for_each`)
- `aws_datasync_location_nfs` — NFS location (keyed `for_each`)
- `aws_datasync_location_smb` — SMB location (keyed `for_each`)
- `aws_datasync_agent` — optional on-prem/EC2 agent (activation key)

## Out-of-scope resources (consumed by reference)

Referenced by `arn`/`id`, never created here:

- S3 bucket access IAM role for the S3 location — `s3_bucket_access_role_arn` (from `terraform-aws-iam-role`)
- S3 bucket being read/written — `s3_bucket_arn` (from `terraform-aws-s3-bucket`)
- EFS file system + access point — `efs_file_system_arn` (from `terraform-aws-efs`)
- CloudWatch Log Group for task logging — `cloudwatch_log_group_arn` (from `terraform-aws-cloudwatch-log-group`)
- Mount-target subnet + security groups for EFS locations — by ARN (`terraform-aws-vpc` / `terraform-aws-security-group`)
- KMS keys protecting the underlying storage — by ARN

## Consumes

| Input | Type | Source module |
|---|---|---|
| `locations.s3[*].s3_config.bucket_access_role_arn` | `string` (IAM role ARN) | `terraform-aws-iam-role` |
| `locations.s3[*].s3_bucket_arn` | `string` (bucket ARN) | `terraform-aws-s3-bucket` |
| `locations.efs[*].efs_file_system_arn` | `string` (EFS ARN) | `terraform-aws-efs` |
| `locations.efs[*].ec2_config.subnet_arn` | `string` (subnet ARN) | `terraform-aws-vpc` |
| `locations.efs[*].ec2_config.security_group_arns` | `list(string)` (SG ARNs) | `terraform-aws-security-group` |
| `task.cloudwatch_log_group_arn` | `string` (log group ARN) | `terraform-aws-cloudwatch-log-group` |

## Required IAM permissions

Least-privilege actions the Terraform identity needs:

| Action | Required for |
|---|---|
| `datasync:CreateTask`, `datasync:UpdateTask`, `datasync:DeleteTask`, `datasync:DescribeTask` | Task lifecycle |
| `datasync:CreateLocationS3`, `datasync:CreateLocationEfs`, `datasync:CreateLocationNfs`, `datasync:CreateLocationSmb` | Location creation |
| `datasync:DeleteLocation`, `datasync:DescribeLocation*` | Location lifecycle/read |
| `datasync:CreateAgent`, `datasync:DeleteAgent`, `datasync:DescribeAgent` | Optional agent |
| `datasync:TagResource`, `datasync:UntagResource`, `datasync:ListTagsForResource` | Tagging |
| `iam:PassRole` (on the S3 `bucket_access_role_arn`) | **Required** — passes the bucket-access role to the S3 location |
| `iam:CreateServiceLinkedRole` (for `datasync.amazonaws.com`) | First-use SLR `AWSServiceRoleForDataSync` |
| `ec2:DescribeNetworkInterfaces`, `ec2:CreateNetworkInterface`, `ec2:DeleteNetworkInterface`, `ec2:DescribeSubnets`, `ec2:DescribeSecurityGroups` | EFS-location ENI placement |
| `logs:DescribeLogGroups`, `logs:PutResourcePolicy` | Task logging to CloudWatch |

DataSync uses the service-linked role `AWSServiceRoleForDataSync` for task execution;
the per-location S3 role is passed via `iam:PassRole`.
(docs.aws.amazon.com/datasync/latest/userguide/using-service-linked-roles-service-action-2.html)

## AWS Prerequisites

- **Service-linked role:** `AWSServiceRoleForDataSync` (auto-created on first use; needs `iam:CreateServiceLinkedRole`).
- **S3 location role:** an IAM role assumable by `datasync.amazonaws.com` granting `s3:ListBucket` / `s3:GetObject` / `s3:PutObject` on the bucket — wire `bucket_access_role_arn` from `terraform-aws-iam-role`; caller needs `iam:PassRole`.
- **EFS locations:** require a mount-target subnet ARN and security-group ARNs (DataSync creates ENIs in that subnet).
- **NFS/SMB locations:** require a **deployed DataSync agent** (on-prem VMware/Hyper-V/KVM or EC2) and its activation key; cloud-only S3↔EFS transfers do not need an agent. Agent activation from an `ip_address` requires the appliance reachable on **port 80** at apply time.
- **Enhanced task mode:** `task_mode = "ENHANCED"` is **S3 → S3 only** (richer per-object metrics); incompatible with EFS/NFS/SMB locations.
- **CloudWatch logging:** a log group and a resource policy allowing DataSync to write to it.
- **Quotas:** soft limits on tasks, task executions, and agents per account/region (raisable via Service Quotas). A single location can have up to **4 Basic-mode** and **4 Enhanced-mode** agents assigned; per-task throughput, filter-count, and (Basic mode) ~20M-files-per-execution limits apply. (docs.aws.amazon.com/datasync/latest/userguide/datasync-limits.html)

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Task id | scheduling / EventBridge triggers |
| `arn` | Task ARN — cross-resource reference type | IAM policies, EventBridge, monitoring |
| `name` | Task name | CLI / console references |
| `source_location_arn` | Source location ARN | wiring/audit |
| `destination_location_arn` | Destination location ARN | wiring/audit |
| `location_arns` | Map of key → location ARN | task binding, reuse across tasks |
| `agent_arns` | Map of key → agent ARN | NFS/SMB location wiring |
| `tags_all` | All tags incl. provider `default_tags` | governance/audit |

## Provider gotchas

- **Location `subdirectory` / endpoint fields are FORCE-NEW.** Most location identity
  attributes (bucket ARN, server hostname, subdirectory, EFS file-system ARN) cannot
  be changed in place; editing them recreates the location (and the task binding).
- **`iam:PassRole` confused-deputy risk.** The S3 bucket-access role should constrain
  `aws:SourceAccount` / `aws:SourceArn` in its trust policy; DataSync task reports also
  require an S3-writable role. (docs.aws.amazon.com/datasync/latest/userguide/creating-task-report.html)
- **EFS-location ENIs / destroy ordering.** DataSync creates ENIs in the EFS mount-target
  subnet; the location must be deleted before the subnet/SG, or destroy fails on dependent ENIs.
- **Agent activation is one-time.** `aws_datasync_agent` consumes an `activation_key`
  obtained from the running appliance; the agent must already be reachable.
- **`tags` vs `tags_all`.** `var.tags` flows to each taggable resource's `tags`; `tags_all` is the computed merge of resource tags over provider `default_tags` (resource tags win). `default_tags` is the **caller's** provider-block concern, never set in the module.
- **`arn` is the cross-resource reference type** (`arn:aws:datasync:<region>:<account>:task/task-xxxx`).
- **No us-east-1 constraint** — DataSync is regional.

## Secure-by-default decisions

| Posture | Default | Opt-out |
|---|---|---|
| In-transit encryption | TLS enforced by DataSync between agent and AWS (always on) | n/a |
| Verification | task `verify_mode = "ONLY_FILES_TRANSFERRED"` (integrity check) | `verify_mode` override |
| Overwrite safety | `overwrite_mode = "ALWAYS"` configurable; preserve metadata defaults on | `options` overrides |
| Logging | task logs to a supplied CloudWatch Log Group (`log_level = "TRANSFER"`) | `log_level = "OFF"` (discouraged) |
| Least-privilege transfer role | S3 role scoped to the specific bucket via `iam:PassRole` | caller's role policy |

## Design decisions

- One composite owns the task and all four location types plus the optional agent so
  callers wire an end-to-end transfer from a single call.
- Each location type is a `map(object(...))` keyed by a stable caller string and
  rendered via `for_each` — no `count`; the task references locations by key→ARN.
- The agent and NFS/SMB locations are optional (empty maps) and rendered via `dynamic`
  blocks — cloud-only S3↔EFS transfers need neither.
- Buckets, file systems, IAM roles, subnets, and security groups are referenced by
  ARN, keeping the module's blast radius to DataSync's own resources.
