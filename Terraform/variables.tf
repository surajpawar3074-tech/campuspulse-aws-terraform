variable "region" {
  description = "AWS region (Virginia)"
  type        = string
  default     = "us-east-1"
}
variable "instance_type" {
  description = "EC2 instance type for both web servers"
  type        = string
  default     = "t3.micro"
}
variable "key_name" {
  description = "Name of an EXISTING EC2 key pair in this region (used for SSH)"
  type        = string
}
variable "my_ip" {
  description = "Your public IP in CIDR form, e.g. 49.36.10.20/32 (SSH is allowed only from here)"
  type        = string
}
variable "db_name" {
  description = "PostgreSQL database name"
  type        = string
  default     = "studentsdb"
}
variable "db_username" {
  description = "PostgreSQL master username (do not use 'admin', it is reserved)"
  type        = string
  default     = "studentadmin"
}
variable "db_password" {
  description = "PostgreSQL master password (letters and digits only, min 8 chars)"
  type        = string
  sensitive   = true
  validation {
    condition     = can(regex("^[A-Za-z0-9]{8,}$", var.db_password))
    error_message = "db_password must be at least 8 characters, letters and digits only."
  }
}
