# Local, free version of the CampusBites platform: the same Argo CD, the same config repo, the same manifests
# as the AWS server, running in Docker on your own computer. Web addresses end in 127.0.0.1.sslip.io.
#
# Needs Docker (Docker Desktop on Windows/macOS, with about 6 GB of memory for it).

locals {
  environments   = toset(["dev", "prod"])
  admin_password = var.admin_password != null ? var.admin_password : random_password.admin.result
}

# ---------- 1. Kubernetes in Docker ----------
resource "kind_cluster" "this" {
  name            = var.cluster_name
  node_image      = var.node_image
  wait_for_ready  = true
  kubeconfig_path = pathexpand("~/.kube/${var.cluster_name}-kind")

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane"

      extra_port_mappings {
        container_port = 30080
        host_port      = 80
      }
    }
  }
}

provider "kubernetes" {
  host                   = kind_cluster.this.endpoint
  client_certificate     = kind_cluster.this.client_certificate
  client_key             = kind_cluster.this.client_key
  cluster_ca_certificate = kind_cluster.this.cluster_ca_certificate
}

provider "helm" {
  kubernetes = {
    host                   = kind_cluster.this.endpoint
    client_certificate     = kind_cluster.this.client_certificate
    client_key             = kind_cluster.this.client_key
    cluster_ca_certificate = kind_cluster.this.cluster_ca_certificate
  }
}

# ---------- 2. Ingress controller and metrics (k3s has both built in) ----------
# Port 80 of your computer -> kind node port 30080 -> Traefik, like port 80 of the AWS server
resource "helm_release" "traefik" {
  name       = "traefik"
  repository = "https://traefik.github.io/charts"
  chart      = "traefik"
  version    = var.traefik_chart_version
  namespace  = "kube-system"
  values     = [file("${path.module}/values/traefik.yaml")]
}

resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = var.metrics_server_chart_version
  namespace  = "kube-system"
  values     = [file("${path.module}/values/metrics-server.yaml")]
}

# ---------- 3. Namespaces and secrets (generated here, never stored in Git) ----------
resource "kubernetes_namespace_v1" "app" {
  for_each = local.environments

  metadata {
    name = "campusbites-${each.key}"

    labels = {
      "pod-security.kubernetes.io/enforce" = "restricted"
      "pod-security.kubernetes.io/warn"    = "restricted"
      "pod-security.kubernetes.io/audit"   = "restricted"
    }
  }
}

resource "random_password" "postgres" {
  for_each = local.environments

  length  = 24
  special = false
}

resource "random_password" "jwt" {
  for_each = local.environments

  length  = 48
  special = false
}

resource "random_password" "admin" {
  length  = 16
  special = false
}

resource "kubernetes_secret_v1" "app" {
  for_each = local.environments

  metadata {
    name      = "campusbites-secrets"
    namespace = kubernetes_namespace_v1.app[each.key].metadata[0].name
  }

  data = {
    POSTGRES_PASSWORD   = random_password.postgres[each.key].result
    JWT_SECRET          = random_password.jwt[each.key].result
    SEED_ADMIN_PASSWORD = local.admin_password
  }
}

# ---------- 4. Argo CD (same version as on AWS) ----------
resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.argocd_chart_version
  namespace        = "argocd"
  create_namespace = true
  timeout          = 600

  values = [templatefile("${path.module}/values/argocd.yaml.tftpl", {
    image_tag = var.argocd_image_tag
  })]

  depends_on = [helm_release.traefik]
}

# ---------- 5. The root application ("app of apps"): from here on, Git decides what runs ----------
resource "helm_release" "root_app" {
  name       = "campusbites-root"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  version    = var.argocd_apps_chart_version
  namespace  = "argocd"

  values = [templatefile("${path.module}/values/root-app.yaml.tftpl", {
    repo_url = var.config_repo_url
    revision = var.config_repo_revision
  })]

  depends_on = [helm_release.argocd, helm_release.metrics_server, kubernetes_secret_v1.app]
}
