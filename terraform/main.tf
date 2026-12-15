terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.30"
    }
  }
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "minikube"
}

resource "kubernetes_namespace" "fraud" {
  metadata {
    name = "fraud"
  }
}

resource "kubernetes_service" "api" {
  metadata {
    name      = "fraud-api"
    namespace = kubernetes_namespace.fraud.metadata[0].name
  }
  spec {
    selector = {
      app = "fraud-api"
    }
    port {
      port        = 8000
      target_port = 8000
    }
    type = "NodePort"
  }
}
