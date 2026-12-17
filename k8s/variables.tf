variable "namespace_name" {
  description = "Kubernetes namespace for Robot Shop"
  type        = string
  default     = "otus"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "dev"
}

variable "quota_requests_cpu" {
  description = "Maximum total CPU requests in namespace"
  type        = string
  default     = "4"
}

variable "quota_requests_memory" {
  description = "Maximum total memory requests in namespace"
  type        = string
  default     = "8Gi"
}

variable "quota_limits_cpu" {
  description = "Maximum total CPU limits in namespace"
  type        = string
  default     = "8"
}

variable "quota_limits_memory" {
  description = "Maximum total memory limits in namespace"
  type        = string
  default     = "16Gi"
}

variable "quota_pods" {
  description = "Maximum number of pods in namespace"
  type        = number
  default     = 30
}

variable "container_default_cpu" {
  description = "Default CPU limit for containers"
  type        = string
  default     = "500m"
}

variable "container_default_memory" {
  description = "Default memory limit for containers"
  type        = string
  default     = "512Mi"
}

variable "container_default_request_cpu" {
  description = "Default CPU request for containers"
  type        = string
  default     = "100m"
}

variable "container_default_request_memory" {
  description = "Default memory request for containers"
  type        = string
  default     = "128Mi"
}

variable "container_max_cpu" {
  description = "Maximum CPU limit for a container"
  type        = string
  default     = "2"
}

variable "container_max_memory" {
  description = "Maximum memory limit for a container"
  type        = string
  default     = "2Gi"
}


variable "hpa_workloads" {
  type        = set(string)
  description = "HorizontalPodAutoscaler"
  default = [
    "cart",
    "catalogue",
    "dispatch",
    "payment",
    "ratings",
    "shipping",
    "user",
    "web",
  ]
}


# variable "redis_storage_class" {
#   description = "Storage class for Redis persistent volume"
#   type        = string
#   default     = "robot-shop-local"
# }

variable "cilium_version" {
  description = "Cilium Helm chart version"
  type        = string
  default     = "1.20.3"
}

variable "cilium_k8s_service_host" {
  description = "Kubernetes API server address used by Cilium"
  type        = string
  default     = "10.77.165.10"
}

variable "cilium_k8s_service_port" {
  description = "Kubernetes API server port used by Cilium"
  type        = number
  default     = 6443
}

variable "cilium_lb_pool_cidr" {
  description = "Cilium LoadBalancer IP pool"
  type        = string
  default     = "10.77.165.144/28"
}

variable "robot_shop_load_balancer_ip" {
  description = "LoadBalancer IP for Robot Shop web service"
  type        = string
  default     = "10.77.165.155"
}

variable "minio_endpoint" {
  type = string
}

variable "minio_access_key" {
  type      = string
  sensitive = true
}

variable "minio_secret_key" {
  type      = string
  sensitive = true
}

variable "minio_bucket" {
  type    = string
  default = "database_backups"
}

variable "mysql_password" {
  type      = string
  sensitive = true
  default   = "secret"
}
