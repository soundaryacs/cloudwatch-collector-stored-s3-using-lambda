data "aws_ami" "al2" {
  owners      = ["amazon"]
  most_recent = true
  filter { 
    name = "name" 
    values = ["amzn2-ami-kernel-5.10-hvm-*-x86_64-gp2"] 
    }
}

resource "aws_iam_role" "ec2" {
  name               = "${var.name_prefix}-ec2-role"
  assume_role_policy = data.aws_iam_policy_document.assume_ec2.json
}

data "aws_iam_policy_document" "assume_ec2" {
  statement {
    actions = ["sts:AssumeRole"]
    principals { 
        type = "Service" 
        identifiers = ["ec2.amazonaws.com"] 
        }
  }
}

# Allow CW agent to put metrics & logs, and SSM (optional) basic
data "aws_iam_policy_document" "ec2_inline" {
  statement {
    actions   = ["cloudwatch:PutMetricData"]
    resources = ["*"]
  }
  statement {
    actions   = ["logs:CreateLogGroup","logs:CreateLogStream","logs:PutLogEvents","logs:DescribeLogStreams"]
    resources = ["*"]
  }
  statement {
    actions   = ["ec2:DescribeTags"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "ec2_inline" {
  role   = aws_iam_role.ec2.id
  policy = data.aws_iam_policy_document.ec2_inline.json
}

resource "aws_iam_instance_profile" "this" {
  name = "${var.name_prefix}-ec2-profile"
  role = aws_iam_role.ec2.name
}

resource "aws_security_group" "ec2" {
  name        = "${var.name_prefix}-ec2-sg"
  description = "Allow SSH from anywhere (adjust), egress all"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # tighten as needed
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

locals {
  bootstrap = replace(
    file("${path.module}/files/bootstrap.sh"),
    "__CW_AGENT_CONFIG_JSON__",
    var.cw_agent_config_json
  )
}

resource "aws_instance" "this" {
  ami                    = data.aws_ami.al2.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  associate_public_ip_address = true
  iam_instance_profile   = aws_iam_instance_profile.this.name
  key_name               = var.key_name
  vpc_security_group_ids = [aws_security_group.ec2.id]
  user_data              = local.bootstrap

  tags = { Name = "${var.name_prefix}-ec2-cw-agent" }
}

output "public_ip" { value = aws_instance.this.public_ip }
