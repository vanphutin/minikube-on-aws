output "service_name" {
  description = "The name of the Kubernetes service"
  value       = kubernetes_service.simple_app_service.metadata[0].name
}

output "node_port" {
  description = "The NodePort of the service"
  value       = kubernetes_service.simple_app_service.spec[0].port[0].node_port
}
