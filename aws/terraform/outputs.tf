# ==============================================================================
# AWS VoIP Lab - Outputs
# ==============================================================================

# ------------------------------------------------------------------------------
# VM IP Addresses
# ------------------------------------------------------------------------------

output "signaling_public_ip" {
  description = "Public IP of signaling instance"
  value       = aws_eip.signaling_eip.public_ip
}

# ------------------------------------------------------------------------------
# Network Resources
# ------------------------------------------------------------------------------

output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.voip_vpc.id
}

output "security_group_id" {
  description = "Security Group ID"
  value       = aws_security_group.voip_sg.id
}

# ------------------------------------------------------------------------------
# Next Steps
# ------------------------------------------------------------------------------

output "next_steps" {
  description = "Next steps after deployment"
  value       = <<-EOT
  
  ================================================
  AWS Infrastructure Deployed Successfully!
  ================================================
  
  Signaling VM: ${aws_eip.signaling_eip.public_ip}
  
  
  SSH Access:
  -----------
  ssh -i ~/.ssh/multi-cloud-key ubuntu@${aws_eip.signaling_eip.public_ip}

  
  Next Steps:
  -----------
  1. Test SSH access to both VMs
  2. Create Ansible inventory
  3. Deploy VoIP stack with Ansible
  4. Add AWS targets to GCP Prometheus
  5. Configure WireGuard VPN mesh
  
  ================================================
  EOT
}
