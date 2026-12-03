variable "cluster_name" {
  description = "Name of the local kind cluster"
  type        = string
  default     = "campusbites"
}

variable "node_image" {
  description = "Optional kindest/node image (Kubernetes version). Leave empty for the default of the kind provider"
  type        = string
  default     = null
}

variable "config_repo_url" {
  description = "GitOps config repository that Argo CD follows"
  type        = string
  default     = "https://github.com/ShahHunain/campusbites-config.git"
}

variable "config_repo_revision" {
  description = "Branch, tag or commit of the config repo that Argo CD follows"
  type        = string
  default     = "main"
}

variable "admin_password" {
  description = "Password of the seeded canteen admin account. Leave empty to generate one (terraform output -raw admin_password)"
  type        = string
  default     = null
  sensitive   = true
}

variable "argocd_chart_version" {
  description = "argo-cd Helm chart version"
  type        = string
  default     = "10.11.7"
}

variable "argocd_image_tag" {
  description = "Argo CD version, the same as on the AWS server"
  type        = string
  default     = "v3.5.9"
}

variable "argocd_apps_chart_version" {
  description = "argocd-apps Helm chart version (creates the root application)"
  type        = string
  default     = "2.0.10"
}

variable "traefik_chart_version" {
  description = "Traefik Helm chart version (k3s on AWS also uses Traefik)"
  type        = string
  default     = "42.4.3"
}

variable "metrics_server_chart_version" {
  description = "metrics-server Helm chart version (needed by the autoscalers)"
  type        = string
  default     = "3.14.0"
}
