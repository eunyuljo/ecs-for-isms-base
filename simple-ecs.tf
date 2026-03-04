# 간단한 ECS 실험 환경 - daemon.json 직접 테스트용

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.34"
    }
  }
}

provider "aws" {
  region = "ap-northeast-2"
}

# 기본 VPC 사용
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# ECS 클러스터 (정말 간단하게)
resource "aws_ecs_cluster" "simple" {
  name = "daemon-json-test"

  tags = {
    Purpose = "daemon-json-experiment"
  }
}

# IAM Role for ECS Instance
resource "aws_iam_role" "ecs_instance" {
  name = "daemon-json-test-ecs-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_instance" {
  role       = aws_iam_role.ecs_instance.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEC2ContainerServiceforEC2Role"
}

# SSM Session Manager 접속을 위한 정책
resource "aws_iam_role_policy_attachment" "ssm_instance" {
  role       = aws_iam_role.ecs_instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ecs_instance" {
  name = "daemon-json-test-profile"
  role = aws_iam_role.ecs_instance.name
}

# Security Group - SSH와 기본 접근만
resource "aws_security_group" "simple" {
  name        = "daemon-json-test-sg"
  description = "Simple security group for daemon.json testing"
  vpc_id      = data.aws_vpc.default.id

  # SSH 접근
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]  # 테스트용이므로 전체 허용
  }

  # HTTP 접근 (테스트용)
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "daemon-json-test"
  }
}

# Launch Template - 최소 설정만
resource "aws_launch_template" "simple" {
  name_prefix   = "daemon-test-"
  image_id      = data.aws_ssm_parameter.ecs_ami.value
  instance_type = "t3.small"

  vpc_security_group_ids = [aws_security_group.simple.id]
  iam_instance_profile {
    name = aws_iam_instance_profile.ecs_instance.name
  }

  # 기본 User Data만 - daemon.json은 직접 수정하실 거니까!
  user_data = base64encode(<<-EOF
              #!/bin/bash
              echo ECS_CLUSTER=${aws_ecs_cluster.simple.name} >> /etc/ecs/ecs.config
              echo "=== daemon.json 실험 환경 준비 완료 ===" > /var/log/setup-complete.log


              
              EOF
  )

  tags = {
    Name = "daemon-json-experiment"
  }
}

# Auto Scaling Group
resource "aws_autoscaling_group" "simple" {
  name                = "daemon-json-test-asg"
  vpc_zone_identifier = data.aws_subnets.default.ids
  min_size            = 1
  max_size            = 1
  desired_capacity    = 1

  launch_template {
    id      = aws_launch_template.simple.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "daemon-json-test"
    propagate_at_launch = true
  }
}

# ECS 최적화 AMI
data "aws_ssm_parameter" "ecs_ami" {
  name = "/aws/service/ecs/optimized-ami/amazon-linux-2/recommended/image_id"
}

# 출력 정보
output "cluster_name" {
  value = aws_ecs_cluster.simple.name
}

output "instance_info" {
  value = "인스턴스에 Session Manager로 접속해서 'docker ps'로 컨테이너 확인 가능"
}