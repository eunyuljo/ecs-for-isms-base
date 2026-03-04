# ECS for ISMS - Docker Security Hardening

AWS ECS 환경에서 ISMS(정보보호 관리체계) 보안 요구사항을 충족하기 위한 Docker 보안 강화 실험 환경입니다.

## 프로젝트 목적

이 프로젝트는 기업 환경에서 운영 중인 ECS 클러스터에 ISMS 보안 기준을 적용할 때의 영향도를 평가하고, daemon.json 파일 수정 및 다양한 보안 설정이 태스크와 네트워크에 미치는 영향을 확인하기 위해 구성되었습니다.

## 주요 보안 강화 요소

### 1. Docker Daemon 보안 설정 (daemon.json)
- **userns-remap**: 컨테이너 root를 호스트 일반 사용자로 매핑하여 권한 격리
- **no-new-privileges**: setuid/setgid를 통한 권한 상승 공격 차단
- **live-restore**: Docker daemon 중단 시에도 컨테이너 실행 상태 유지

### 2. 네트워크 보안 강화
- **awsvpc 네트워크 모드**: 각 태스크별 독립적인 ENI 할당으로 네트워크 격리
- **보안 그룹 분리**: ECS 태스크 전용 보안 그룹으로 트래픽 제어
- **컨테이너 간 통신 차단**: Bridge 네트워크 공유로 인한 lateral movement 방지

### 3. 프로세스 및 리소스 제한
- **ulimits 설정**: Fork Bomb 공격 차단을 위한 프로세스 수 제한
- **메모리 및 CPU 제한**: 리소스 고갈 공격 방지

### 4. 컨테이너 상태 모니터링
- **Health Check**: 컨테이너 이상 동작 감지 및 자동 복구
- **배포 회로 차단기**: 배포 실패 시 자동 롤백

## 아키텍처 구성

### 인프라 구성 요소
- **ECS 클러스터**: EC2 launch type 기반 단순 구성
- **Auto Scaling Group**: 단일 인스턴스 운영 (실험 목적)
- **Launch Template**: daemon.json 보안 설정이 적용된 EC2 인스턴스
- **IAM 역할**: ECS 실행에 필요한 최소 권한

### 네트워크 구성
- **VPC**: 기본 VPC 사용
- **서브넷**: 기본 퍼블릭 서브넷 활용
- **보안 그룹**:
  - ECS 인스턴스용 보안 그룹 (SSH, HTTP 허용)
  - ECS 태스크용 보안 그룹 (HTTP만 허용)

## 파일 구조

```
.
├── README.md                 # 프로젝트 설명서
├── simple-ecs.tf            # ECS 클러스터 및 인프라 구성
├── ecs-app.tf               # ECS 서비스 및 태스크 정의
├── daemon.json              # Docker 보안 설정
├── docker-security-guideline.json  # 보안 설정 가이드라인
└── .gitignore               # Git 제외 파일 목록
```

## 보안 취약점 시나리오 테스트

### 1. 컨테이너 탈출 공격 차단
- **userns-remap 효과**: 컨테이너 root가 호스트에서 일반 사용자로 실행
- **권한 상승 차단**: setuid 바이너리를 통한 권한 상승 시도 차단

### 2. 네트워크 공격 차단
- **ARP Spoofing 방지**: awsvpc 모드로 L2 네트워크 격리
- **컨테이너 간 공격 방지**: 독립 ENI로 lateral movement 차단

### 3. 리소스 고갈 공격 차단
- **Fork Bomb 차단**: ulimits를 통한 프로세스 수 제한
- **서비스 장애 감지**: Health Check로 컨테이너 이상 상태 자동 복구

### 4. 파일 시스템 공격 차단 (선택사항)
- **readOnlyRootFilesystem**: 루트 파일시스템 읽기 전용 설정
- **마운트 포인트 제한**: 필요한 디렉터리만 쓰기 허용

## 배포 및 사용법

### 1. 사전 요구사항
- AWS CLI 구성 (적절한 권한 포함)
- Terraform 1.0 이상 설치
- 기본 VPC 및 서브넷 존재

### 2. 배포 실행
```bash
# Terraform 초기화
terraform init

# 배포 계획 확인
terraform plan

# 인프라 배포
terraform apply
```

### 3. 접속 및 확인
```bash
# ECS 인스턴스 접속 (Session Manager 권장)
aws ssm start-session --target [INSTANCE-ID]

# 또는 SSH 접속 (보안 그룹에서 허용된 경우)
ssh -i your-key.pem ec2-user@[PUBLIC-IP]

# 컨테이너 상태 확인
docker ps

# 보안 설정 확인
cat /etc/docker/daemon.json
```

## ISMS 보안 요구사항 대응

### 접근통제 부문
- 컨테이너 실행 권한 분리 (userns-remap)
- 네트워크 접근 통제 (awsvpc + Security Groups)
- 프로세스 접근 제한 (ulimits)

### 암호화 부문
- 네트워크 트래픽 격리 (awsvpc)
- 컨테이너 간 통신 차단

### 시스템 및 서비스 운영관리
- 컨테이너 상태 모니터링 (Health Check)
- 자동 복구 매커니즘 (ECS Service)
- 배포 실패 시 롤백 (Circuit Breaker)

## 주의사항

### 운영 환경 적용 시 고려사항
1. **성능 영향**: userns-remap 적용 시 일부 성능 저하 가능
2. **호환성**: 기존 애플리케이션과의 호환성 검증 필요
3. **모니터링**: 보안 설정 적용 후 서비스 상태 지속 모니터링
4. **백업**: daemon.json 수정 전 기존 설정 백업 필수

### 알려진 제한사항
- readOnlyRootFilesystem 설정 시 일부 애플리케이션 호환성 문제 가능
- awsvpc 모드에서 로드밸런서 없이는 외부 접근 제한
- 높은 프로세스 수를 요구하는 애플리케이션은 ulimits 조정 필요

## 참고 자료

- [AWS ECS 보안 모범 사례](https://docs.aws.amazon.com/AmazonECS/latest/bestpracticesguide/security.html)
- [Docker 보안 가이드](https://docs.docker.com/engine/security/)
- [ISMS 인증 기준](https://isms.kisa.or.kr/)

## 라이선스

이 프로젝트는 실험 및 학습 목적으로 작성되었습니다.