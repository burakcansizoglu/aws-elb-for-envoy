resource "aws_cloudwatch_log_group" "probe" {
  name              = "/aws/lambda/${var.name}-probe"
  retention_in_days = 1
}

resource "aws_iam_role" "probe" {
  name = "${var.name}-probe"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "probe" {
  name = "lab-probe"
  role = aws_iam_role.probe.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.probe.arn}:*"
      },
      {
        Effect   = "Allow"
        Action   = local.eni_actions
        Resource = "*"
      },
      {
        Effect   = "Deny"
        Action   = local.eni_actions
        Resource = "*"
        Condition = {
          ArnEquals = { "lambda:SourceFunctionArn" = "arn:aws:lambda:eu-west-1:${var.account_id}:function:${var.name}-probe" }
        }
      }
    ]
  })
}
locals {
  eni_actions = [
    "ec2:CreateNetworkInterface", "ec2:DeleteNetworkInterface", "ec2:DescribeNetworkInterfaces",
    "ec2:DescribeSubnets", "ec2:AssignPrivateIpAddresses", "ec2:UnassignPrivateIpAddresses"
  ]
}

resource "aws_lambda_function" "probe" {
  function_name    = "${var.name}-probe"
  role             = aws_iam_role.probe.arn
  filename         = "${path.module}/.private/probe.zip"
  source_code_hash = filebase64sha256("${path.module}/.private/probe.zip")
  runtime          = "python3.13"
  handler          = "probe.handler"
  timeout          = 40
  memory_size      = 128
  environment {
    variables = { TARGET = aws_cloudformation_stack.proxy.outputs["ProxyDns"] }
  }
  vpc_config {
    subnet_ids         = aws_subnet.private[*].id
    security_group_ids = [aws_security_group.tier["probe"].id]
  }
  depends_on = [aws_iam_role_policy.probe]
}
output "probe" { value = aws_lambda_function.probe.function_name }
