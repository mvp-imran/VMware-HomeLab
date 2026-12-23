###############################################################################
# SINGLE ADMIN INPUT SCHEMA — VMware-HomeLab One-Click Terraform Deployment
# Supports Existing AD/DNS/CA/DHCP/NTP/SFTP Infra + Eco Minimum Sizing
###############################################################################

variable "lab_profile" {
  description = "Capacity profile: 'vcp-vcf-eco' (Default: 3x20GB Nested ESXi = 61GB RAM, saves ~67GB RAM!), 'vcp-lite-48gb' (2x12GB = 25GB), 'nested-prod-feel' (3x32GB = 97GB), or 'vcf-core-minimal' (Single-host VCF 9.x)."
  type        = string
  default     = "vcp-vcf-eco"

  validation {
    condition     = contains(["vcp-lite-48gb", "vcp-vcf-eco", "nested-prod-feel", "vcf-core-minimal"], var.lab_profile)
    error_message = "lab_profile must be one of: 'vcp-lite-48gb', 'vcp-vcf-eco', 'nested-prod-feel', 'vcf-core-minimal'."
  }
}

variable "physical_host" {
  description = "Base physical host (SuperComputer: 128 GB RAM / 1 TB Disk) connection & inventory."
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

variable "wan_network" {
  description = "Home/Office Internet Router & WAN uplink network (Default: 192.168.1.1/24)."
  type = object({
    internet_router_ip = string
    wan_subnet_cidr    = string
    router_wan_ip_cidr = string
  })
}

variable "existing_infra" {
  description = "Integrate your EXISTING AD, DNS, Enterprise CA, DHCP, NTP & SFTP servers (0 GB extra RAM used!)."
  type = object({
    use_existing_infra = bool
    ad_domain          = string
    ad_dc_ip           = string
    dns_server_ip      = string
    secondary_dns_ip   = string
    ca_server_fqdn     = string
    ca_server_ip       = string
    dhcp_server_ip     = string
    ntp_server_ip      = string
    sftp_backup_ip     = string
    bgp_asn_tor        = number
    bgp_asn_nsx        = number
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
  description = "Static IP assignments for lab router, nested ESXi hosts, and VCF 9.x management plane."
  type = object({
    router_mgmt_ip   = string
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
  description = "Paths or VM template names on SuperComputer datastore for automated one-click deployment."
  type = object({
    deploy_router_vm         = bool
    router_template_name     = string
    dns_ntp_template_name    = string
    deploy_nested_esxi       = bool
    nested_esxi_iso_path     = string
    deploy_vcf_installer_ova = bool
    vcf_installer_ova_path   = string
  })
}

variable "minimum_sizing" {
  description = "Minimum/Lowest resource overrides (set null or adjust to tune RAM/Disk savings)."
  type = object({
    router_vcpu             = number
    router_ram_mb           = number
    nested_esxi_vcpu        = number
    nested_esxi_ram_mb      = number
    nested_esxi_os_gb       = number
    nested_esxi_vsan_cap_gb = number
  })
}
