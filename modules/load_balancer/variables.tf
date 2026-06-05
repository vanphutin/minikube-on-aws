variable "vpc_id" {
  type        = string
  description = "The ID of the VPC"
}

variable "public_subnet_ids" {
  type        = list(string)
  description = "List of public subnet IDs to associate with the ALB"
}

variable "alb_name" {
  type        = string
  default     = "minikube-on-aws-alb"
  description = "Name of the ALB"
}

variable "listener_port" {
  type        = number
  default     = 80
  description = "The port the ALB listens on"
}

variable "listener_protocol" {
  type        = string
  default     = "HTTP"
  description = "The protocol the ALB listens on"
}

variable "tags" {
  type        = map(string)
  description = "Tags to apply to resources"
}
