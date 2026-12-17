
resource "kubernetes_config_map_v1" "grafana_dashboard" {
  metadata {
    name      = "monitoring-grafana-dashboards"
    namespace = kubernetes_namespace_v1.monitoring.metadata[0].name
  }

  data = {
    "kubernetes-service-logs_rev1.json" = file(
      "${path.module}/dashboards_loki/kubernetes-service-logs_rev1.json"
    )

    "loki-kubernetes-logs_rev2.json" = file(
      "${path.module}/dashboards_loki/loki-kubernetes-logs_rev2.json"
    )
  }
}
