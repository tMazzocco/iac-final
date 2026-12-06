# AWS auth for Terraform

Terraform needs an IAM user with an access key.
Permissions below are the minimum to build: VPC + subnets + internet gateway +
route tables + security groups, 4 EC2 instances, 2 Load Balancers (public + internal), plus the
Session Manager pieces: 1 IAM role + instance profile, 2 S3 buckets, the
session preferences document.

## 1. Create the user

IAM → **Users** → **Create user**

- name: `terraform-iac-final`
- console access: **unticked** (API only, no password)

## 2. Give it permissions

Two policies, both as JSON files in [`doc/iam/`](iam/):

| File | Policy name | Content |
|---|---|---|
| [`terraform-iac-infra.json`](iam/terraform-iac-infra.json) | `TerraformIacInfra` | EC2 / VPC, load balancers, `sts:GetCallerIdentity`. Resources `*` |
| [`terraform-iac-access.json`](iam/terraform-iac-access.json) | `TerraformIacAccess` | instance role, project buckets, session document, SSM sessions, ACM. Scoped resources |

`terraform-iac-access.json` contains `ACCOUNT_ID` placeholders: replace them
with your 12-digit account id. If you changed `project`, replace the
`esgi-iac-final` prefix too.

### Console

For each file: IAM → **Policies** → **Create policy** → **JSON** tab → paste
the file content → **Next** → name it as in the table → **Create policy**.
Then IAM → **Users** → `terraform-iac-final` → **Add permissions** →
**Attach policies directly** → tick both.

### CLI (from an admin profile, not the Terraform user)

```bash
ACCOUNT_ID=123456789012
sed "s/ACCOUNT_ID/$ACCOUNT_ID/g" doc/iam/terraform-iac-access.json > /tmp/access.json

aws iam create-policy --policy-name TerraformIacInfra  --policy-document file://doc/iam/terraform-iac-infra.json
aws iam create-policy --policy-name TerraformIacAccess --policy-document file:///tmp/access.json

aws iam attach-user-policy --user-name terraform-iac-final --policy-arn arn:aws:iam::$ACCOUNT_ID:policy/TerraformIacInfra
aws iam attach-user-policy --user-name terraform-iac-final --policy-arn arn:aws:iam::$ACCOUNT_ID:policy/TerraformIacAccess
```

Why the conditions in `TerraformIacAccess` matter: without them, this user could create a role,
attach `AdministratorAccess`, pass it to an instance and read admin
credentials from IMDS. `AttachOnlySsmCore` + `PassRoleToEc2Only` close that.


## 3. Access key — CLI only

User `terraform-iac` → **Security credentials** → **Create access key**.

- use case: **Command Line Interface (CLI)**
- tick the acknowledgement → **Next** → **Create access key**
- copy the secret or download the .csv now, it is shown once

Secret goes in `~/.aws/credentials` only. Never in the repo, a `.tf` file, or
`docker-compose.yml`.

## 4. Use it

Nothing to install on the host: the container already ships aws-cli, and it can
write the config itself. The `~/.aws` mount just has to be writable for that one
command.

1. In `docker-compose.yml`, comment out `read_only: true` under the `~/.aws`
   mount.
2. Create the folder and start the container:

```powershell
mkdir $HOME\.aws -Force
```

```powershell
docker compose up -d
```

3. Configure from inside — key id, secret, region `eu-north-1`, output `json`:

```powershell
docker compose exec iac aws configure
```

4. Put `read_only: true` back, then recreate so the container can no longer
   write your credentials:

```powershell
docker compose up -d --force-recreate
```

5. Check:

```powershell
docker compose exec iac aws sts get-caller-identity
```

Expected: ARN ending in `user/terraform-iac`.

This writes the `default` profile. For a named profile instead, use
`aws configure --profile iac` and add `AWS_PROFILE=iac` to a `.env` file in the
project root.

The credentials live on the host in `~/.aws`, outside the repo. Never put them
in a `.tf` file or in `docker-compose.yml`.
