# CampusPulse: Cloud-Native Student Registry on AWS

A 3-tier web application provisioned **entirely with Terraform** on AWS. Two EC2 web servers run Docker containers (nginx + Flask) behind an **Application Load Balancer**. They share one **RDS PostgreSQL** database that lives in **private subnets**. Container images are stored in **Amazon ECR** (managed in its own Terraform stack) and pulled by the servers through an **IAM instance role**, so no access keys are stored anywhere.

> **Built by Surajsinh Pawar**, aspiring Cloud & DevOps Engineer.

![CampusPulse architecture diagram](docs/architecture.png)

---

## Highlights

- **Infrastructure as Code:** VPC, subnets, route tables, Internet Gateway, security groups, ALB, EC2, RDS and IAM, all defined in Terraform.
- **Private database:** RDS runs in two private subnets across two Availability Zones with no route to the Internet Gateway and `Publicly accessible = No`.
- **High availability for the web tier:** two EC2 servers in two AZs behind an ALB, with a `/health` target group check.
- **Chained security groups:** Internet → ALB → Web → Database. The database accepts port 5432 only from the web security group.
- **Images in ECR, not on the servers:** images are built once, pushed to ECR and pulled by both servers (no builds on the instances, no size limits on user data).
- **Separate Terraform stacks:** ECR lives in `/Terraform-ecr`, so `terraform destroy` on the application stack never deletes the images.
- **No stored credentials:** the EC2 instance profile grants ECR read-only and SSM access.

## Tech stack

| Layer | Technology |
|---|---|
| Infrastructure as Code | Terraform (AWS provider) |
| Networking | VPC, public and private subnets, route tables, Internet Gateway, security groups |
| Load balancing | Application Load Balancer, target group with `/health` check |
| Compute | EC2 `t3.micro`, Amazon Linux 2023 |
| Containers | Docker, Docker Compose, Amazon ECR |
| Web / API | nginx (static UI + reverse proxy), Flask, Gunicorn |
| Database | Amazon RDS for PostgreSQL 16 (`db.t3.micro`, 20 GB) |
| Access control | IAM role and instance profile (ECR read-only, SSM) |

## Architecture

| Tier | Resource | Details |
|---|---|---|
| Edge | Internet Gateway, ALB `CampusPulse-alb` | Internet-facing, HTTP :80, spans both public subnets |
| Web | `Web-Server-1` (us-east-1a), `Web-Server-2` (us-east-1b) | Each runs an nginx container (:80) and a Flask/Gunicorn container (:5000) |
| Data | RDS `campuspulse-postgres` | Private subnets `10.0.11.0/24` and `10.0.12.0/24`, shared by both servers |
| Registry | ECR `campuspulse-backend`, `campuspulse-frontend` | Private repositories, images tagged `v1`, `v2` |

**Request flow**

1. The browser calls the ALB DNS name.
2. The ALB forwards the request to a healthy EC2 instance (health check: `/health`).
3. nginx serves the UI and proxies `/api` and `/health` to Flask.
4. Flask reads and writes the shared RDS PostgreSQL database.
5. The UI shows which server answered ("Served by Web-Server-1 / 2").

**Network layout** (VPC `10.0.0.0/16`)

| Subnet | CIDR | AZ | Purpose |
|---|---|---|---|
| CampusPulse-public-subnet-1 | `10.0.1.0/24` | us-east-1a | ALB, Web-Server-1 |
| CampusPulse-public-subnet-2 | `10.0.2.0/24` | us-east-1b | ALB, Web-Server-2 |
| campuspulse-private-db-1 | `10.0.11.0/24` | us-east-1a | RDS |
| campuspulse-private-db-2 | `10.0.12.0/24` | us-east-1b | RDS |

Only the public route table has `0.0.0.0/0 → Internet Gateway`. The private subnets use the main route table, which has only the local VPC route.

**Security groups**

| Security group | Inbound rule |
|---|---|
| ALB-SG | HTTP :80 from `0.0.0.0/0` |
| Web-SG | HTTP :80 from ALB-SG only; SSH :22 from the admin IP only |
| DB-SG | PostgreSQL :5432 from Web-SG only |

## API

| Method | Endpoint | Purpose |
|---|---|---|
| GET | `/health` | Health check used by the ALB |
| GET | `/api/server` | Name of the server that answered |
| GET | `/api/students` | List students |
| POST | `/api/students` | Add a student |
| PUT | `/api/students/<id>` | Update a student |
| DELETE | `/api/students/<id>` | Delete a student |

## Project structure

```
.
├── Terraform/                  # Application stack
│   ├── provider.tf
│   ├── variables.tf
│   ├── vpc.tf                  # VPC, public + private subnets, route tables, IGW
│   ├── security.tf             # ALB, web and database security groups
│   ├── iam.tf                  # EC2 role: ECR read-only + SSM, instance profile
│   ├── rds.tf                  # DB subnet group (private) + PostgreSQL instance
│   ├── alb.tf                  # Load balancer, target group, listener
│   ├── ec2.tf                  # Two web servers
│   ├── user_data.sh.tpl        # Installs Docker, logs in to ECR, starts the containers
│   └── outputs.tf
├── Terraform-ecr/              # Separate stack so images survive "terraform destroy"
│   ├── provider.tf
│   └── ecr.tf
├── app/
│   ├── docker-compose.yml
│   ├── backend/                # Flask API (Dockerfile, app.py, requirements.txt)
│   └── frontend/               # nginx + UI (Dockerfile, index.html, nginx.conf)
├── docs/                       # Architecture diagram
└── screenshots/                # Proof of the deployed environment
```

## Deployment guide

**Prerequisites:** an AWS account, Terraform, Docker and the AWS CLI on a control server (or your laptop) with an IAM role or credentials that can create the resources, and an EC2 key pair in `us-east-1`.

### 1. Create the ECR repositories (once)

```bash
cd Terraform-ecr
terraform init
terraform apply
```

### 2. Build and push the images

```bash
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
REGION=us-east-1
REG=$ACCOUNT.dkr.ecr.$REGION.amazonaws.com

aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin $REG

cd app
docker build -t $REG/campuspulse-backend:v2 backend
docker build -t $REG/campuspulse-frontend:v2 frontend
docker push $REG/campuspulse-backend:v2
docker push $REG/campuspulse-frontend:v2
```

### 3. Configure and deploy the application stack

Create `Terraform/terraform.tfvars` (never commit this file):

```hcl
key_name    = "<your-key-pair-name>"
my_ip       = "<your-public-ip>/32"     # SSH is allowed only from here
db_password = "<letters-and-digits-8+>"
```

The image tag is set by `image_tag` in `ec2.tf` and must match the tag you pushed.

```bash
cd Terraform
terraform init
terraform validate
terraform plan
terraform apply
```

### 4. Open the app

Wait 3 to 5 minutes for the servers to pull the images, then open the ALB DNS name from the Terraform outputs (or EC2 → Load Balancers). In **EC2 → Target Groups**, both targets should show **healthy**.

### 5. Clean up

```bash
cd Terraform
terraform destroy
```

The ECR repositories and images stay, because they belong to the separate `Terraform-ecr` stack. Destroy that stack too when you no longer need them. The ALB, RDS and EC2 instances cost money while they run.

## Screenshots

### Application

| Dashboard (served by Web-Server-2) | Adding a student |
|---|---|
| <img src="screenshots/14-campuspulse-dashboard.png" alt="CampusPulse dashboard"> | <img src="screenshots/13-add-student.png" alt="Add student form"> |

The dashboard shows live records from the shared RDS database and a load balancer activity panel that splits requests between Web-Server-1 and Web-Server-2.

### Networking: public and private subnets

**VPC resource map.** Two public and two private DB subnets across two AZs. The Internet Gateway connects only to the public route table.

<img src="screenshots/07-vpc-resource-map.png" alt="VPC resource map" width="900">

| VPC | Subnets |
|---|---|
| <img src="screenshots/05-vpc.png" alt="VPC"> | <img src="screenshots/06-subnets.png" alt="Subnets"> |

**Main route table:** the private DB subnets use it, and it has only the local route, so they have no path to the internet.

<img src="screenshots/08-main-route-table-local-only.png" alt="Main route table with only the local route" width="900">

### Database: private, not publicly accessible

| RDS: `Publicly accessible: No` | DB subnet group (private subnets) |
|---|---|
| <img src="screenshots/04-rds-private-not-public.png" alt="RDS connectivity and security"> | <img src="screenshots/03-db-subnet-group-private.png" alt="DB subnet group"> |

### Compute and load balancing

| EC2 instances | Application Load Balancer |
|---|---|
| <img src="screenshots/09-ec2-instances.png" alt="EC2 instances"> | <img src="screenshots/10-application-load-balancer.png" alt="ALB details"> |

**Target group:** both web servers are healthy.

<img src="screenshots/11-target-group-healthy.png" alt="Target group with 2 healthy targets" width="900">

### Container registry and Terraform stacks

| Amazon ECR repositories | Terraform project (app stack) | Separate ECR stack |
|---|---|---|
| <img src="screenshots/12-ecr-repositories.png" alt="ECR repositories"> | <img src="screenshots/01-terraform-project-structure.png" alt="Terraform project structure"> | <img src="screenshots/02-separate-ecr-stack.png" alt="Terraform-ecr folder"> |

## Challenges and what I learned

| Problem | Cause | Fix |
|---|---|---|
| `User data is limited to 16384 bytes` | The app files were base64-packed into EC2 user data | Moved the app into Docker images stored in **ECR**. User data now only installs Docker and pulls the images |
| `compose build requires buildx 0.17.0 or later` | Amazon Linux 2023 ships an old buildx | Stopped building on the servers; images are built once and pulled |
| 502 Bad Gateway from the ALB | The servers could not start containers, first because of the buildx error, later because the ECR repos were empty after a destroy | Checked `/var/log/user-data.log` and `docker ps` on the instance. Moved ECR to its own stack so images survive a destroy |
| `Some of the subnets to be deleted are currently in use` | The DB subnet group was modified in place while RDS was using it | Gave the subnet group a new name and `create_before_destroy` |
| ECR repository name rejected | ECR names must be lowercase | Renamed to `campuspulse-backend` / `campuspulse-frontend` |
| `terraform destroy` deleted my images | ECR was part of the same state as the app | Split ECR into `Terraform-ecr` and used `terraform state rm` and `terraform import` to move it without recreating |

## Roadmap

- [ ] CloudWatch alarms and logs (EC2 and RDS CPU, ALB 5xx)
- [ ] HTTPS with ACM and a custom Route 53 domain
- [ ] GitHub Actions pipeline to build, push to ECR and deploy
- [ ] Auto Scaling Group instead of two fixed instances
- [ ] Remote Terraform state in S3 with locking

## Author

**Surajsinh Pawar**: Aspiring Cloud & DevOps Engineer, Shirpur, Maharashtra, India.
Hands-on with AWS (EC2, VPC, ALB, RDS, ECR, IAM, CloudWatch), Terraform, Docker, Linux and CI/CD.
