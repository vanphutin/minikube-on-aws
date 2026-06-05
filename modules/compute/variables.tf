variable "vpc_id" {
  type        = string
  description = "The ID of the VPC"
}

variable "subnet_id" {
  type        = string
  description = "The Subnet ID to deploy the EC2 instance"
}

variable "s3_bucket_name" {
  type        = string
  description = "The name of the S3 bucket to upload kubeconfig to"
}

variable "alb_security_group_id" {
  type        = string
  description = "The Security Group ID of the ALB to allow inbound traffic from"
}

variable "instance_type" {
  type        = string
  default     = "t3.medium"
  description = "EC2 instance size (t3.medium recommended for Minikube)"
}

variable "aws_region" {
  type        = string
  default     = "ap-southeast-1"
  description = "The AWS region to pass to the user-data script"
}

variable "tags" {
  type        = map(string)
  description = "Tags to apply to resources"
}
