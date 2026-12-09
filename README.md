# OCR service: CI/CD với GitHub Actions, từ EC2 lên ECS

Backend giữ nguyên như bài intro (FastAPI + RapidOCR). Bài học nâng cấp pipeline từng bước, mỗi bước thay một phần.

| Bước | Vấn đề | Thay đổi | Workflow CD |
|---|---|---|---|
| P1 | Không ai kiểm tra code trước khi deploy | CI: lint + test, chặn merge | |
| P2 | CI xanh rồi vẫn deploy tay | CD: build (cache layer), smoke test, GHCR, SSH vào EC2, rollback | `.github/workflows/cd.yml` (Lab 1) |
| P3 | Push ECR thì phải lưu AWS key trong GitHub | OIDC + ECR, vẫn SSH | `labs/cd-p3-ecr.yml` |
| P4 | GitHub vẫn giữ SSH key, port 22 mở | Config qua S3, SSM chạy `deploy.sh`, đóng port 22 | `labs/cd-p4-ssm.yml` (Lab 2) |
| P5 | Server phải tự trông | ECS Fargate | `labs/cd-p5-ecs.yml` (Lab 3) |

Đổi bước: `git mv -f labs/<file>.yml .github/workflows/cd.yml`. GitHub chạy mọi file trong `.github/workflows/`, nên mỗi lúc chỉ có một `cd.yml`.

```
backend/                 code bài intro (app/, Dockerfile, requirements.txt) + tests/ + requirements-dev.txt
deploy/                  docker-compose.yml + nginx/default.conf của bài intro (image lấy theo commit)
scripts/deploy.sh        chạy trên EC2: deploy, kiểm tra /api/health, rollback (Lab 1–2)
scripts/ssm_deploy.sh    chạy trên runner: đẩy config lên S3, nhờ SSM chạy deploy.sh trên EC2 (P4)
scripts/ecs_deploy.sh    chạy trên runner: revision mới, update service, báo đỏ nếu ECS rollback (P5)
aws/                     trust policy OIDC, inline policy cho mỗi bước P3–P5, quyền đọc S3 của EC2, task definition
labs/                    workflow CD của P3, P4, P5
```

## Chạy trên máy

```bash
cd backend
pip install -r requirements-dev.txt
rapidocr download_models
ruff check .. && pytest -v
```

## Cài đặt theo lab

Thay `<ACCOUNT_ID>`, `<REGION>`, `<ECR_REPOSITORY>`, `<OWNER>/<REPO>`, `<INSTANCE_ID>`, `<DEPLOY_BUCKET>` trong `aws/*.json` khi dán vào console, không commit bản đã điền.

**Lab 1 (P1–P2)**: repo public; environment `production` có Required reviewers; bảo vệ `main` với check `lint`, `test`. Secrets `VPS_HOST`, `VPS_USER`, `VPS_SSH_KEY`. EC2 của bài intro mở TCP 80, 22; trên server gỡ container cũ `docker rm -f backend nginx` rồi `mkdir -p ~/ocr/nginx`.

**Lab 2 (P3–P4)**
- OIDC provider `token.actions.githubusercontent.com`, role `github-deploy-role` với `aws/github-trust-policy.json`.
- P3: inline policy `aws/policy-p3-ecr.json`. Instance role của EC2 thêm `AmazonEC2ContainerRegistryReadOnly`. Variables `AWS_ROLE_ARN`, `AWS_REGION`, `ECR_REPOSITORY`.
- P4: bucket S3 riêng cho file deploy (chặn public). Inline policy `aws/policy-p4-ssm.json` cho `github-deploy-role`. Instance role thêm `AmazonSSMManagedInstanceCore` và inline policy `aws/instance-p4-s3-read.json`. Variables `EC2_INSTANCE_ID`, `DEPLOY_BUCKET`. Xong thì xoá 3 secret `VPS_*` và rule port 22.

**Lab 3 (P5)**: log group `/ecs/ocr-backend`; `ecsTaskExecutionRole`; task definition từ `aws/task-definition.json`; cluster `ocr-cicd`; service `ocr-backend` (Fargate, desired 0, circuit breaker + rollback, public IP, security group mở TCP 8000). Inline policy `aws/policy-p5-ecs.json`. Variables `ECS_CLUSTER`, `ECS_SERVICE`. Xong thì stop EC2.
