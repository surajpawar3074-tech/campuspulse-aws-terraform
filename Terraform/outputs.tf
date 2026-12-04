#ALB URL, server IPs, SSH commands, RDS endpoint.

output "load_balancer_url" {
  description = "Open this in your browser"
  value       = "http://${aws_lb.web.dns_name}"
}
output "web1_public_ip" {
  value = aws_instance.web1.public_ip
}
output "web2_public_ip" {
  value = aws_instance.web2.public_ip
}
output "ssh_web1" {
  value = "ssh -i ${var.key_name}.pem ec2-user@${aws_instance.web1.public_ip}"
}
output "ssh_web2" {
  value = "ssh -i ${var.key_name}.pem ec2-user@${aws_instance.web2.public_ip}"
}
output "rds_endpoint" {
  value = aws_db_instance.postgres.address
}

