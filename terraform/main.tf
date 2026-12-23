###############################################################################
# VMware-HomeLab One-Click Terraform Stack
# Provisions Production-Feel Networking, BGP ToR Router, DNS (A+PTR)/NTP VM,
# 3x Nested ESXi 9.x Hosts (Thin Provisioned), and Optional VCF 9.x Installer.
###############################################################################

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
# 1. PRODUCTION-STYLE VLAN NETWORKING (Trunk + Management Port Groups)
###############################################################################

resource "vsphere_host_port_group" "lab_trunk" {
  name                   = "PG-VCF-Lab-Trunk-4095"
  host_system_id         = data.vsphere_host.physical.id
  virtual_switch_name    = var.physical_host.vswitch_name
  vlan_id                = 4095 # VGT Trunk: carries VLAN 10, 20, 30, 40, 50 into Nested ESXi & Router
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
# 2. SIMULATED PRODUCTION ToR ROUTER (VyOS: Inter-VLAN + NAT + eBGP ASN 65000)
###############################################################################

data "vsphere_virtual_machine" "router_template" {
  count         = var.templates_and_media.deploy_router_vm ? 1 : 0
  name          = var.templates_and_media.router_template_name
  datacenter_id = data.vsphere_datacenter.dc.id
}

resource "vsphere_virtual_machine" "lab_router" {
  count            = var.templates_and_media.deploy_router_vm ? 1 : 0
  name             = "rtr01.${var.lab_domain.domain_name}"
  resource_pool_id = data.vsphere_host.physical.resource_pool_id
  datastore_id     = data.vsphere_datastore.ds.id

  num_cpus = var.minimum_sizing.router_vcpu
  memory   = var.minimum_sizing.router_ram_mb
  guest_id = data.vsphere_virtual_machine.router_template[0].guest_id

  # NIC 0: External Home LAN / Internet NAT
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
      domain_name  = var.lab_domain.domain_name
      networks     = var.networks
      bgp_asn_tor  = var.lab_domain.bgp_asn_tor
      bgp_asn_nsx  = var.lab_domain.bgp_asn_nsx
      upstream_dns = var.lab_domain.upstream_dns
      ssh_pub_key  = var.admin_credentials.ssh_public_key
    }))
    "guestinfo.userdata.encoding" = "base64"
  }
}

###############################################################################
# 3A. CONSOLIDATED ENTERPRISE INFRA VM (AD DS + DNS A/PTR + ADCS CA + NTP + SFTP)
#     Uses only 4 GB RAM & 40 GB Thin Disk — replaces 3-4 separate infra VMs!
###############################################################################

data "vsphere_virtual_machine" "infra_ad_ca_template" {
  count         = var.templates_and_media.deploy_infra_ad_ca_vm ? 1 : 0
  name          = var.templates_and_media.infra_ad_ca_template
  datacenter_id = data.vsphere_datacenter.dc.id
}

resource "vsphere_virtual_machine" "infra_ad_ca" {
  count            = var.templates_and_media.deploy_infra_ad_ca_vm ? 1 : 0
  name             = "infra-ad-ca01.${var.lab_domain.domain_name}"
  resource_pool_id = data.vsphere_host.physical.resource_pool_id
  datastore_id     = data.vsphere_datastore.ds.id

  num_cpus = var.minimum_sizing.infra_ad_ca_vcpu
  memory   = var.minimum_sizing.infra_ad_ca_ram_mb
  guest_id = data.vsphere_virtual_machine.infra_ad_ca_template[0].guest_id

  network_interface {
    network_id   = vsphere_host_port_group.lab_mgmt.id
    adapter_type = "vmxnet3"
  }

  disk {
    label            = "disk0"
    size             = data.vsphere_virtual_machine.infra_ad_ca_template[0].disks[0].size
    thin_provisioned = true
  }

  clone {
    template_uuid = data.vsphere_virtual_machine.infra_ad_ca_template[0].id
  }

  wait_for_guest_net_timeout = 0
}

###############################################################################
# 3B. OPTIONAL LINUX DNS (FORWARD A + REVERSE PTR) & NTP SERVER (Chrony + BIND9)
###############################################################################

data "vsphere_virtual_machine" "dns_template" {
  count         = var.templates_and_media.deploy_dns_ntp_vm ? 1 : 0
  name          = var.templates_and_media.dns_ntp_template_name
  datacenter_id = data.vsphere_datacenter.dc.id
}

resource "vsphere_virtual_machine" "lab_dns_ntp" {
  count            = var.templates_and_media.deploy_dns_ntp_vm ? 1 : 0
  name             = "dns01.${var.lab_domain.domain_name}"
  resource_pool_id = data.vsphere_host.physical.resource_pool_id
  datastore_id     = data.vsphere_datastore.ds.id

  num_cpus = var.minimum_sizing.dns_ntp_vcpu
  memory   = var.minimum_sizing.dns_ntp_ram_mb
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
      domain_name  = var.lab_domain.domain_name
      dns_ip       = var.ip_plan.dns_ntp_ip
      gateway_ip   = var.networks.mgmt_gateway
      upstream_dns = var.lab_domain.upstream_dns
      upstream_ntp = var.lab_domain.upstream_ntp
      ip_plan      = var.ip_plan
      ssh_pub_key  = var.admin_credentials.ssh_public_key
    }))
    "guestinfo.userdata.encoding" = "base64"
  }
}

###############################################################################
# 4. PRODUCTION-FEEL NESTED ESXi 9.x CLUSTER (3x Thin Hosts for HA/DRS/vSAN)
###############################################################################

resource "vsphere_virtual_machine" "nested_esxi" {
  count            = (contains(["vcf-lean-shared", "nested-prod-feel"], var.lab_profile) && var.templates_and_media.deploy_nested_esxi) ? length(var.ip_plan.nested_esxi_ips) : 0
  name             = format("esxi%02d.%s", count.index + 1, var.lab_domain.domain_name)
  resource_pool_id = data.vsphere_host.physical.resource_pool_id
  datastore_id     = data.vsphere_datastore.ds.id

  num_cpus             = var.minimum_sizing.nested_esxi_vcpu
  num_cores_per_socket = 2
  memory               = var.minimum_sizing.nested_esxi_ram_mb
  guest_id             = "vmkernel8Guest"
  firmware             = "efi"
  nested_hv_enabled    = true # Mandatory for Nested ESXi / VCF

  # Dual VMXNET3 uplinks connected to Trunk (simulates redundant physical 25GbE ToR uplinks)
  network_interface {
    network_id   = vsphere_host_port_group.lab_trunk.id
    adapter_type = "vmxnet3"
  }

  network_interface {
    network_id   = vsphere_host_port_group.lab_trunk.id
    adapter_type = "vmxnet3"
  }

  # Disk 0: ESXi OS Boot Disk (Thin)
  disk {
    label            = "esxi-os"
    size             = var.minimum_sizing.nested_esxi_os_gb
    unit_number      = 0
    thin_provisioned = true
  }

  # Disk 1: vSAN ESA NVMe Tier / Capacity Disk (Thin)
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

  # Expose NVMe/SSD emulation flags so vSAN ESA/OSA recognizes nested virtual disks cleanly
  extra_config = {
    "vhv.enable"                        = "TRUE"
    "scsi0:1.virtualSSD"                = "1"
    "monitor_control.restrict_backdoor" = "TRUE"
  }

  wait_for_guest_net_timeout = 0
}

###############################################################################
# 5. OPTIONAL: AUTOMATED VCF 9.x INSTALLER OVA DEPLOYMENT (Thin Provisioned)
###############################################################################

data "vsphere_ovf_vm_template" "vcf_installer" {
  count             = var.templates_and_media.deploy_vcf_installer_ova ? 1 : 0
  name              = "vcf-installer.${var.lab_domain.domain_name}"
  disk_provisioning = "thin" # Mandatory for 1 TB Disk!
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
  name             = "vcf-installer.${var.lab_domain.domain_name}"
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
      "guestinfo.hostname"  = "vcf-installer.${var.lab_domain.domain_name}"
      "guestinfo.ipaddress" = var.ip_plan.vcf_installer_ip
      "guestinfo.netmask"   = "255.255.255.0"
      "guestinfo.gateway"   = var.networks.mgmt_gateway
      "guestinfo.DNS"       = var.ip_plan.dns_ntp_ip
      "guestinfo.NTP"       = var.ip_plan.dns_ntp_ip
      "guestinfo.domain"    = var.lab_domain.domain_name
      "guestinfo.root_pw"   = var.admin_credentials.lab_admin_password
      "guestinfo.admin_pw"  = var.admin_credentials.lab_admin_password
    }
  }

  wait_for_guest_net_timeout = 0
}
