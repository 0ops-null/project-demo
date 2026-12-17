resource "kubernetes_resource_quota_v1" "robot_shop" {
  metadata {
    name      = "robot-shop-quota"
    namespace = kubernetes_namespace_v1.demo.metadata[0].name
  }

  spec {
    hard = {
      "requests.cpu"    = var.quota_requests_cpu
      "requests.memory" = var.quota_requests_memory
      "limits.cpu"      = var.quota_limits_cpu
      "limits.memory"   = var.quota_limits_memory
      "pods"            = var.quota_pods
    }
  }
}

resource "kubernetes_limit_range_v1" "robot_shop" {
  metadata {
    name      = "robot-shop-limits"
    namespace = kubernetes_namespace_v1.demo.metadata[0].name
  }

  spec {
    limit {
      type = "Container"

      default = {
        cpu    = var.container_default_cpu
        memory = var.container_default_memory
      }

      default_request = {
        cpu    = var.container_default_request_cpu
        memory = var.container_default_request_memory
      }

      max = {
        cpu    = var.container_max_cpu
        memory = var.container_max_memory
      }
    }
  }
}