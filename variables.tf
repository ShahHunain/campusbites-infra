variable "region" {
  description = "AWS region to deploy into. The project server runs in ap-southeast-2 (Sydney): the account allows the free-plan instance type there"
  type        = string
  default     = "ap-southeast-2"
}

variable "instance_type" {
  description = "Server size. m7i-flex.large (2 vCPU, 8 GB) is covered by the AWS Free plan for accounts created after 15 July 2025"
  type        = string
  default     = "m7i-flex.large"
}

variable "volume_size_gb" {
  description = "Disk size in GB"
  type        = number
  default     = 30
}

variable "ssh_public_key" {
  description = "Contents of your public SSH key file (for example ~/.ssh/campusbites.pub)"
  type        = string

  validation {
    condition     = startswith(var.ssh_public_key, "ssh-")
    error_message = "Paste the PUBLIC key (the .pub file), which starts with ssh-ed25519 or ssh-rsa."
  }
}

variable "ssh_allowed_cidrs" {
  description = "Who may connect over SSH. Default is anyone (key login only); restrict it to your own IPs if you can"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "config_repo_url" {
  description = "HTTPS URL of the GitOps config repository (must be public so Argo CD can read it)"
  type        = string
}

variable "config_repo_revision" {
  description = "Branch Argo CD follows"
  type        = string
  default     = "main"
}

variable "admin_password" {
  description = "Password of the seeded canteen admin account (use letters and numbers, at least 8 characters)"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.admin_password) >= 8 && can(regex("[A-Za-z]", var.admin_password)) && can(regex("[0-9]", var.admin_password)) && can(regex("^[A-Za-z0-9]+$", var.admin_password))
    error_message = "Use only letters and numbers, at least 8 characters, with at least one letter and one number."
  }
}

variable "k3s_version" {
  description = "k3s release to install"
  type        = string
  default     = "v1.36.6+k3s1"
}

variable "argocd_version" {
  description = "Argo CD release to install"
  type        = string
  default     = "v3.5.9"
}

variable "availability_zone" {
  description = "Optional. Pin the server to one availability zone, for example ap-southeast-2a, if AWS says the instance type is not offered where it placed the server"
  type        = string
  default     = null
}

variable "subnet_id" {
  description = "Optional. Use this subnet instead of looking one up. Needed only if your account may not list subnets"
  type        = string
  default     = null
}

variable "ami_id" {
  description = "Optional. Use this machine image instead of looking up the latest Ubuntu 24.04. Needed only if your account may not list images"
  type        = string
  default     = null
}
