# ALB security group: the only thing open to the whole internet
resource "aws_security_group" "alb" {
  name   = "CampusPulse-alb-sg"
  vpc_id = aws_vpc.main.id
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
    Name = "CampusPulse-alb-sg"
  }
}

# Web security group: HTTP only from the ALB, SSH only from your IP
resource "aws_security_group" "web" {
  name   = "CampusPulse-web-sg"
  vpc_id = aws_vpc.main.id
  ingress {
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = {
    Name = "CampusPulse-web-sg"
  }
}

# Database security group: PostgreSQL only from the web servers
resource "aws_security_group" "db" {
  name   = "CampusPulse-db-sg"
  vpc_id = aws_vpc.main.id
  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.web.id]
  }
  tags = {
    Name = "space9-db-sg"
  }
}
