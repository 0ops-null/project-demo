resource "kubernetes_namespace_v1" "demo" {
  metadata {
    name = var.namespace_name

    labels = {
      environment = var.environment
      app         = "robot-shop"
    }
  }
}

resource "kubernetes_namespace_v1" "monitoring" {
  metadata {
    name = "monitoring"
  }
}

resource "helm_release" "robot_shop" {
  name      = "robot-shop"
  namespace = kubernetes_namespace_v1.demo.metadata[0].name

  chart = "${path.module}/../robot-shop/K8s/helm"

  wait    = true
  timeout = 600

  depends_on = [
    kubernetes_namespace_v1.demo,
    helm_release.cilium,
    helm_release.metrics_server,
    kubernetes_storage_class_v1.robot_shop_local,
    kubernetes_persistent_volume_v1.robot_shop_redis
  ]

  set = [
    {
      name  = "redis.storageClassName"
      value = kubernetes_storage_class_v1.robot_shop_local.metadata[0].name
    },
    {
      name  = "web.loadBalancerIP"
      value = var.robot_shop_load_balancer_ip
    },
  ]
}

resource "helm_release" "monitoring" {
  name      = "monitoring"
  namespace = kubernetes_namespace_v1.monitoring.metadata[0].name

  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"

  create_namespace = true

  wait    = true
  timeout = 600

  values = [
    file("${path.module}/monitoring-values.yaml")
  ]

  depends_on = [
    helm_release.cilium,
    kubernetes_config_map_v1.grafana_dashboard
  ]
}

resource "helm_release" "loki" {
  name      = "loki"
  namespace = "monitoring"

  repository = "https://grafana.github.io/helm-charts"
  chart      = "loki"

  create_namespace = true

  wait    = true
  timeout = 600

  values = [
    yamlencode({
      deploymentMode = "SingleBinary"

      loki = {
        auth_enabled = false

        commonConfig = {
          replication_factor = 1
        }

        storage = {
          type = "filesystem"
        }

        schemaConfig = {
          configs = [{
            from         = "2024-01-01"
            store        = "tsdb"
            object_store = "filesystem"
            schema       = "v13"

            index = {
              prefix = "index_"
              period = "24h"
            }
          }]
        }
      }


      singleBinary = {
        replicas = 1

        persistence = {
          enabled      = true
          storageClass = "robot-shop-local"
          size         = "10Gi"

          whenDeleted = "Delete"
          whenScaled  = "Delete"
        }
      }

      read = {
        replicas = 0
      }

      write = {
        replicas = 0
      }

      backend = {
        replicas = 0
      }

      gateway = {
        enabled = false
      }

      chunksCache = {
        enabled = false
      }

      resultsCache = {
        enabled = false
      }
    })
  ]

  depends_on = [
    helm_release.cilium
  ]
}

resource "helm_release" "promtail" {
  name      = "promtail"
  namespace = "monitoring"

  repository = "https://grafana.github.io/helm-charts"
  chart      = "promtail"

  wait    = true
  timeout = 600

  values = [
    yamlencode({
      config = {
        clients = [{
          url = "http://loki.monitoring.svc.cluster.local:3100/loki/api/v1/push"
        }]
      }
    })
  ]

  depends_on = [
    helm_release.loki,
    helm_release.cilium
  ]
}

resource "helm_release" "metrics_server" {
  name      = "metrics-server"
  namespace = "kube-system"

  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"

  wait    = true
  timeout = 600

  values = [
    yamlencode({
      args = [
        "--cert-dir=/tmp",
        "--secure-port=10250",
        "--kubelet-preferred-address-types=InternalIP,ExternalIP,Hostname",
        "--kubelet-use-node-status-port",
        "--metric-resolution=15s",
        "--kubelet-insecure-tls",
      ]
    })
  ]

  depends_on = [
    helm_release.cilium
  ]
}

resource "kubernetes_horizontal_pod_autoscaler_v2" "robot_shop" {
  for_each = var.hpa_workloads

  metadata {
    name      = each.value
    namespace = kubernetes_namespace_v1.demo.metadata[0].name
  }

  spec {
    min_replicas = 1
    max_replicas = 10

    scale_target_ref {
      api_version = "apps/v1"
      kind        = "Deployment"
      name        = each.value
    }

    metric {
      type = "Resource"

      resource {
        name = "cpu"

        target {
          type                = "Utilization"
          average_utilization = 40
        }
      }
    }
  }

  depends_on = [
    helm_release.robot_shop,
    helm_release.metrics_server
  ]
}
