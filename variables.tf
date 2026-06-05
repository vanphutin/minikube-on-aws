variable "aws_region" {
  type        = string
  default     = "ap-southeast-1"
  description = "The AWS region to deploy the infrastructure"
}

variable "tags" {
  type = map(string)
  default = {
    Project     = "minikube-on-aws"
    Environment = "dev"
  }
  description = "Common tags for all resources"
}
