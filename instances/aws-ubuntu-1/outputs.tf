output "instance_id" {
  value = aws_instance.ubuntu.id
}

output "public_ip" {
  value = aws_instance.ubuntu.public_ip
}

output "ssh_host" {
  value       = aws_instance.ubuntu.public_ip
  description = "Public IP to SSH to (port 22)"
}

output "ssh_command" {
  value       = "ssh -i /path/to/your-key.pem ubuntu@${aws_instance.ubuntu.public_ip}"
  description = "Example SSH command (replace key path)"
}

output "security_group_id" {
  value       = aws_security_group.ubuntu.id
  description = "Security group created for the instance"
}
