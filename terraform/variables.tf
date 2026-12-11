variable "student" {
  description = "Your lab name (namespace). Lowercase letters/digits."
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,15}$", var.student))
    error_message = "student must be 2-16 chars, lowercase letters/digits, starting with a letter."
  }
}

variable "region" {
  type    = string
  default = "us-west-2"
}

variable "key_name" {
  description = "Name of the EC2 key pair created by 'make key'."
  type        = string
}

variable "my_cidr" {
  description = "Only this CIDR may reach SSH/HTTP/RDP (your public IP as /32)."
  type        = string
  validation {
    condition     = can(cidrhost(var.my_cidr, 0)) && var.my_cidr != "0.0.0.0/0"
    error_message = "my_cidr must be a valid CIDR and must not be 0.0.0.0/0."
  }
}

variable "linux_instance_type" {
  type    = string
  default = "t3.micro" # free-tier eligible
  validation {
    condition     = contains(["t3.micro", "t3.small", "t3a.micro", "t2.micro", "t4g.micro", "t4g.small"], var.linux_instance_type)
    error_message = "Pick a small burstable type: t3.micro, t3.small, t3a.micro, t2.micro, t4g.micro, t4g.small."
  }
}

variable "windows_instance_type" {
  type    = string
  default = "t3.micro" # Windows is x86 only; t3.small is smoother but costs 2x
  validation {
    condition     = contains(["t3.micro", "t3.small", "t3a.micro", "t2.micro"], var.windows_instance_type)
    error_message = "Windows needs an x86 type: t3.micro, t3.small, t3a.micro, t2.micro."
  }
}

variable "ssm_profile" {
  description = "Instance profile that lets the instances register with SSM Session Manager (created by the instructor). Empty = none."
  type        = string
  default     = "ec2lab-ssm-profile"
}

variable "architecture" {
  description = "x86_64 or arm64 (arm64 only with t4g.* Linux types)."
  type        = string
  default     = "x86_64"
  validation {
    condition     = contains(["x86_64", "arm64"], var.architecture)
    error_message = "architecture must be x86_64 or arm64."
  }
}
