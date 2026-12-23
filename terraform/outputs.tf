output "lab_profile_deployed" {
  description = "Active Home Lab minimum capacity profile."
  value       = var.lab_profile
}

output "lab_summary" {
  description = "Quick-reference endpoints, existing AD/CA/DHCP wiring, and RAM budget."
  value = {
    physical_host      = nonsensitive(var.physical_host.hostname)
    internet_router    = var.wan_network.internet_router_ip
    vyos_wan_ip        = var.wan_network.router_wan_ip_cidr
    reused_existing_ad = var.existing_infra.use_existing_infra
    ad_domain          = var.existing_infra.ad_domain
    dns_server         = var.existing_infra.dns_server_ip
    enterprise_ca      = var.existing_infra.ca_server_fqdn
    dhcp_relay_target  = var.existing_infra.dhcp_server_ip
    ntp_server         = var.existing_infra.ntp_server_ip
    sftp_backup_target = var.existing_infra.sftp_backup_ip
    nested_esxi_hosts  = [for idx in range(local.nested_host_count) : "${format("esxi%02d.%s", idx + 1, var.existing_infra.ad_domain)} (${var.ip_plan.nested_esxi_ips[idx]})"]
    allocated_ram_gb   = (var.minimum_sizing.router_ram_mb + (local.nested_host_count * local.effective_esxi_ram_mb)) / 1024
    vcf_installer_url  = "https://vcf-installer.${var.existing_infra.ad_domain}"
  }
}

output "next_steps" {
  description = "Post-Terraform integration steps with your existing AD/CA/DHCP and 192.168.1.1 router."
  value       = <<-EOT
    ==========================================================================
    VMware-HomeLab One-Click Infrastructure Deployed Successfully!
    Profile: ${var.lab_profile} | Internet Router: ${var.wan_network.internet_router_ip}
    ==========================================================================
    1. On your Internet Router (${var.wan_network.internet_router_ip}), add ONE static route
       (so your existing AD/CA/DHCP on 192.168.1.0/24 can reach lab VLANs):
       Destination: 192.168.10.0/24 (and 20/30/40/50) -> Next-Hop: ${split("/", var.wan_network.router_wan_ip_cidr)[0]}

    2. Run on your Existing Windows AD/DNS/DHCP Server (${var.existing_infra.dns_server_ip}) to auto-create
       all Lab Forward (A) + Reverse (PTR) records & VLAN 40 TEP DHCP Scope:
       ..\scripts\setup-ad-dns-ca-sftp.ps1 -Domain "${var.existing_infra.ad_domain}"

    3. Verify DNS (A + PTR) & NTP from your jump box:
       ..\scripts\homelab-prereq-check.ps1 -Domain "${var.existing_infra.ad_domain}" -DnsServer "${var.existing_infra.dns_server_ip}" -NtpServer "${var.existing_infra.ntp_server_ip}"

    4. Open VCF 9.x Installer UI:
       https://vcf-installer.${var.existing_infra.ad_domain} (IP: ${var.ip_plan.vcf_installer_ip})
    ==========================================================================
  EOT
}
