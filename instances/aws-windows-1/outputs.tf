output "instance_id" {
  value = aws_instance.windows.id
}

output "public_ip" {
  value = aws_instance.windows.public_ip
}

output "rdp_host" {
  value       = aws_instance.windows.public_ip
  description = "Public IP to RDP to (port 3389)"
}

output "security_group_id" {
  value       = aws_security_group.windows.id
  description = "Security group created for the instance (if any)"
}
