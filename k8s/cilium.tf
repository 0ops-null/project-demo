resource "helm_release" "cilium" {
  name       = "cilium"
  namespace  = "kube-system"
  repository = "https://helm.cilium.io/"
  chart      = "cilium"
  version    = var.cilium_version

  reset_values = true

  set = [
    {
      name  = "kubeProxyReplacement"
      value = "true"
    },
    {
      name  = "k8sServiceHost"
      value = var.cilium_k8s_service_host
    },
    {
      name  = "k8sServicePort"
      value = var.cilium_k8s_service_port
    },
    {
      name  = "l2announcements.enabled"
      value = "true"
    },
    {
      name  = "standaloneDnsProxy.enabled"
      value = "false"
    },
    {
      name  = "clustermesh.mcsapi.enabled"
      value = "false"
    },
    {
      name  = "operator.prometheus.tls.enabled"
      value = "false"
    }
  ]

  wait    = true
  timeout = 600
}

resource "kubernetes_manifest" "cilium_lb_pool" {
  depends_on = [helm_release.cilium]

  manifest = {
    apiVersion = "cilium.io/v2"
    kind       = "CiliumLoadBalancerIPPool"

    metadata = {
      name = "lab-pool"
    }

    spec = {
      blocks = [
        {
          cidr = var.cilium_lb_pool_cidr
        }
      ]
    }
  }
}

resource "kubernetes_manifest" "cilium_l2_policy" {
  depends_on = [helm_release.cilium]

  manifest = {
    apiVersion = "cilium.io/v2alpha1"
    kind       = "CiliumL2AnnouncementPolicy"

    metadata = {
      name = "lab-l2-policy"
    }

    spec = {
      loadBalancerIPs = true
    }
  }
}