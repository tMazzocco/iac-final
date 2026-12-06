variable "project" {
  type        = string
  description = "Project tag for every resource"
  nullable    = false
}

variable "aws_region" {
  type        = string
  description = "Region for all resources dependant on the IAM"
  default     = "eu-north-1"
}

variable "vpc_cidr" {
  type        = string
  description = "CIDR block for the VPC"
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block, e.g. 10.0.0.0/16."
  }
}

variable "azs" {
  type        = list(string)
  description = "Availability zones; the ALB requires at least two"

  validation {
    # Necessry for the LB / HA
    condition     = length(var.azs) >= 2
    error_message = "At least two AZs are required or CreateLoadBalancer fails."
  }
}

variable "public_subnet_cidrs" {
  type        = list(string)
  description = "One public subnet CIDR per AZ; holds the ALB and NAT only"

  validation {
    # 1 AZ == 1 SubNet
    condition     = length(var.public_subnet_cidrs) == length(var.azs)
    error_message = "public_subnet_cidrs must have exactly one entry per AZ."
  }
}

variable "private_subnet_cidrs" {
  type        = list(string)
  description = "One private subnet CIDR per AZ; holds the frontend and backend VMs"

  validation {
    # # 1 AZ == 1 SubNet
    condition     = length(var.private_subnet_cidrs) == length(var.azs)
    error_message = "private_subnet_cidrs must have exactly one entry per AZ."
  }
}

variable "instance_type" {
  type        = string
  description = "Instance type for all VMs"
  # Nano was to small for the SSM ; Micro is 1Gb
  default = "t3.micro"

  validation {
    # Should change for real prod builds but don't need more for our current use 
    condition     = contains(["t3.nano", "t3.micro", "t3.small"], var.instance_type)
    error_message = "Only t3.nano, t3.micro or t3.small are allowed (cost fuse)."
  }
}

# Should be empty before the first run
variable "ami_id" {
  type        = string
  description = "AMI to use; empty means look up the latest Amazon Linux 2023"
  default     = ""

  validation {
    condition     = var.ami_id == "" || can(regex("^ami-[0-9a-f]{8,17}$", var.ami_id))
    error_message = "ami_id must be empty or a valid ami-xxxxxxxx identifier."
  }
}

variable "frontend_count" {
  type        = number
  description = "Number of frontend VMs behind the ALB"
  default     = 2

  validation {
    # Just in case ...
    condition     = var.frontend_count >= 1 && var.frontend_count <= 4
    error_message = "frontend_count must be between 1 and 4."
  }
}

variable "backend_count" {
  type        = number
  description = "Number of backend VMs"
  default     = 2

  validation {
    condition     = var.backend_count >= 1 && var.backend_count <= 4
    error_message = "backend_count must be between 1 and 4."
  }
}

variable "enable_https" {
  type        = bool
  description = "Add the 443 listener and the ACM certificate; 80 then redirects"
  default     = false

  validation {
    condition     = var.enable_https == false || var.domain_name != ""
    error_message = "enable_https requires domain_name to be set."
  }
}

variable "domain_name" {
  type        = string
  description = "Domain served by the ALB, empty while HTTPS is off"
  default     = ""

  validation {
    condition     = var.domain_name == "" || can(regex("^[a-z0-9-]+([.][a-z0-9-]+)+$", var.domain_name))
    error_message = "domain_name must be empty or a valid lowercase DNS name."
  }
}

# ---------- Session Manager ----------

# 7 for dev, more for prod, probably even a year ?
variable "session_log_retention_days" {
  type        = number
  description = "Days before Session Manager transcripts are deleted from the log bucket"
  default     = 7

  validation {
    condition     = var.session_log_retention_days >= 1
    error_message = "session_log_retention_days must be at least 1."
  }
}

# Only one SSM can be created per region, that's why the parametter exist
variable "manage_session_preferences" {
  type        = bool
  description = "Create the account-wide SSM-SessionManagerRunShell document (one per region); false if it already exists"
  default     = true
}

variable "internal_domain" {
  type        = string
  description = "Private DNS zone, resolvable only inside the VPC"
  default     = "tisseo.internal"
}
