variable "vpc_name" {
  type        = string
  default     = "minikube-on-aws-vpc"
  description = "Name of the VPC"
}

variable "vpc_cidr" {
  type        = string
  default     = "10.0.0.0/16"
  description = "CIDR block for the VPC"
}

variable "enable_dns_hostnames" {
  type        = bool
  default     = true
  description = "Enable DNS hostnames in the VPC"
}

variable "public_subnet_1_cidr" {
  type        = string
  default     = "10.0.1.0/24"
  description = "CIDR block for public subnet 1"
}

variable "public_subnet_2_cidr" {
  type        = string
  default     = "10.0.2.0/24"
  description = "CIDR block for public subnet 2"
}

variable "private_subnet_cidr" {
  type        = string
  default     = "10.0.3.0/24"
  description = "CIDR block for private subnet"
}

variable "tags" {
  type        = map(string)
  description = "Tags to apply to resources"
}
