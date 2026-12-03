output "kubeconfig" {
  description = "Point kubectl at the cluster. PowerShell: $env:KUBECONFIG = terraform output -raw kubeconfig"
  value       = kind_cluster.this.kubeconfig_path
}

output "argocd_url" {
  value = "http://argocd.127.0.0.1.sslip.io"
}

output "dev_url" {
  value = "http://dev.127.0.0.1.sslip.io"
}

output "prod_url" {
  value = "http://app.127.0.0.1.sslip.io"
}

output "grafana_url" {
  value = "http://grafana.127.0.0.1.sslip.io"
}

output "password_commands" {
  description = "Read the generated passwords (Argo CD and Grafana user: admin)"
  value = {
    argocd  = "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
    grafana = "kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d"
    app     = "terraform output -raw admin_password"
  }
}

output "admin_password" {
  description = "Password of the canteen admin account (admin@campusbites.local)"
  value       = local.admin_password
  sensitive   = true
}
