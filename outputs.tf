output "alb_dns_name" {
  description = "The DNS name of the Application Load Balancer to access the deployed application"
  value       = module.load_balancer.alb_dns_name
}

output "minikube_public_ip" {
  description = "The public IP of the Minikube EC2 instance"
  value       = module.compute.public_ip
}
