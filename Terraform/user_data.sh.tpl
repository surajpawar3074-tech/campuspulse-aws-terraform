#!/bin/bash
set -e
exec > /var/log/user-data.log 2>&1

# 1) Install Docker and the Compose plugin
dnf install -y docker
systemctl enable --now docker
usermod -aG docker ec2-user

mkdir -p /usr/local/lib/docker/cli-plugins
curl -SL "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64" -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

# 2) Log in to ECR (uses the instance IAM role, no keys needed)
aws ecr get-login-password --region ${region} | docker login --username AWS --password-stdin ${registry}

# 3) App folder
APP_DIR=/opt/space9
mkdir -p $APP_DIR
cd $APP_DIR

# 4) Environment file for the backend
cat > .env <<'EOT'
DB_HOST=${db_host}
DB_NAME=${db_name}
DB_USER=${db_user}
DB_PASSWORD=${db_password}
SERVER_NAME=${server_name}
EOT
chmod 600 .env

# 5) Compose file that uses the ECR images
cat > docker-compose.yml <<'EOT'
services:
  backend:
    image: ${registry}/campuspulse-backend:${image_tag}
    env_file: .env
    expose:
      - "5000"
    restart: always
  nginx:
    image: ${registry}/campuspulse-frontend:${image_tag}
    ports:
      - "80:80"
    depends_on:
      - backend
    restart: always
EOT

# 6) Pull and start
docker compose pull
docker compose up -d
