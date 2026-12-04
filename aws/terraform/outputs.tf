# ==============================================================================
# AWS VoIP Lab - Outputs
# ==============================================================================

# ------------------------------------------------------------------------------
# Network
# ------------------------------------------------------------------------------

output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.voip_vpc.id
}

output "signaling_sg_id" {
  description = "Edge security group ID"
  value       = aws_security_group.edge.id
}

output "core_sg_id" {
  description = "Core security group ID"
  value       = aws_security_group.core.id
}

# ------------------------------------------------------------------------------
# Edge VM (OpenSIPS + RTPEngine)
# ------------------------------------------------------------------------------

output "signaling_instance_id" {
  description = "Edge VM instance ID"
  value       = aws_instance.signaling_vm.id
}

output "signaling_private_ip" {
  description = "Edge VM private IP"
  value       = aws_instance.signaling_vm.private_ip
}

output "signaling_public_ip" {
  description = "Elastic IP for edge (reaches edge only once attached)"
  value       = aws_eip.signaling_eip.public_ip
}

# ------------------------------------------------------------------------------
# Core VM (FreeSWITCH, private only)
# ------------------------------------------------------------------------------

output "core_instance_id" {
  description = "Core VM instance ID"
  value       = aws_instance.core_vm.id
}

output "core_private_ip" {
  description = "Core VM private IP"
  value       = aws_instance.core_vm.private_ip
}

# ------------------------------------------------------------------------------
# SSH
# ------------------------------------------------------------------------------

output "ssh_signaling" {
  description = "SSH to edge"
  value       = "ssh -i ~/.ssh/multi-cloud-key ubuntu@${aws_eip.signaling_eip.public_ip}"
}

output "ssh_core" {
  description = "SSH to core, hopping through edge"
  value       = "ssh -i ~/.ssh/multi-cloud-key -o ProxyCommand=\"ssh -i ~/.ssh/multi-cloud-key -W %h:%p ubuntu@${aws_eip.signaling_eip.public_ip}\" ubuntu@${aws_instance.core_vm.private_ip}"
}

output "ssh_core_break_glass" {
  description = "Break-glass SSH to core through the EC2 Instance Connect Endpoint (skips signaling)"
  value       = "ssh -i ~/.ssh/multi-cloud-key -o ProxyCommand='aws ec2-instance-connect open-tunnel --instance-id ${aws_instance.core_vm.id}' ubuntu@${aws_instance.core_vm.id}"
}