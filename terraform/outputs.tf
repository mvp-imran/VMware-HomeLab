output "lab_profile_deployed" {
  description = "Active Home Lab capacity profile."
  value       = var.lab_profile
}

output "lab_summary" {
  description = "Quick-reference endpoints and next steps after one-click Terraform deployment."
  value = {
    physical_host     = nonsensitive(var.physical_host.hostname)
    domain            = var.lab_domain.domain_name
    router_tor_ip     = var.ip_plan.router_ip
    dns_ntp_ip        = var.ip_plan.dns_ntp_ip
    nested_esxi_hosts = [for idx, ip in var.ip_plan.nested_esxi_ips : "${format("esxi%02d.%s", idx + 1, var.lab_domain.domain_name)} (${ip})"]
    vcf_installer_url = "https://vcf-installer.${var.lab_domain.domain_name}"
    bgp_tor_asn       = var.lab_domain.bgp_asn_tor
    bgp_nsx_asn       = var.lab_domain.bgp_asn_nsx
  }
}

output "next_steps" {
  description = "Post-Terraform Bring-Up commands."
  value       = <<-EOT
    ======================================================================
    VMware-HomeLab One-Click Infrastructure Deployed Successfully!
    ======================================================================
    1. Verify DNS (A + PTR) & NTP:
       ..\scripts\homelab-prereq-check.ps1 -Domain "${var.lab_domain.domain_name}" -DnsServer "${var.ip_plan.dns_ntp_ip}"
    2. Open VCF 9.x Installer UI:
       https://vcf-installer.${var.lab_domain.domain_name} (IP: ${var.ip_plan.vcf_installer_ip})
    3. If running Single-Host VCF Core Mode, SSH to VCF Installer and enable override:
       echo "feature.vcf.vgl-29121.single.host.domain=true" >> /home/vcf/feature.properties
    ======================================================================
  EOT
}
