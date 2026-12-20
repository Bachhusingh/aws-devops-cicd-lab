variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
  
}

variable "project_name" {
  description = "Project name for tagging resources"
  type        = string
}

variable "environment" {
  description = "Environment name for tagging resources"
  type        = string
}

variable "allowed_ip" {
  description = "Allowed IP address for security group ingress"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}