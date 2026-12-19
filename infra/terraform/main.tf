terraform {
  required_version = ">= 1.5"
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
  }
}

provider "docker" {
  host = "unix:///var/run/docker.sock"
}

variable "project" {
  type    = string
  default = "prodwatch"
}

variable "blackbox_image" {
  type    = string
  default = "prom/blackbox-exporter:v0.25.0"
}

# The network created by Docker Compose. Terraform only attaches to it.
data "docker_network" "frontend" {
  name = "${var.project}_frontend"
}

resource "docker_image" "blackbox" {
  name         = var.blackbox_image
  keep_locally = true
}

# Synthetic probe: Prometheus asks it to fetch http://nginx/health from outside the app.
resource "docker_container" "blackbox" {
  name     = "${var.project}-blackbox"
  image    = docker_image.blackbox.image_id
  restart  = "unless-stopped"
  memory   = 32
  # Equal to memory, so the container cannot spill into swap (see incident 02).
  memory_swap = 32
  must_run = true

  networks_advanced {
    name    = data.docker_network.frontend.name
    aliases = ["blackbox"]
  }

  labels {
    label = "managed-by"
    value = "terraform"
  }
  labels {
    label = "project"
    value = var.project
  }
}

output "blackbox_container" {
  value = docker_container.blackbox.name
}
