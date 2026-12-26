variable "misroute" {
  description = "Intentionally point the preview cluster at the stable handler for a controlled negative test."
  type        = bool
  default     = false
}

variable "envoy_version" {
  type    = string
  default = "1.40"
}

resource "aws_cloudwatch_log_group" "proxy" {
  name              = "/aws/elb-proxy/${var.name}"
  retention_in_days = 1
}

resource "aws_iam_role" "proxy" {
  name = "${var.name}-proxy"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "elasticloadbalancing.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "proxy_logs" {
  name = "lab-proxy-logs"
  role = aws_iam_role.proxy.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = [aws_cloudwatch_log_group.proxy.arn, "${aws_cloudwatch_log_group.proxy.arn}:*"]
    }]
  })
}

locals {
  bootstrap = templatefile("${path.module}/envoy.yaml.tftpl", {
    ip           = aws_instance.app.private_ip
    preview_port = var.misroute ? 8080 : 8081
  })
}

# The pinned AWS Terraform provider has no native ELB for Envoy proxy.
# Keep the proxy under the same plan and destroy lifecycle as the VPC.
resource "aws_cloudformation_stack" "proxy" {
  name = var.name
  template_body = jsonencode({
    Resources = {
      RouteProxy = {
        Type = "AWS::ElasticLoadBalancingProxy::Proxy"
        Properties = {
          Name         = var.name
          Type         = "envoy"
          ProxyVersion = var.envoy_version
          RoleArn      = aws_iam_role.proxy.arn
          IpAddressingConfiguration = {
            Ipv4Addressability = "internal"
            Ipv6Addressability = "off"
          }
          Subnets           = aws_subnet.private[*].id
          SecurityGroups    = [aws_security_group.tier["proxy"].id]
          ConfigurationFile = { ConfigurationBytes = base64encode(local.bootstrap) }
        }
      }
    }
    Outputs = {
      ProxyArn = { Value = { Ref = "RouteProxy" } }
      ProxyDns = { Value = { "Fn::GetAtt" = ["RouteProxy", "DnsName"] } }
    }
  })
  depends_on = [aws_iam_role_policy.proxy_logs, aws_vpc_security_group_ingress_rule.allow, aws_vpc_security_group_egress_rule.allow]
}

output "proxy_arn" {
  value     = aws_cloudformation_stack.proxy.outputs["ProxyArn"]
  sensitive = true
}
output "configuration_sha256" { value = sha256(local.bootstrap) }
output "test_case" { value = var.misroute ? "before" : "after" }
output "lab_name" { value = var.name }
output "vpc_id" {
  value     = aws_vpc.lab.id
  sensitive = true
}
