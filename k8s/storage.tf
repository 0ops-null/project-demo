resource "kubernetes_storage_class_v1" "robot_shop_local" {
  metadata {
    name = "robot-shop-local"
  }

  storage_provisioner = "kubernetes.io/no-provisioner"

  volume_binding_mode = "WaitForFirstConsumer"
}

resource "kubernetes_persistent_volume_v1" "robot_shop_redis" {
  metadata {
    name = "robot-shop-redis-pv"
  }

  spec {
    capacity = {
      storage = "5Gi"
    }

    access_modes = ["ReadWriteOnce"]

    persistent_volume_reclaim_policy = "Delete"

    storage_class_name = kubernetes_storage_class_v1.robot_shop_local.metadata[0].name

    node_affinity {
      required {
        node_selector_term {
          match_expressions {
            key      = "kubernetes.io/hostname"
            operator = "In"
            values   = ["k8s-worker-1"]
          }
        }
      }
    }

    persistent_volume_source {
      local {
        path = "/var/lib/kubernetes/robot-shop-redis"
      }
    }
  }
}


resource "kubernetes_persistent_volume_v1" "loki" {
  metadata {
    name = "loki-pv"
  }

  spec {
    capacity = {
      storage = "10Gi"
    }

    access_modes = ["ReadWriteOnce"]

    persistent_volume_reclaim_policy = "Delete"

    storage_class_name = kubernetes_storage_class_v1.robot_shop_local.metadata[0].name

    node_affinity {
      required {
        node_selector_term {
          match_expressions {
            key      = "kubernetes.io/hostname"
            operator = "In"
            values   = ["k8s-worker-3"]
          }
        }
      }
    }

    persistent_volume_source {
      local {
        path = "/var/lib/kubernetes/loki"
      }
    }
  }
}
