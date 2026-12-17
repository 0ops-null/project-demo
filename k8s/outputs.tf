output "namespace" {
  description = "Created Kubernetes namespace"
  value       = kubernetes_namespace_v1.demo.metadata[0].name
}

output "environment" {
  description = "Kubernetes namespace environment"
  value       = var.environment
}

output "helm_release_name" {
  description = "Robot Shop Helm release name"
  value       = helm_release.robot_shop.name
}

output "helm_release_status" {
  description = "Robot Shop Helm release status"
  value       = helm_release.robot_shop.status
}