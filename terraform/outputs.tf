output "linux_public_ip" {
  value = aws_instance.linux.public_ip
}

output "windows_public_ip" {
  value = aws_instance.windows.public_ip
}

output "ssh_command" {
  value = "ssh -i ../.keys/${var.key_name}.pem ec2-user@${aws_instance.linux.public_ip}"
}

output "web_url" {
  value = "http://${aws_instance.linux.public_ip}"
}
