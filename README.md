# AWS DevOps CI/CD Lab

An end-to-end, hands-on DevOps project that provisions AWS infrastructure with Terraform and automatically builds, tests, scans, publishes and deploys a Python Flask application using GitHub Actions, Docker, Amazon ECR and AWS Systems Manager (SSM).

**Author:** Bachhu Kumar Singh  
**Environment:** Dev / learning lab | **Region:** Asia Pacific (Mumbai) — `ap-south-1`

> This is a single-instance practice environment, not a production-ready or highly available architecture. Deployments replace the running container and can cause brief downtime. AWS usage may incur charges.

## Table of contents

- [Architecture](#architecture)
- [Technology stack](#technology-stack)
- [Repository structure](#repository-structure)
- [Prerequisites](#prerequisites)
- [Step-by-step setup](#step-by-step-setup)
- [CI/CD workflow](#cicd-workflow)
- [Verification](#verification)
- [Release and rollback exercise](#release-and-rollback-exercise)
- [Troubleshooting](#troubleshooting)
- [Security and operational considerations](#security-and-operational-considerations)
- [Cleanup](#cleanup)
- [Learning outcomes and roadmap](#learning-outcomes-and-roadmap)

## Architecture

### AWS infrastructure and deployment

```mermaid
flowchart LR
    DEV["Developer / VS Code"] -->|Git push| GH["GitHub repository"]
    GH --> CI["GitHub Actions: CI"]
    GH --> TF["GitHub Actions: Terraform"]
    CI -->|OIDC token| STS["AWS STS / IAM role"]
    TF -->|OIDC token| STS
    TF -->|State + lock file| S3["S3 backend"]
    TF -->|Plan / apply| NET["VPC, subnet, IGW, routes, SG"]
    TF -->|Provision| ECR["Amazon ECR"]
    TF -->|Provision| EC2
    CI -->|Scanned, versioned image| ECR
    CI -->|Image URI / job output| CD["GitHub Actions: CD"]
    CD -->|OIDC token| STS
    CD -->|Run Command| SSM["AWS Systems Manager"]
    subgraph AWS["AWS ap-south-1"]
        subgraph VPC["VPC 10.0.0.0/16"]
            subgraph SUB["Public subnet 10.0.1.0/24"]
                EC2["EC2 / AL2023 / t3.micro"]
                EC2 --> DOCKER["Docker: devops-app"]
                DOCKER --> APP["Flask / port 5000"]
            end
        end
    end
    NET --> VPC
    SSM -->|Execute deploy.sh| EC2
    EC2 -->|Instance role / image pull| ECR
    USER["Allowed client IP"] -->|HTTP :5000| APP
```

### Infrastructure provisioning flow

```mermaid
flowchart TD
    A["Manual workflow dispatch: main"] --> B["Checkout + AWS OIDC"]
    B --> C["Setup Terraform"]
    C --> D["Format check / init / validate"]
    D --> E{"Selected action"}
    E -->|plan| F["Preview infrastructure changes"]
    E -->|apply| G["Generate saved plan"]
    G --> H["Apply saved plan"]
    H --> I["VPC, EC2, IAM, ECR + outputs"]
    E -->|destroy| J["Generate destroy plan"]
    J --> K["Apply destroy plan"]
```

### Application CI/CD and rollback flow

```mermaid
flowchart TD
    A["Push application change to main / manual run"] --> B["Checkout + Python setup"]
    B --> C["Install dependencies and pytest"]
    C --> D{"Tests passed?"}
    D -->|No| X["Stop pipeline"]
    D -->|Yes| E["Build Docker image"]
    E --> F["Trivy: fixable HIGH and CRITICAL findings"]
    F --> G{"Scan passed?"}
    G -->|No| X
    G -->|Yes| H["OIDC, ECR login, tag and push"]
    H --> I["Pass image URI to CD job"]
    I --> J["OIDC: find one running EC2"]
    J --> K["SSM: pull image and record previous image"]
    K --> L["Replace container on port 5000"]
    L --> M{"GET /health successful?"}
    M -->|Yes| N["Deployment successful"]
    M -->|No| O["Remove failed container"]
    O --> P{"Previous image available?"}
    P -->|Yes| Q["Restart previous image and check health"]
    P -->|No| R["Report deployment failure"]
    Q --> S{"Rollback healthy?"}
    S -->|Yes| T["Service restored; deployment still failed"]
    S -->|No| R
```

## Technology stack

| Tool / service | Role in this project |
| --- | --- |
| VS Code, Git, GitHub | Development and version control |
| Python 3.12, Flask, pytest | Dummy application, HTTP endpoints and unit tests |
| Docker | Package and run the application |
| GitHub Actions | GitHub-hosted CI/CD and infrastructure workflows |
| Terraform >= 1.10, AWS provider 6.x | Infrastructure as Code |
| AWS S3 | Remote Terraform state, encryption and native lock file |
| AWS VPC, subnet, IGW, route table, security group | Networking and restricted access |
| Amazon EC2 | Amazon Linux 2023 container host |
| Amazon ECR | Private immutable-tag image repository |
| AWS IAM, STS, GitHub OIDC | Temporary credentials and workload authorization |
| AWS Systems Manager | Run deployment commands without inbound SSH |
| Trivy | Scan container images before publishing |
| Bash | Deployment, health checks and rollback |

## Repository structure

```text
aws-devops-cicd-lab/
├── .github/
│   └── workflows/
│       ├── aws-auth-test.yml    # Test OIDC and inspect selected claims
│       ├── terraform.yml        # Manual plan/apply/destroy
│       └── ci.yml               # Build, test, scan, push and deploy
├── scripts/
│   └── deploy.sh                # EC2 deployment + health check + rollback
├── terraform/
│   ├── backend.tf               # S3 state configuration
│   ├── versions.tf              # Terraform and provider requirements
│   ├── provider.tf              # AWS provider, common tags
│   ├── variables.tf             # Input definitions
│   ├── vpc.tf                   # VPC, subnet, IGW and routing
│   ├── security.tf              # SG rules, EC2 role, policies, profile
│   ├── iam.tf                   # Reserved for further IAM configuration
│   ├── ec2.tf                   # AMI, EC2, disks, Docker bootstrap
│   ├── ecr.tf                   # Immutable private registry
│   └── outputs.tf               # EC2 ID, public IP, ECR URI, app URL
├── app.py                       # Flask homepage and /health endpoint
├── test_app.py                  # Two unit tests
├── requirements.txt             # Python dependencies
├── Dockerfile                   # Container build instructions
├── .dockerignore
├── .gitignore
└── README.md
```

Local-only inputs such as `terraform/terraform.tfvars` are not intended to be committed.

## Prerequisites

- AWS account with a billing budget and permission to create the required lab resources.
- GitHub account and a repository with Actions enabled.
- VS Code, Git, Python 3.12, Docker Engine/Desktop (Linux containers), Terraform >= 1.10 and AWS CLI.
- Authorized local AWS CLI credentials for setup and verification (prefer temporary credentials / IAM Identity Center).
- One available local port, 5000 or 5001, for container testing.

```powershell
git --version
python --version
docker info
terraform version
aws --version
aws sts get-caller-identity
```

## Step-by-step setup

### 1. Clone and run the application

```powershell
git clone https://github.com/Bachhusingh/aws-devops-cicd-lab.git
cd aws-devops-cicd-lab
python -m venv venv
.\venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python -m pytest -v
python app.py
```

In another terminal:

```powershell
curl.exe http://localhost:5000
curl.exe http://localhost:5000/health
```

Expected: HTTP 200 from both endpoints and `{"status":"healthy"}` from `/health`. The homepage displays the application version committed in `app.py`.

### 2. Build and test the container locally

Stop the local Python server with Ctrl+C before testing Docker.

```powershell
docker build -t aws-devops-app:v1 .
docker run -d --name devops-container -p 127.0.0.1:5001:5000 aws-devops-app:v1
docker ps
docker logs devops-container
curl.exe http://localhost:5001/health
```

Host port 5001 maps to container port 5000; this avoids conflicts with another local application using port 5000. Remove only this lab container after testing:

```powershell
docker rm -f devops-container
```

### 3. Bootstrap the S3 backend

In AWS S3, create a globally unique general-purpose bucket before running Terraform. Use region `ap-south-1`, enable versioning, block all public access and use server-side encryption. The existing backend configuration is in [terraform/backend.tf](terraform/backend.tf); for a new account, replace the bucket name with your own bucket. Keep the key `dev/terraform.tfstate` and `use_lockfile = true`.

The bucket is created separately from the Terraform stack so the state remains available during infrastructure destruction. If the bucket is in a different region, set the actual bucket region in the backend (independent of the provider region). Do not discard or migrate existing state without reviewing it.

### 4. Configure GitHub OIDC authentication

In AWS IAM:

1. Create or reuse an OpenID Connect identity provider with URL `https://token.actions.githubusercontent.com` and audience `sts.amazonaws.com`.
2. Create `github-devops-cicd-role` with a web identity trust policy.
3. Restrict the trust to the exact repository and main-branch token subject. The lab's GitHub token included owner and repository IDs; use the observed subject, not an assumed template.
4. Attach permissions sufficient for this lab's S3 state and lock, EC2/VPC, IAM instance profile and role creation/PassRole, ECR and SSM operations. Prefer scoped policies and separate infrastructure/deployment roles. This practice account temporarily used broad AdministratorAccess; do not use that as a production default, and remove it after the lab.

Example trust policy (replace placeholders with your account and actual subject):

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {
      "Federated": "arn:aws:iam::<ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com"
    },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": {
        "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
        "token.actions.githubusercontent.com:sub": "<ACTUAL_GITHUB_OIDC_SUBJECT>"
      }
    }
  }]
}
```

The authentication workflow [aws-auth-test.yml](.github/workflows/aws-auth-test.yml) prints only selected issuer, audience and subject claims and tests `aws sts get-caller-identity`. Do not print the raw token or AWS credentials.

### 5. Configure GitHub Actions repository variables

Navigate to **Settings → Secrets and variables → Actions → Variables → New repository variable**.

| Variable | Example |
| --- | --- |
| `AWS_REGION` | `ap-south-1` |
| `AWS_ROLE_ARN` | `arn:aws:iam::<ACCOUNT_ID>:role/github-devops-cicd-role` |
| `PROJECT_NAME` | `aws-devops-cicd-lab` |
| `ECR_REPOSITORY` | `aws-devops-cicd-lab` |
| `ENVIRONMENT` | `dev` |
| `INSTANCE_TYPE` | `t3.micro` |
| `ALLOWED_IP` | Your public IPv4 address with `/32` |

Use your public IPv4 address (PowerShell: `Invoke-RestMethod https://checkip.amazonaws.com`). Keep `PROJECT_NAME` and `ECR_REPOSITORY` consistent: Terraform uses the project name as the ECR repository name and tags the EC2 instance with `<PROJECT_NAME>-ec2`.

No long-lived AWS access keys are needed in GitHub. Run **Actions → AWS Authentication Test → Run workflow → main** and verify the assumed-role ARN before continuing.

### 6. Validate Terraform locally

Create a local `terraform/terraform.tfvars` with the following values:

```hcl
aws_region    = "ap-south-1"
project_name  = "aws-devops-cicd-lab"
environment   = "dev"
instance_type = "t3.micro"
allowed_ip    = "YOUR_PUBLIC_IPV4/32"
```

```powershell
cd terraform
terraform fmt -recursive
terraform init
terraform validate
terraform plan
cd ..
```

GitHub Actions supplies these same inputs through `TF_VAR_...` environment variables. Never commit state files, plan files, credentials, or local variable files. Commit the provider lock file if generated.

### 7. Provision AWS infrastructure through GitHub Actions

Open [Actions](https://github.com/Bachhusingh/aws-devops-cicd-lab/actions) → **Terraform Infrastructure Pipeline** → **Run workflow** → `main` → `plan`.

Review the plan. From an empty state, the current configuration defines 14 managed resources: five networking resources; a security group and two rules; an EC2 role, two policy attachments and an instance profile; one EC2 instance; and one ECR repository. The AMI is read using a data source.

Run the workflow again with `apply` to provision the resources. This generates a new saved plan and applies it in the same run; there is **no separate approval gate** in the current workflow. Do not select apply until you have reviewed the intended changes and possible costs.

| Terraform resource | Configuration |
| --- | --- |
| VPC | `10.0.0.0/16` |
| Public subnet | `10.0.1.0/24` in region AZ a |
| Internet gateway / route | `0.0.0.0/0` via IGW |
| EC2 | Amazon Linux 2023 x86_64, t3.micro, IMDSv2 |
| Root EBS volume | 8 GiB, encrypted gp3, delete on termination |
| Ingress | TCP 5000 from allowed client IPv4 CIDR only |
| Instance role | AmazonSSMManagedInstanceCore and ECR read-only |
| ECR | Immutable tags, AES256 encryption, scan-on-push configuration |

EC2 user data installs Docker and starts Docker and the SSM agent. Give the instance time to finish bootstrap and register with SSM.

```powershell
aws ecr describe-repositories --region ap-south-1 --repository-names aws-devops-cicd-lab --output table
aws ec2 describe-instances --region ap-south-1 --filters "Name=tag:Name,Values=aws-devops-cicd-lab-ec2" "Name=instance-state-name,Values=running" --query "Reservations[].Instances[].{ID:InstanceId,IP:PublicIpAddress,State:State.Name}" --output table
aws ssm describe-instance-information --region ap-south-1 --query "InstanceInformationList[].{ID:InstanceId,Status:PingStatus}" --output table
```

Confirm the correct EC2 instance is running, SSM status is Online and the ECR repository exists before running the application pipeline.

## CI/CD workflow

The [Application CI Pipeline](.github/workflows/ci.yml) currently contains two jobs: `build-test-scan-push` and `deploy`. It triggers on application-related pushes to `main` or manual dispatch. The current path filters cover the app, dependency files, Docker configuration, tests and `ci.yml`, but not standalone changes to `scripts/deploy.sh`. Run manually after script-only edits, or extend the path filters.

| Phase | What happens |
| --- | --- |
| CI | Checkout, install Python dependencies, run pytest, build Docker image |
| Security gate | Trivy action `v0.36.0` scans for fixable HIGH and CRITICAL findings; matching findings fail the job |
| Publish | OIDC authentication, ECR login, tag and push |
| Job handoff | Step output `image_uri` is exposed as a job output and consumed through `needs` |
| CD | Find exactly one running EC2 instance by Name tag and send `deploy.sh` using SSM Run Command |
| Remote deployment | Pull the built image, save prior image reference, replace container `devops-app`, check health |
| Recovery | On startup or health-check failure, remove the new container and attempt to launch the previous local image |

Image tags are built from the Git commit SHA, workflow run ID and run attempt. Each image tag is unique, allowing retries and recovery without overwriting immutable tags.

The workflow uses concurrency group `application-dev` to serialize runs within that group. Infrastructure has its own concurrency group, `terraform-dev`; avoid running infrastructure changes and application deployment at the same time.

## Verification

Open Actions and confirm both the build and deployment jobs succeed. In the deployment log, find the published application URL.

```powershell
$ip = aws ec2 describe-instances --region ap-south-1 --filters "Name=tag:Name,Values=aws-devops-cicd-lab-ec2" "Name=instance-state-name,Values=running" --query "Reservations[].Instances[].PublicIpAddress" --output text
curl.exe "http://${ip}:5000"
curl.exe "http://${ip}:5000/health"
aws ecr list-images --repository-name aws-devops-cicd-lab --region ap-south-1 --output table
```

Access is limited to the client IP configured in the security group. If it has changed, update `ALLOWED_IP`, review and apply Terraform.

For server-side diagnostics, use EC2 **Connect → Session Manager**:

```bash
sudo cloud-init status --wait
sudo systemctl status docker --no-pager
sudo systemctl status amazon-ssm-agent --no-pager
sudo docker ps
sudo docker logs devops-app
curl -fsS http://localhost:5000/health
```

## Release and rollback exercise

1. Confirm that the current version is healthy.
2. Change the homepage message in `app.py` to a new version; keep port 5000.
3. Run `python -m pytest -v`, commit and push to main. Verify the new version after CI/CD succeeds.
4. In this disposable development environment only, simulate a runtime mismatch by changing Flask's listening port to 5001 while the container mapping and health check still expect 5000.
5. Run tests and push the test release. The Flask test client may pass even when the live server's port is incorrect.
6. In the CD job's **Verify Deployment Status** logs, look for `Deployment failed. Starting rollback` and `Rollback successful`; verify that the previous version and health endpoint are restored.
7. Restore Flask's port to 5000, test, commit and push the corrected release.

A successful rollback does **not** mean the failed new release succeeded. The script exits with code 1 after a failed deployment, including when rollback restores service. Rollback requires the previous image to remain available locally; first deployment has no prior image. The test deliberately causes temporary downtime.

## Troubleshooting

| Symptom | Cause / resolution |
| --- | --- |
| Git push rejected (fetch first) | Remote history differs. Fetch, inspect and merge remote changes before pushing. Avoid force push. |
| Docker port already allocated | Check `docker ps`, remove the failed lab container and map an unused host port to 5000. |
| OIDC AssumeRoleWithWebIdentity denied | Check role ARN, actual subject, issuer, audience and main branch. This lab encountered owner/repository IDs in the token subject that were absent from the trust policy. |
| S3 HTTP 301 | Backend region differs from the actual bucket location; use the correct region, then reinitialize the backend safely. |
| Terraform undeclared resource/variable | Verify the correct module, file saved, resource name and variable declarations. |
| Trivy action version not found | Use an exact verified release tag. This lab fixed invalid tags by switching to `v0.36.0`. |
| ECR repository not found | Confirm account, region, name and successful Terraform apply; plan alone creates nothing. |
| Expected exactly one running EC2 instance | Verify `PROJECT_NAME` is set and matches the Name tag; ensure one running target. |
| SSM instance offline | Check bootstrap, SSM agent, instance profile and outbound connectivity to AWS APIs. |
| Deployment health check failed | Review SSM command output and container logs; check port mapping, application startup and `/health`. |
| Terraform destroy fails on ECR | Empty the lab repository after retaining any images needed for recovery; retry destroy. |

## Security and operational considerations

- GitHub OIDC provides short-lived AWS credentials, with trust scoped to the repository and branch.
- Use least-privilege policies in real environments; temporary lab-wide permissions must be removed when finished.
- Keep state private and encrypted. Enable versioning and state locking; never expose or commit state.
- The EC2 instance role is separate from the GitHub Actions role. SSM avoids opening inbound port 22.
- Restrict application ingress to a trusted CIDR. The Flask development server and plain HTTP are for lab use only; use a production WSGI server, TLS and appropriate load balancing for real workloads.
- Pin third-party actions to reviewed commit SHAs for stronger supply-chain protection. Existing major-version action tags may produce runtime deprecation warnings.
- The current Trivy gate ignores findings without available fixes; it is not a guarantee that an image is vulnerability-free.
- The deployment is single-instance, not zero-downtime. Manual infrastructure operations and deployments should be coordinated.
- Do not expose API keys, AWS tokens, credentials or state in logs.

## Cleanup

**Destructive operations — perform only when finished with this lab.**

1. Stop triggering the application workflow. Review AWS costs and confirm preservation requirements for the lab.
2. In ECR, verify the repository name and delete the lab images only when no rollback is needed. The current Terraform ECR configuration does not enable forced deletion of nonempty repositories.
3. Review a destroy plan locally if desired (`terraform plan -destroy`). Then run the **Terraform Infrastructure Pipeline** from main with action `destroy`. The workflow creates and applies a destroy plan directly; there is no separate approval gate.
4. Verify the stack is gone using `terraform state list` and the AWS Console/CLI. Check EC2, EBS volumes, public IP resources, ECR and networking in the target region.
5. Remove temporary broad permissions from the GitHub role. Remove the role and OIDC provider only if they are no longer used by other workflows or projects.
6. Retain the private versioned S3 state bucket if you want to reuse the lab. Delete it separately only after confirming the stack is fully destroyed and state backups are no longer needed.
7. Check AWS Billing and retained resources. EC2, EBS, public IPv4, S3, ECR, data transfer and monitoring may incur charges; credits do not guarantee zero cost.

## Learning outcomes and roadmap

This practice project demonstrates:

- Infrastructure as Code, resource dependencies, remote state and locking.
- CI/CD job dependencies, path filters, variables, outputs and concurrency.
- OIDC workload authentication and IAM role separation.
- Docker image packaging, immutable versioning and vulnerability gates.
- Deployment without SSH, runtime health verification and rollback.
- Troubleshooting Git, S3, IAM, GitHub Actions, ECR and application failures.

**Planned enhancements (not implemented by the current committed configuration):**

- CloudWatch Agent, memory and disk metrics, application logs and SNS alerts.
- Separate scoped infrastructure and deployment IAM roles; protected branches and deployment approvals.
- Production WSGI server, TLS, container health checks and blue-green or rolling deployments.
- SonarQube, Prometheus/Grafana, and an EKS/Helm version of the project.
- Add `scripts/**` to application workflow path filters and improve rollback reliability.

## References

- [GitHub Actions documentation](https://docs.github.com/en/actions)
- [GitHub OIDC with AWS](https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/configuring-openid-connect-in-amazon-web-services)
- [Terraform S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3)
- [AWS Systems Manager](https://docs.aws.amazon.com/systems-manager/)
- [Amazon ECR](https://docs.aws.amazon.com/AmazonECR/latest/userguide/)
- [Trivy Action](https://github.com/aquasecurity/trivy-action)
- [Docker documentation](https://docs.docker.com/)

