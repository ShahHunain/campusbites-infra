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
  description = "Available once the monitoring stack is added to the config repo"
  value       = "http://grafana.${aws_eip.server.public_ip}.sslip.io"
}

output "next_step" {
  value = "Wait about 8 minutes for the bootstrap, then run ./scripts/configure.sh in the config repo with this IP"
}
