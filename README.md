# Tisseo on AWS

Terraform and Ansible for the Tisseo demo app: a public load balancer in front
of two frontend VMs, which reach two backend VMs through an internal load
balancer. Everything runs in private subnets, with no SSH and no bastion.

The application code lives in another repository,
[Bruoche/mvp-tisseo](https://github.com/Bruoche/mvp-tisseo); Ansible installs
its GitHub releases.

## Documentation

| Doc | What it covers |
|---|---|
| [docker-tools.md](doc/docker-tools.md) | The tools container. Nothing to install on the host but Docker |
| [iam-auth.md](doc/iam-auth.md) | The AWS user Terraform runs as, and its permissions |
| [access-architecture.md](doc/access-architecture.md) | Why Session Manager instead of a bastion |
| [architecture.md](doc/architecture.md) | Address plan and request path, as diagrams |

## Layout

```
terraform/   network, load balancers, VMs, DNS, IAM, S3, SSM
ansible/     dynamic inventory, two roles (backend, frontend)
doc/         the docs above, plus the IAM policies as JSON
```

## Run it

Needs `terraform/terraform.tfvars`; copy
[terraform.tfvars.example](terraform/terraform.tfvars.example) and fill it in.

```
docker compose up -d
docker compose exec iac terraform -chdir=/work/terraform init
docker compose exec iac terraform -chdir=/work/terraform apply
```

Wait for the four VMs to register with Session Manager, then configure them:

```
docker compose exec iac aws ssm describe-instance-information --output table
docker compose exec iac ansible-playbook -i /work/ansible/inventory/aws_ec2.yml /work/ansible/site.yml
```

The app is then served at the `app_url` output.

## Tear it down

The stack bills by the hour, mostly the NAT gateway and the two load
balancers. Destroy it when you are done.

```
docker compose exec iac terraform -chdir=/work/terraform destroy
```
