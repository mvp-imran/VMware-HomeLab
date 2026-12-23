terraform {
  required_version = ">= 1.6.0"

  required_providers {
    vsphere = {
      source  = "hashicorp/vsphere"
      version = ">= 2.9.0"
    }
  }
}

provider "vsphere" {
  user                 = var.physical_host.username
  password             = var.physical_host.password
  vsphere_server       = var.physical_host.ip_or_fqdn
  allow_unverified_ssl = var.physical_host.allow_unverified_ssl
}
