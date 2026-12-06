# Architecture diagrams

## Address plan

Two availability zones, one public and one private `/24` in each. Public and
private differ only by route table: public sends `0.0.0.0/0` to the internet
gateway, private sends it to the NAT gateway. No instance has a public IP.

![VPC address plan](img/vpc-ip-plan.png)

Source: [`terraform/network.tf`](../terraform/network.tf),
CIDRs in [`terraform/terraform.tfvars.example`](../terraform/terraform.tfvars.example).

## Request path

The browser reaches only the public load balancer. The frontend renders server
side and calls the backend itself, through the internal load balancer at
`api.tisseo.internal` — a private Route 53 name that resolves inside the VPC
only.

![Request path](img/request-path.png)

Source: [`terraform/alb.tf`](../terraform/alb.tf),
[`terraform/alb_internal.tf`](../terraform/alb_internal.tf),
[`terraform/dns.tf`](../terraform/dns.tf).

Security group rules for each hop are in
[`terraform/security.tf`](../terraform/security.tf): every internal rule
references another security group, never a CIDR, and no rule anywhere allows
port 22.

---

## Regenerating the pictures

The PNGs are rendered from the SVGs beside them, at 2x scale for print, with
headless Chrome (no converter needed in the tools container):

```powershell
& "C:/Program Files/Google/Chrome/Application/chrome.exe" --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=2 --default-background-color=FFFFFFFF --window-size=680,410 --screenshot="doc/img/vpc-ip-plan.png" "doc/img/vpc-ip-plan.svg"
```

```powershell
& "C:/Program Files/Google/Chrome/Application/chrome.exe" --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=2 --default-background-color=FFFFFFFF --window-size=680,550 --screenshot="doc/img/request-path.png" "doc/img/request-path.svg"
```

`--window-size` must match the SVG's own width and height, or the picture is
cropped or padded. Edit the SVG, re-run, commit both.
