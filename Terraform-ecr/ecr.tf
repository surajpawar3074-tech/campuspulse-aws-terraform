resource "aws_ecr_repository" "backend" {
  name         = "campuspulse-backend"
  force_delete = true
}

resource "aws_ecr_repository" "frontend" {
  name         = "campuspulse-frontend"
  force_delete = true
}

