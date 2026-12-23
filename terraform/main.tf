###############################################################################
# VMware-HomeLab One-Click Terraform Stack
# - Integrates with EXISTING AD / DNS / Enterprise CA / DHCP / NTP / SFTP
# - Connects to Home Internet Router (192.168.1.1/24) via VyOS BGP/DHCP-Relay ToR
# - Eco Capacity Planning (~61 GB RAM default -> saves ~67 GB RAM on 128 GB host!)
###############################################################################

locals {
  # Auto-adjust host count based on chosen minimum capacity profile
  nested_host_count = (
    var.lab_profile == "vcp-lite-48gb" ? min(2, length(var.ip_plan.nested_esxi_ips)) :
    contains(["vcp-vcf-eco", "nested-prod-feel"], var.lab_profile) ? length(var.ip_plan.nested_esxi_ips) :
    0
  )

  # Profile-aware RAM per Nested ESXi host (overrides minimum_sizing cleanly for lite/prod profiles)
  effective_esxi_ram_mb = (
    var.lab_profile == "vcp-lite-48gb" ? 12288 :
    var.lab_profile == "nested-prod-feel" ? 32768 :
    var.minimum_sizing.nested_esxi_ram_mb
  )

  # Only deploy a standalone DNS/NTP VM if user does NOT have existing AD/DNS/CA/DHCP infra
  deploy_standalone_dns = !var.existing_infra.use_existing_infra
}

data "vsphere_datacenter" "dc" {
  name = var.physical_host.datacenter
}

data "vsphere_datastore" "ds" {
  name          = var.physical_host.datastore
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_host" "physical" {
  name          = var.physical_host.ip_or_fqdn
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_network" "uplink" {
  name          = var.physical_host.uplink_network
  datacenter_id = data.vsphere_datacenter.dc.id
}

###############################################################################
# 1. PRODUCTION-STYLE VLAN NETWORKING (Trunk 4095 + Management VLAN 10)
###############################################################################

resource "vsphere_host_port_group" "lab_trunk" {
  name                   = "PG-VCF-Lab-Trunk-4095"
  host_system_id         = data.vsphere_host.physical.id
  virtual_switch_name    = var.physical_host.vswitch_name
  vlan_id                = 4095 # VGT Trunk: carries VLANs 10, 20, 30, 40, 50
  allow_promiscuous      = true # Required for Nested ESXi + NSX Overlay
  allow_forged_transmits = true
  allow_mac_changes      = true
}

resource "vsphere_host_port_group" "lab_mgmt" {
  name                = "PG-VCF-Management-VLAN${var.networks.mgmt_vlan}"
  host_system_id      = data.vsphere_host.physical.id
  virtual_switch_name = var.physical_host.vswitch_name
  vlan_id             = var.networks.mgmt_vlan
}

###############################################################################
# 2. SIMULATED PRODUCTION ToR ROUTER (VyOS: 192.168.1.1 WAN + BGP + DHCP Relay)
###############################################################################

data "vsphere_virtual_machine" "router_template" {
  count         = var.templates_and_media.deploy_router_vm ? 1 : 0
  name          = var.templates_and_media.router_template_name
  datacenter_id = data.vsphere_datacenter.dc.id
}

resource "vsphere_virtual_machine" "lab_router" {
  count            = var.templates_and_media.deploy_router_vm ? 1 : 0
  name             = "rtr01.${var.existing_infra.ad_domain}"
  resource_pool_id = data.vsphere_host.physical.resource_pool_id
  datastore_id     = data.vsphere_datastore.ds.id

  num_cpus = var.minimum_sizing.router_vcpu
  memory   = var.minimum_sizing.router_ram_mb
  guest_id = data.vsphere_virtual_machine.router_template[0].guest_id

  # NIC 0: Connected to Home LAN (192.168.1.0/24 -> Internet Router 192.168.1.1 & Existing AD/CA/DHCP)
  network_interface {
    network_id   = data.vsphere_network.uplink.id
    adapter_type = "vmxnet3"
  }

  # NIC 1: Internal Lab VLAN Trunk (VLANs 10, 20, 30, 40, 50)
  network_interface {
    network_id   = vsphere_host_port_group.lab_trunk.id
    adapter_type = "vmxnet3"
  }

  disk {
    label            = "disk0"
    size             = data.vsphere_virtual_machine.router_template[0].disks[0].size
    thin_provisioned = true
  }

  clone {
    template_uuid = data.vsphere_virtual_machine.router_template[0].id
  }

  extra_config = {
    "guestinfo.userdata" = base64encode(templatefile("${path.module}/templates/vyos-router-cloudinit.yaml.tftpl", {
      domain_name        = var.existing_infra.ad_domain
      internet_router_ip = var.wan_network.internet_router_ip
      router_wan_ip_cidr = var.wan_network.router_wan_ip_cidr
      dns_server_ip      = var.existing_infra.dns_server_ip
      dhcp_server_ip     = var.existing_infra.dhcp_server_ip
      use_existing_infra = var.existing_infra.use_existing_infra
      networks           = var.networks
      bgp_asn_tor        = var.existing_infra.bgp_asn_tor
      bgp_asn_nsx        = var.existing_infra.bgp_asn_nsx
      ssh_pub_key        = var.admin_credentials.ssh_public_key
    }))
    "guestinfo.userdata.encoding" = "base64"
  }
}

###############################################################################
# 3. FALLBACK DNS/NTP VM (Skipped automatically when use_existing_infra = true!)
###############################################################################

data "vsphere_virtual_machine" "dns_template" {
  count         = local.deploy_standalone_dns ? 1 : 0
  name          = var.templates_and_media.dns_ntp_template_name
  datacenter_id = data.vsphere_datacenter.dc.id
}

resource "vsphere_virtual_machine" "lab_dns_ntp" {
  count            = local.deploy_standalone_dns ? 1 : 0
  name             = "dns01.${var.existing_infra.ad_domain}"
  resource_pool_id = data.vsphere_host.physical.resource_pool_id
  datastore_id     = data.vsphere_datastore.ds.id

  num_cpus = 2
  memory   = 2048
  guest_id = data.vsphere_virtual_machine.dns_template[0].guest_id

  network_interface {
    network_id   = vsphere_host_port_group.lab_mgmt.id
    adapter_type = "vmxnet3"
  }

  disk {
    label            = "disk0"
    size             = data.vsphere_virtual_machine.dns_template[0].disks[0].size
    thin_provisioned = true
  }

  clone {
    template_uuid = data.vsphere_virtual_machine.dns_template[0].id
  }

  extra_config = {
    "guestinfo.userdata" = base64encode(templatefile("${path.module}/templates/dns-ntp-cloudinit.yaml.tftpl", {
      domain_name  = var.existing_infra.ad_domain
      dns_ip       = var.existing_infra.dns_server_ip
      gateway_ip   = var.networks.mgmt_gateway
      upstream_dns = var.existing_infra.secondary_dns_ip
      upstream_ntp = var.existing_infra.ntp_server_ip
      ip_plan      = var.ip_plan
      ssh_pub_key  = var.admin_credentials.ssh_public_key
    }))
    "guestinfo.userdata.encoding" = "base64"
  }
}

###############################################################################
# 4. ECO / PRODUCTION-FEEL NESTED ESXi 9.x CLUSTER (Thin Provisioned)
###############################################################################

resource "vsphere_virtual_machine" "nested_esxi" {
  count            = var.templates_and_media.deploy_nested_esxi ? local.nested_host_count : 0
  name             = format("esxi%02d.%s", count.index + 1, var.existing_infra.ad_domain)
  resource_pool_id = data.vsphere_host.physical.resource_pool_id
  datastore_id     = data.vsphere_datastore.ds.id

  num_cpus             = var.minimum_sizing.nested_esxi_vcpu
  num_cores_per_socket = 2
  memory               = local.effective_esxi_ram_mb
  guest_id             = "vmkernel8Guest"
  firmware             = "efi"
  nested_hv_enabled    = true

  # Dual VMXNET3 uplinks connected to Trunk (simulates redundant physical 25GbE ToR uplinks)
  network_interface {
    network_id   = vsphere_host_port_group.lab_trunk.id
    adapter_type = "vmxnet3"
  }

  network_interface {
    network_id   = vsphere_host_port_group.lab_trunk.id
    adapter_type = "vmxnet3"
  }

  # Disk 0: Thin ESXi OS Boot Disk
  disk {
    label            = "esxi-os"
    size             = var.minimum_sizing.nested_esxi_os_gb
    unit_number      = 0
    thin_provisioned = true
  }

  # Disk 1: Thin vSAN ESA/OSA NVMe Capacity Disk
  disk {
    label            = "vsan-nvme-01"
    size             = var.minimum_sizing.nested_esxi_vsan_cap_gb
    unit_number      = 1
    thin_provisioned = true
  }

  cdrom {
    datastore_id = data.vsphere_datastore.ds.id
    path         = var.templates_and_media.nested_esxi_iso_path
  }

  extra_config = {
    "vhv.enable"                        = "TRUE"
    "scsi0:1.virtualSSD"                = "1"
    "monitor_control.restrict_backdoor" = "TRUE"
  }

  wait_for_guest_net_timeout = 0
}

###############################################################################
# 5. OPTIONAL: AUTOMATED VCF 9.x INSTALLER OVA (Uses Existing AD/DNS/NTP!)
###############################################################################

data "vsphere_ovf_vm_template" "vcf_installer" {
  count             = var.templates_and_media.deploy_vcf_installer_ova ? 1 : 0
  name              = "vcf-installer.${var.existing_infra.ad_domain}"
  disk_provisioning = "thin"
  resource_pool_id  = data.vsphere_host.physical.resource_pool_id
  datastore_id      = data.vsphere_datastore.ds.id
  host_system_id    = data.vsphere_host.physical.id
  local_ovf_path    = var.templates_and_media.vcf_installer_ova_path

  ovf_network_map = {
    "Network 1" = vsphere_host_port_group.lab_mgmt.id
  }
}

resource "vsphere_virtual_machine" "vcf_installer" {
  count            = var.templates_and_media.deploy_vcf_installer_ova ? 1 : 0
  name             = "vcf-installer.${var.existing_infra.ad_domain}"
  resource_pool_id = data.vsphere_host.physical.resource_pool_id
  datastore_id     = data.vsphere_datastore.ds.id
  host_system_id   = data.vsphere_host.physical.id

  num_cpus = data.vsphere_ovf_vm_template.vcf_installer[0].num_cpus
  memory   = data.vsphere_ovf_vm_template.vcf_installer[0].memory
  guest_id = data.vsphere_ovf_vm_template.vcf_installer[0].guest_id

  ovf_deploy {
    local_ovf_path    = var.templates_and_media.vcf_installer_ova_path
    disk_provisioning = "thin"
    ovf_network_map   = data.vsphere_ovf_vm_template.vcf_installer[0].ovf_network_map
  }

  vapp {
    properties = {
      "guestinfo.hostname"  = "vcf-installer.${var.existing_infra.ad_domain}"
      "guestinfo.ipaddress" = var.ip_plan.vcf_installer_ip
      "guestinfo.netmask"   = "255.255.255.0"
      "guestinfo.gateway"   = var.networks.mgmt_gateway
      "guestinfo.DNS"       = var.existing_infra.dns_server_ip
      "guestinfo.NTP"       = var.existing_infra.ntp_server_ip
      "guestinfo.domain"    = var.existing_infra.ad_domain
      "guestinfo.root_pw"   = var.admin_credentials.lab_admin_password
      "guestinfo.admin_pw"  = var.admin_credentials.lab_admin_password
    }
  }

  wait_for_guest_net_timeout = 0
}
