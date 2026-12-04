# ==============================================================================
# AWS VoIP Lab - Main Infrastructure
# ==============================================================================

# ------------------------------------------------------------------------------
# VPC (Virtual Private Cloud)
# ------------------------------------------------------------------------------

resource "aws_vpc" "voip_vpc" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "${var.project_name}-vpc"
  }
}

# ------------------------------------------------------------------------------
# Internet Gateway
# ------------------------------------------------------------------------------

resource "aws_internet_gateway" "voip_igw" {
  vpc_id = aws_vpc.voip_vpc.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}

# ------------------------------------------------------------------------------
# AWS Subnet 
# ------------------------------------------------------------------------------

resource "aws_subnet" "voip_subnet" {
  for_each                = local.zone_cidrs
  vpc_id                  = aws_vpc.voip_vpc.id
  cidr_block              = each.value.cidr
  availability_zone       = each.value.zone
  map_public_ip_on_launch = each.value.tier == "public"

  tags = {
    Name = "${var.project_name}-${each.key}"
  }
}

# ------------------------------------------------------------------------------
# Locals Subnet 
# ------------------------------------------------------------------------------

locals {
  # Computed values
  zone_cidrs = merge([for zone, tiers in var.zone_subnets :
    { for tier, cidr in tiers : "${zone}-${tier}"
  => { zone = zone, cidr = cidr, tier = tier } }]...)

  private_subnets = { for k, v in local.zone_cidrs : k => v if v.tier != "public" }
}

# ------------------------------------------------------------------------------
# Route Table
# ------------------------------------------------------------------------------

resource "aws_route_table" "voip_rt" {
  vpc_id = aws_vpc.voip_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.voip_igw.id
  }

  tags = {
    Name = "${var.project_name}-rt"
  }
}

resource "aws_route_table_association" "voip_rta" {
  for_each       = { for k, v in local.zone_cidrs : k => v if v.tier == "public" }
  subnet_id      = aws_subnet.voip_subnet[each.key].id
  route_table_id = aws_route_table.voip_rt.id
}

# ------------------------------------------------------------------------------
# Private Route Table (core reaches the internet through signaling)
# ------------------------------------------------------------------------------

resource "aws_route_table" "private_nat_via_signaling_rt" {
  vpc_id = aws_vpc.voip_vpc.id

  route {
    cidr_block           = "0.0.0.0/0"
    network_interface_id = aws_instance.signaling_vm.primary_network_interface_id
  }

  tags = {
    Name = "${var.project_name}-private-nat-via-signaling-rt"
  }
}

resource "aws_route_table_association" "core_private_rta" {
  subnet_id      = aws_subnet.voip_subnet["us-east-1a-private"].id
  route_table_id = aws_route_table.private_nat_via_signaling_rt.id
}

# ------------------------------------------------------------------------------
# Break-glass access to core: EC2 Instance Connect Endpoint
# ------------------------------------------------------------------------------

resource "aws_security_group" "eice" {
  name        = "${var.project_name}-eice-sg"
  description = "EC2 Instance Connect Endpoint - break-glass SSH to core"
  vpc_id      = aws_vpc.voip_vpc.id

  tags = {
    Name = "${var.project_name}-eice-sg"
  }
}

resource "aws_vpc_security_group_egress_rule" "eice_to_core_ssh" {
  security_group_id            = aws_security_group.eice.id
  referenced_security_group_id = aws_security_group.core.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
  description                  = "Break-glass SSH from the endpoint to core"
}

resource "aws_vpc_security_group_ingress_rule" "core_ssh_from_eice" {
  security_group_id            = aws_security_group.core.id
  referenced_security_group_id = aws_security_group.eice.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
  description                  = "Break-glass SSH into core from the Instance Connect Endpoint"
}

resource "aws_ec2_instance_connect_endpoint" "core_break_glass" {
  subnet_id          = aws_subnet.voip_subnet["us-east-1a-private"].id
  security_group_ids = [aws_security_group.eice.id]
  preserve_client_ip = false

  tags = {
    Name = "${var.project_name}-core-break-glass-eice"
  }
}


# ------------------------------------------------------------------------------
# Security Group - Edge (OpenSIPS, RTPEngine, NAT for core)
# ------------------------------------------------------------------------------

resource "aws_security_group" "edge" {
  name        = "${var.project_name}-edge-sg"
  description = "Edge: OpenSIPS, RTPEngine, NAT for core"
  vpc_id      = aws_vpc.voip_vpc.id

  tags = {
    Name = "${var.project_name}-edge-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "edge_ssh" {
  for_each          = toset(var.allow_edge_ssh)
  security_group_id = aws_security_group.edge.id
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  description       = "SSH access from ${each.value}"
}

resource "aws_vpc_security_group_ingress_rule" "edge_siptcp" {
  for_each          = toset(var.allowed_sip_ips)
  security_group_id = aws_security_group.edge.id
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = 5060
  to_port           = 5060
  description       = "SIP TCP to edge from ${each.value}"
}

resource "aws_vpc_security_group_ingress_rule" "edge_from_core" {
  security_group_id            = aws_security_group.edge.id
  referenced_security_group_id = aws_security_group.core.id
  ip_protocol                  = "-1"
  description                  = "All traffic from core (NAT and replies)"
}

resource "aws_vpc_security_group_ingress_rule" "edge_sipudp" {
  for_each          = toset(var.allowed_sip_ips)
  security_group_id = aws_security_group.edge.id
  cidr_ipv4         = each.value
  ip_protocol       = "udp"
  from_port         = 5060
  to_port           = 5060
  description       = "SIP UDP to edge from ${each.value}"
}

resource "aws_vpc_security_group_ingress_rule" "edge_rtp" {
  security_group_id = aws_security_group.edge.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 10000
  to_port           = 20000
  ip_protocol       = "udp"
  description       = "RTP media from anywhere"
}

resource "aws_vpc_security_group_egress_rule" "edge_all_out" {
  security_group_id = aws_security_group.edge.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Allow all outbound"
}

# ------------------------------------------------------------------------------
# Security Group - Core (FreeSWITCH, private only)
# ------------------------------------------------------------------------------

resource "aws_security_group" "core" {
  name        = "${var.project_name}-core-sg"
  description = "Core: FreeSWITCH private only"
  vpc_id      = aws_vpc.voip_vpc.id

  tags = {
    Name = "${var.project_name}-core-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "core_sip" {
  for_each                     = toset(var.sip_protocol)
  security_group_id            = aws_security_group.core.id
  referenced_security_group_id = aws_security_group.edge.id
  ip_protocol                  = each.value
  from_port                    = 5080
  to_port                      = 5080
  description                  = "SIP ${each.value} from edge (OpenSIPS) to FreeSWITCH"
}

resource "aws_vpc_security_group_ingress_rule" "core_rtp" {
  security_group_id            = aws_security_group.core.id
  referenced_security_group_id = aws_security_group.edge.id
  ip_protocol                  = "udp"
  from_port                    = 16384
  to_port                      = 32768
  description                  = "RTP from edge (RTPEngine) to FreeSWITCH"
}

resource "aws_vpc_security_group_ingress_rule" "core_ssh" {
  security_group_id            = aws_security_group.core.id
  referenced_security_group_id = aws_security_group.edge.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
  description                  = "SSH from edge"
}

resource "aws_vpc_security_group_egress_rule" "core_all_out" {
  security_group_id = aws_security_group.core.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Allow all outbound"
}

# ------------------------------------------------------------------------------
# Security Group (Firewall Rules)
# ------------------------------------------------------------------------------

resource "aws_security_group" "voip_sg" {
  name        = "${var.project_name}-sg"
  description = "Security group for VoIP lab infrastructure"
  vpc_id      = aws_vpc.voip_vpc.id

  # SSH - From all VoIP infrastructure
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = var.all_voip_infrastructure_ips
    description = "SSH from all VoIP infrastructure"
  }

  # SIP UDP - From known VoIP infrastructure only
  ingress {
    from_port   = 5060
    to_port     = 5060
    protocol    = "udp"
    cidr_blocks = var.allowed_sip_ips
    description = "SIP UDP from known infrastructure"
  }

  # SIP TCP - From known VoIP infrastructure only
  ingress {
    from_port   = 5060
    to_port     = 5060
    protocol    = "tcp"
    cidr_blocks = var.allowed_sip_ips
    description = "SIP TCP from known infrastructure"
  }

  # RTP Range - Open for SIP clients (needed for dynamic endpoints)
  ingress {
    from_port   = 10000
    to_port     = 20000
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "RTP media from anywhere"
  }
  # Prometheus Exporters - OpenSIPS
  ingress {
    from_port   = 9153
    to_port     = 9153
    protocol    = "tcp"
    cidr_blocks = var.prometheus_allowed_ips
    description = "OpenSIPS Exporter"
  }

  # Prometheus Exporters - FreeSWITCH
  ingress {
    from_port   = 9282
    to_port     = 9282
    protocol    = "tcp"
    cidr_blocks = var.prometheus_allowed_ips
    description = "FreeSWITCH Exporter"
  }

  # Prometheus Exporters - RTPEngine
  ingress {
    from_port   = 9092
    to_port     = 9092
    protocol    = "tcp"
    cidr_blocks = var.prometheus_allowed_ips
    description = "RTPEngine Exporter"
  }

  # Prometheus Node Exporter - From GCP monitoring only
  ingress {
    from_port   = 9100
    to_port     = 9100
    protocol    = "tcp"
    cidr_blocks = [var.gcp_monitoring_ip]
    description = "Node exporter from GCP Prometheus"
  }

  #  # WireGuard VPN - Open for VPN mesh
  #  ingress {
  #    from_port   = 51820
  #     to_port     = 51820
  #     protocol    = "udp"
  #     cidr_blocks = ["0.0.0.0/0"]
  #     description = "WireGuard VPN for multi-cloud mesh"
  #   }

  # VPN Mesh Network - Internal communication
  #   ingress {
  #     from_port   = 0
  #     to_port     = 0
  #     protocol    = "-1"
  #     cidr_blocks = ["10.255.0.0/24"]
  #     description = "VPN mesh internal network"
  #  }

  # Allow all outbound traffic
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound"
  }

  tags = {
    Name = "${var.project_name}-sg"
  }
}

# ------------------------------------------------------------------------------
# SSH Key Pair
# ------------------------------------------------------------------------------

resource "aws_key_pair" "voip_key" {
  key_name   = "${var.project_name}-key"
  public_key = var.ssh_public_key

  tags = {
    Name = "${var.project_name}-key"
  }
}

# ------------------------------------------------------------------------------
# AWS Instance Edge
# ------------------------------------------------------------------------------

resource "aws_instance" "signaling_vm" {
  ami                    = var.ubuntu_ami
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.voip_subnet["us-east-1a-public"].id
  vpc_security_group_ids = [aws_security_group.edge.id]
  key_name               = aws_key_pair.voip_key.key_name
  private_ip             = "10.2.0.10"

  # Required for NAT, VPN, or packet forwarding
  source_dest_check = false

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  tags = {
    Name = "${var.project_name}-signaling-vm"
  }
}

# ------------------------------------------------------------------------------
# AWS Instance Core
# ------------------------------------------------------------------------------

resource "aws_instance" "core_vm" {
  ami                    = var.ubuntu_ami
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.voip_subnet["us-east-1a-private"].id
  vpc_security_group_ids = [aws_security_group.core.id]
  key_name               = aws_key_pair.voip_key.key_name
  private_ip             = "10.2.0.40"

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  tags = {
    Name = "${var.project_name}-core-vm"
  }
}


# ------------------------------------------------------------------------------
# AMI Data Source (Latest Ubuntu Noble 24.04)
# ------------------------------------------------------------------------------

#data "aws_ami" "ubuntu" {
#  most_recent = true
#  owners      = ["099720109477"] # Canonical
#
#  filter {
#    name   = "name"
#    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
#  }
#
#  filter {
#    name   = "virtualization-type"
#    values = ["hvm"]
#  }
#}


# ------------------------------------------------------------------------------
# Elastic IP - Signaling
# ------------------------------------------------------------------------------

resource "aws_eip" "signaling_eip" {
  instance = aws_instance.signaling_vm.id
  domain   = "vpc"

  tags = {
    Name = "${var.project_name}-signaling-eip"
  }
}

