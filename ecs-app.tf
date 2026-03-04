# ECS Application (Service + Task Definition)
# daemon.json 실험용 nginx 컨테이너

# IAM Role for ECS Task Execution
resource "aws_iam_role" "ecs_task_execution" {
  name = "daemon-json-test-task-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# ECS Task Definition (간단한 nginx)
resource "aws_ecs_task_definition" "simple_app" {
  family                   = "daemon-json-test-app"
  network_mode             = "awsvpc"
  requires_compatibilities = ["EC2"]
  cpu                      = "128"
  memory                   = "256"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  container_definitions = jsonencode([
    {
      name  = "nginx"
      image = "nginx:latest"

      portMappings = [
        {
          containerPort = 80
          protocol      = "tcp"
          # awsvpc 모드에서는 hostPort 불필요 (제거)
        }
      ]

      essential = true

      # PID 제한 설정 (Fork Bomb 공격 방지) - ECS 표준 방식
      ulimits = [
        {
          name      = "nproc"
          hardLimit = 100
          softLimit = 80
        }
      ]

      # # 루트 파일시스템 읽기 전용 설정 (보안 강화)
      # readOnlyRootFilesystem = true

      # # nginx에 필요한 쓰기 가능 디렉터리 마운트
      # mountPoints = [
      #   {
      #     sourceVolume  = "tmp"
      #     containerPath = "/tmp"
      #     readOnly      = false
      #   },
      #   {
      #     sourceVolume  = "var-cache-nginx"
      #     containerPath = "/var/cache/nginx"
      #     readOnly      = false
      #   },
      #   {
      #     sourceVolume  = "var-run"
      #     containerPath = "/var/run"
      #     readOnly      = false
      #   }
      # ]

      # # 컨테이너 건강 상태 모니터링 (보안 필수)
      healthCheck = {
        command = ["CMD-SHELL", "curl -f http://localhost/ || exit 1"]
        interval = 30        # 30초마다 체크
        timeout = 5          # 5초 대기
        retries = 3          # 3번 실패하면 UNHEALTHY
        startPeriod = 60     # 시작 후 60초 유예
      }

      logConfiguration = {
        logDriver = "json-file"  # 기본 Docker 로깅 (daemon.json으로 나중에 변경 가능)
        options = {
          "max-size" = "10m"
          "max-file" = "3"
        }
      }

      environment = [
        {
          name  = "DAEMON_JSON_TEST"
          value = "enabled"
        }
      ]
    }
  ])

  # # readOnlyRootFilesystem을 위한 쓰기 가능 볼륨 정의
  # volume {
  #   name = "tmp"
  # }

  # volume {
  #   name = "var-cache-nginx"
  # }

  # volume {
  #   name = "var-run"
  # }

  tags = {
    Name = "daemon-json-test-task"
  }
}

# ECS Task용 Security Group
resource "aws_security_group" "ecs_tasks" {
  name        = "daemon-json-test-tasks-sg"
  description = "Security group for ECS tasks"
  vpc_id      = data.aws_vpc.default.id

  # HTTP 접근 허용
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
    Name = "daemon-json-test-tasks"
  }
}

# ECS Service (awsvpc 네트워크 모드)
resource "aws_ecs_service" "simple_app" {
  name            = "daemon-json-test-service"
  cluster         = aws_ecs_cluster.simple.id
  task_definition = aws_ecs_task_definition.simple_app.arn
  desired_count   = 1
  launch_type     = "EC2"

  # awsvpc 모드에서는 network_configuration 필수 (EC2 launch type)
  network_configuration {
    subnets         = data.aws_subnets.default.ids
    security_groups = [aws_security_group.ecs_tasks.id]
    # EC2 launch type에서는 assign_public_ip 불필요 (인스턴스 레벨에서 관리)
  }

  # 배포 및 재시작 정책 (주석 처리 - 필요시 활성화)
  # deployment_maximum_percent         = 200
  # deployment_minimum_healthy_percent = 100

  # # 배포 실패 시 자동 감지 및 롤백
  # deployment_circuit_breaker {
  #   enable   = true
  #   rollback = true
  # }

  # # 헬스체크 유예 시간 (컨테이너 시작 시간 고려)
  # health_check_grace_period_seconds = 60

  # # 태스크 실패 시 자동 재시작 보장
  # force_new_deployment = false

  tags = {
    Name = "daemon-json-test-service"
  }

  # 인스턴스가 클러스터에 등록될 때까지 대기
  depends_on = [aws_autoscaling_group.simple]
}

# ECS App 관련 출력
output "service_name" {
  value = aws_ecs_service.simple_app.name
}

output "task_definition_family" {
  value = aws_ecs_task_definition.simple_app.family
}

output "nginx_test" {
  value = "nginx 컨테이너가 실행되면 http://{PUBLIC_IP}로 접속 가능"
}