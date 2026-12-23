###############################################################################
# SINGLE ADMIN INPUT SCHEMA — VMware-HomeLab One-Click Terraform Deployment
###############################################################################

variable "lab_profile" {
  description = "Capacity profile: 'vcf-lean-shared' (Lowest footprint ~53-67GB RAM leaving 60+GB free on 128GB host; includes AD/DNS/CA/NTP/SFTP + VyOS BGP + 3x 16GB Nested ESXi), 'nested-prod-feel' (3x 32GB Nested ESXi, ~99GB RAM), or 'vcf-core-minimal' (Single-host VCF 9.x Core Stack, ~108GB RAM)."
  type        = string
  default     = "vcf-lean-shared"

  validation {
    condition     = contains(["vcf-lean-shared", "nested-prod-feel", "vcf-core-minimal"], var.lab_profile)
    error_message = "lab_profile must be 'vcf-lean-shared', 'nested-prod-feel', or 'vcf-core-minimal'."
  }
}

variable "physical_host" {
  description = "Base physical host (SuperComputer: 128 GB RAM / 1 TB Disk) connection & target inventory."
  type = object({
    hostname             = string
    ip_or_fqdn           = string
    username             = string
    password             = string
    allow_unverified_ssl = bool
    datacenter           = string
    datastore            = string
    vswitch_name         = string
    uplink_network       = string
  })
  sensitive = true
}

variable "lab_domain" {
  description = "Internal lab DNS domain, upstream DNS, NTP, and gateway settings."
  type = object({
    domain_name  = string
    upstream_dns = string
    upstream_ntp = string
    bgp_asn_tor  = number
    bgp_asn_nsx  = number
  })
}

variable "networks" {
  description = "Production-style VLAN segmentation (Management, vMotion, vSAN, Host Overlay, Edge BGP Uplink)."
  type = object({
    mgmt_vlan        = number
    mgmt_cidr        = string
    mgmt_gateway     = string
    vmotion_vlan     = number
    vmotion_cidr     = string
    vmotion_gateway  = string
    vsan_vlan        = number
    vsan_cidr        = string
    vsan_gateway     = string
    overlay_vlan     = number
    overlay_cidr     = string
    overlay_gateway  = string
    edge_uplink_vlan = number
    edge_uplink_cidr = string
    edge_uplink_gw   = string
  })
}

variable "ip_plan" {
  description = "Static IP assignments for lab infrastructure, nested ESXi hosts, and VCF 9.x management plane."
  type = object({
    router_ip        = string
    dns_ntp_ip       = string
    nested_esxi_ips  = list(string)
    vcf_installer_ip = string
    vcenter_ip       = string
    nsx_mgr_ip       = string
    sddc_mgr_ip      = string
    vcf_ops_ip       = string
    vcf_fleet_ip     = string
    vcf_collector_ip = string
  })
}

variable "admin_credentials" {
  description = "VCF 9.x compliant credentials (minimum 15 characters, upper/lower/digit/special)."
  type = object({
    ssh_public_key     = string
    lab_admin_password = string
  })
  sensitive = true
}

variable "templates_and_media" {
  description = "Paths or VM template names on SuperComputer datastore for automated deployment."
  type = object({
    deploy_router_vm         = bool
    router_template_name     = string
    deploy_infra_ad_ca_vm    = bool
    infra_ad_ca_template     = string
    deploy_dns_ntp_vm        = bool
    dns_ntp_template_name    = string
    deploy_nested_esxi       = bool
    nested_esxi_iso_path     = string
    deploy_vcf_installer_ova = bool
    vcf_installer_ova_path   = string
  })
}

variable "minimum_sizing" {
  description = "Lowest/minimum resource allocations tuned for SuperComputer (128 GB RAM / 1 TB Thin Disk) to leave 60+ GB RAM free for other projects."
  type = object({
    router_vcpu             = number
    router_ram_mb           = number
    infra_ad_ca_vcpu        = number
    infra_ad_ca_ram_mb      = number
    dns_ntp_vcpu            = number
    dns_ntp_ram_mb          = number
    nested_esxi_vcpu        = number
    nested_esxi_ram_mb      = number
    nested_esxi_os_gb       = number
    nested_esxi_vsan_cap_gb = number
  })
}
