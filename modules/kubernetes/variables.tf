variable "app_name" {
  type        = string
  default     = "simple-nginx"
  description = "The name of the simple app deployment"
}

variable "replicas" {
  type        = number
  default     = 2
  description = "Number of replicas for the app deployment"
}
