resource "helm_release" "longhorn" {
  name      = "longhorn"
  namespace = "longhorn-system"

  repository = "https://charts.longhorn.io"
  chart      = "longhorn"
  version    = "1.12.2"

  create_namespace = true

  wait    = true
  timeout = 900

  values = [
    yamlencode({
      defaultSettings = {
        deletingConfirmationFlag = true
      }
    })
  ]

  depends_on = [
    helm_release.cilium
  ]
}