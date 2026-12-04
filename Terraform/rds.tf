# Shared PostgreSQL database in PRIVATE subnets.

resource "aws_db_subnet_group" "main" {
  name = "campuspulse-db-subnets-private"

  subnet_ids = [
    aws_subnet.private_db1.id,
    aws_subnet.private_db2.id
  ]

  tags = {
    Name = "campuspulse-db-subnet-group"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_db_instance" "postgres" {
  identifier             = "campuspulse-postgres"
  engine                 = "postgres"
  engine_version         = "16"
  instance_class         = "db.t3.micro"
  allocated_storage      = 20
  db_name                = var.db_name
  username               = var.db_username
  password               = var.db_password
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  skip_final_snapshot    = true
  apply_immediately      = true

  tags = {
    Name = "campuspulse-postgres"
  }
}
