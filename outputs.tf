output "public_ip" {
  description = "Public address of the server"
  value       = aws_eip.server.public_ip
}

output "ssh_command" {
  description = "Connect to the server (adjust the key path)"
  value       = "ssh -i ~/.ssh/campusbites ubuntu@${aws_eip.server.public_ip}"
}

output "argocd_url" {
  value = "http://argocd.${aws_eip.server.public_ip}.sslip.io"
}

output "dev_url" {
  value = "http://dev.${aws_eip.server.public_ip}.sslip.io"
}

output "prod_url" {
  value = "http://app.${aws_eip.server.public_ip}.sslip.io"
}

output "grafana_url" {
  description = "Grafana (user admin). Deployed by the monitoring application of the config repo"
  value       = "http://grafana.${aws_eip.server.public_ip}.sslip.io"
}

output "password_commands" {
  description = "Run these on the server to read the generated passwords (they are never printed by Terraform or the bootstrap)"
  value = {
    argocd  = "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
    grafana = "kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d"
  }
}

output "next_step" {
  value = "Wait about 8 minutes for the bootstrap. If the IP changed, run ./scripts/configure.sh <public_ip> in the config repo and merge that change"
}
