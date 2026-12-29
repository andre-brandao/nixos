terraform {
  # Local state on purpose: the MinIO backend sits behind this router, and
  # Terraform must still work when the network is broken. Back it up elsewhere.
  backend "local" {}
  required_providers {
    routeros = {
      source  = "terraform-routeros/routeros"
      version = "~> 1.99"
    }
  }
}

provider "routeros" {
  hosturl        = var.ros_url
  ca_certificate = "${path.module}/ca.crt"
  username       = var.ros_username
  password       = var.ros_password
}

# TF_VAR_ros_username and TF_VAR_ros_password come from the root .env (direnv)
variable "ros_url" {
  type    = string
  default = "https://192.168.88.1"
}
variable "ros_username" { type = string }
variable "ros_password" {
  type      = string
  sensitive = true
}
