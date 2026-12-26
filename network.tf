data "aws_availability_zones" "regional" {
  state = "available"
  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}

resource "aws_vpc" "lab" {
  cidr_block           = "10.218.0.0/20"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = var.name }
}

resource "aws_subnet" "private" {
  # Keep the Lambda execution role and ENI permissions throughout subnet removal.
  depends_on              = [aws_iam_role_policy.probe]
  count                   = 2
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = cidrsubnet(aws_vpc.lab.cidr_block, 4, count.index)
  availability_zone       = data.aws_availability_zones.regional.names[count.index]
  map_public_ip_on_launch = false
  tags                    = { Name = "${var.name}-${count.index}" }
}

resource "aws_security_group" "tier" {
  for_each    = toset(["probe", "proxy", "app"])
  vpc_id      = aws_vpc.lab.id
  name        = "${var.name}-${each.value}"
  description = "Private route lab - ${each.value}"
}

locals {
  hops = {
    front = { client = "probe", server = "proxy", first = 80, last = 80 }
    back  = { client = "proxy", server = "app", first = 8080, last = 8081 }
  }
}

resource "aws_vpc_security_group_ingress_rule" "allow" {
  for_each                     = local.hops
  security_group_id            = aws_security_group.tier[each.value.server].id
  referenced_security_group_id = aws_security_group.tier[each.value.client].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.first
  to_port                      = each.value.last
}

resource "aws_vpc_security_group_egress_rule" "allow" {
  for_each                     = local.hops
  security_group_id            = aws_security_group.tier[each.value.client].id
  referenced_security_group_id = aws_security_group.tier[each.value.server].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.first
  to_port                      = each.value.last
}

data "aws_ssm_parameter" "ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

resource "aws_instance" "app" {
  ami                         = nonsensitive(data.aws_ssm_parameter.ami.value)
  instance_type               = "t4g.nano"
  subnet_id                   = aws_subnet.private[0].id
  vpc_security_group_ids      = [aws_security_group.tier["app"].id]
  associate_public_ip_address = false
  user_data                   = file("${path.module}/boot.sh")
  user_data_replace_on_change = true
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  root_block_device {
    encrypted             = true
    delete_on_termination = true
    volume_type           = "gp3"
    tags                  = { Project = var.name }
  }
  tags = { Name = "${var.name}-backend" }
  lifecycle {
    ignore_changes = [ami]
  }
}
