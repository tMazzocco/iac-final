# Admin access: Session Manager

No instance has a public IP, and no security group allows port 22 from
anywhere. Admin access goes through AWS Systems Manager Session Manager.
Ansible uses the same channel. Sessions are recorded to S3.

| | Choice |
|---|---|
| Primary access | Session Manager (SSM agent, preinstalled on AL2023) |
| Ansible transport | `community.aws.aws_ssm` connection plugin, files through S3 |
| Session recording | S3 bucket, SSE-S3, 7 days |
| Break-glass | none yet (see section 3) |
| SSH keys | none, anywhere |
| Inbound rules on the VMs | none for admin access |

## 1. Why

[SEC06-BP03](https://docs.aws.amazon.com/wellarchitected/2025-02-25/framework/sec_protect_compute_reduce_manual_management.html)
names Session Manager, asks for interactive access to be reduced and logged,
and for ports 22 and 3389 to stay closed in security groups.

The SSM agent dials out to `ssm`, `ssmmessages` and `ec2messages` on 443,
through the NAT. Nothing connects inward, so the instance security groups need
no ingress rule for administration. Access is granted by IAM
(`ssm:StartSession`), not by network position, and every session is in
CloudTrail and transcribed to S3.

Compared with the bastion it replaces: no internet-facing host to patch, no
`admin_cidr` to keep up to date, no private key to distribute or leak.

Application traffic follows the classic three tiers; only the public ALB is
reachable from the internet:

```
Internet -80/443-> public ALB -80-> frontend -8080-> internal ALB -8080-> backend
```

## 2. What is built

| File | Content |
|---|---|
| `network.tf` | VPC, 2 public + 2 private subnets, 1 NAT. Public subnets no longer auto-assign public IPs |
| `security.tf` | public ALB, frontend, internal ALB, backend SGs. Each tier accepts only the one before it. No SSH rule anywhere |
| `iam.tf` | role `iac-<project>-ec2`: `AmazonSSMManagedInstanceCore` + inline policy on the two buckets, instance profile |
| `storage.tf` | 2 buckets, see below |
| `ssm.tf` | `SSM-SessionManagerRunShell` document: session logs to S3 |
| `compute.tf` | `aws_instance.frontend` and `aws_instance.backend` (2 each), private subnets across both AZs, instance profile, IMDSv2, no key pair, `Role` tag |
| `alb.tf` | internet-facing ALB → frontend target group, optional HTTPS |
| `alb_internal.tf` | internal ALB in the private subnets → backend target group on 8080, health check `/health` |
| `outputs.tf` | public URL, internal API URL, instance ids, bucket names |

Buckets, named `<project>-<purpose>-<account id>` (bucket names are global):

| Bucket | Purpose | Expiry |
|---|---|---|
| `ssm-transfer` | Ansible file transfer: the plugin has no scp, every module goes container → S3 → instance | 1 day |
| `session-logs` | transcripts of interactive sessions | `session_log_retention_days` (7) |

Both: SSE-S3 (not KMS, see section 4), public access blocked, TLS-only bucket
policy, `force_destroy` so `terraform destroy` doesn't stall.

`SSM-SessionManagerRunShell` exists once per account and region. If someone
already saved Session Manager preferences in the console, creation fails: set
`manage_session_preferences = false`, or `terraform import` it.

## 3. Drawbacks

State these before being asked.

| Drawback | Answer |
|---|---|
| All 4 VMs carry IAM credentials via the instance profile. An SSRF or RCE yields an AWS identity, not just a shell | IMDSv2 required, role limited to `AmazonSSMManagedInstanceCore` + the two buckets. Reduced, not removed — the price of agent-based access |
| Terraform gains an escalation surface: `iam:AttachRolePolicy` + `iam:PassRole` unscoped is the classic path to admin | Terraform user scoped to `iac-*` roles, one allowlisted managed policy, `PassRole` to EC2 only (see [iam-auth.md](iam-auth.md)) |
| Access depends on in-instance software: if the agent dies or loses its route, there is no way in | accepted for now. Fallback is to terminate and recreate the instance (stateless, Ansible rebuilds it). An EC2 Instance Connect Endpoint can be added later as break-glass |
| Admin access coupled to the data path: the agent needs outbound 443 through the NAT | accepted. Swapping the NAT for VPC endpoints would need 3 interface endpoints at about the same cost |
| Ansible is slower: every file push goes through S3, no pipelining or ControlPersist | accepted. 4 hosts |
| An SSM outage in `eu-north-1` blocks admin access | accepted, same answer as the agent row |
| Port forwarding sessions are not transcribed | AWS limitation; still in CloudTrail |
| The internal ALB costs about as much as the public one for 2 small backends | accepted: stable DNS name for the frontend, real health checks, and the backend SG accepts only the internal ALB |

## 4. Ansible

Not written yet. Target layout:

```
ansible/
  ansible.cfg              inventory path, interpreter_python
  inventory/aws_ec2.yml    dynamic, hostnames: instance-id, groups from tags.Role
  group_vars/all.yml       connection plugin, bucket, become
  site.yml
  roles/frontend/          calls the API at terraform output api_internal_url
  roles/backend/           Go API, port 8080, must answer GET /health with 200
```

`inventory/aws_ec2.yml`:

```yaml
plugin: amazon.aws.aws_ec2
regions:
  - eu-north-1

filters:
  tag:Project: esgi-iac-final
  instance-state-name: running

hostnames:
  - instance-id

keyed_groups:
  - key: tags.Role
    prefix: role
```

`group_vars/all.yml` (bucket name from `terraform output ssm_transfer_bucket`):

```yaml
ansible_connection: community.aws.aws_ssm
ansible_aws_ssm_region: eu-north-1
ansible_aws_ssm_bucket_name: esgi-iac-final-ssm-transfer-<account id>
ansible_aws_ssm_bucket_sse_mode: AES256
ansible_become: true
ansible_become_method: sudo
```

`become` is not optional: the session lands as `ssm-user`, not root.

Keep SSE-S3 (`AES256`), not KMS. With KMS both the container and the instance
role need `kms:Decrypt` and `kms:GenerateDataKey`, and the failure shows up as
an opaque AccessDenied during file transfer.

Stops working with this connection plugin: `synchronize` (rsync over SSH),
anything using an SSH control socket, `ansible_user` logic.

The container writes to S3 with your IAM user's key; the instance fetches
through presigned URLs or its own role (both are granted). If either half is
missing, the session opens cleanly and every task fails on file transfer.

## 5. Order

One step at a time, each ends in a check.

| # | Step | Check |
|---|---|---|
| 1 | IAM policies from [`doc/iam/`](iam/) ([iam-auth.md](iam-auth.md)) | `aws sts get-caller-identity` |
| 2 | `docker compose up -d --build` | `session-manager-plugin --version` |
| 3 | `terraform apply` | no instance has a public IP |
| 4 | wait ~2 min | `aws ssm describe-instance-information` lists 4 instances |
| 5 | `aws ssm start-session --target i-...` | shell as `ssm-user`; transcript in the logs bucket after `exit` |
| 6 | Ansible | `ansible -i inventory/aws_ec2.yml all -m ping` |
| 7 | app deployed | both target groups healthy; `curl` the public ALB DNS name |

Step 4 is the real checkpoint. The agent registers only if the instance profile
is attached and the NAT route works. Both fail silently: the instance boots
fine and never appears. Check the instance's system log
(`aws ec2 get-console-output`) since there is no other way in.

## Sources

- [SEC06-BP03 Reduce manual management and interactive access](https://docs.aws.amazon.com/wellarchitected/2025-02-25/framework/sec_protect_compute_reduce_manual_management.html)
- [AWS Systems Manager Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager.html)
- [Toward a bastion-less world](https://aws.amazon.com/blogs/infrastructure-and-automation/toward-a-bastion-less-world/)
