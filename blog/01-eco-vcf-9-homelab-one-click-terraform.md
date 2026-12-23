# Building a Production-Feel VMware Cloud Foundation (VCF 9.x) Home Lab in One Click with Terraform (Using Only ~61 GB RAM!)

*Published: December 23, 2026 | Author: Mohammad Imran (`mvp-imran`) | Tags: `#vExpert` `#VMware` `#VCF` `#Terraform` `#HomeLab` `#vSphere` `#vSAN` `#NSX`*

---

## The Problem Every VMware Home Lab Builder Faces

If you have tried building a **VMware Cloud Foundation (VCF) 9.x** or **VCP-VCF** home lab recently, you have probably hit two painful walls:

1. **Massive Hardware Footprint:** A full VCF 9.x stack with VCF Automation demands **~201 GB RAM and >3.2 TB thick disk**, pushing most single-host home labs (like a 128 GB RAM / 1 TB NVMe server) past their limits.
2. **Duplicate Lab Infrastructure:** Almost every nested lab guide tells you to deploy brand-new DNS, NTP, AD, and DHCP VMs—even if you *already* run Active Directory, Enterprise CA, DHCP, and SFTP on your home network behind your `192.168.1.1/24` router!

To solve both problems—and give engineers a **true enterprise production practice feel** while **saving ~67 GB of RAM** for other workloads—I built and open-sourced two companion GitHub repositories:

- 🧪 **[VMware-HomeLab](https://github.com/mvp-imran/VMware-HomeLab)** — One-Click Terraform Eco Home Lab + Single Admin Input File + VCF 9.x Bring-Up & 5.2 → 9.x Upgrade Guides.
- 🏢 **[VMware-VCF-9x](https://github.com/mvp-imran/VMware-VCF-9x)** — Enterprise Production VCF 9.x Architecture, Planning Workbook, Upgrade Runbook & 3-2-1-1-0 Ransomware-Resilient Backup/DR.

---

## Architecture: Reusing Your Existing AD, CA & DHCP Behind `192.168.1.1/24`

Instead of burning extra RAM on redundant services, the Terraform stack deploys a single **1 GB VyOS Simulated Top-of-Rack (ToR) Router** that bridges your home LAN (`192.168.1.0/24`) into **5 production-style isolated VLANs**:

- **VLAN 10 (`192.168.10.0/24`):** Management (Nested ESXi, vCenter, NSX Manager, SDDC Manager)
- **VLAN 20 (`192.168.20.0/24`, MTU 9000):** vMotion
- **VLAN 30 (`192.168.30.0/24`, MTU 9000):** vSAN
- **VLAN 40 (`192.168.40.0/24`, MTU 9000):** NSX Host Overlay TEPs *(automatically DHCP-relayed by VyOS to your existing DHCP server!)*
- **VLAN 50 (`192.168.50.0/24`, MTU 9000):** NSX Edge North-South **eBGP** Uplink (peering with VyOS **ASN 65000** just like a real datacenter leaf switch!)

---

## Eco Capacity Planning: 4 Profiles in One Admin Input File

Inside a single file (`terraform/admin-inputs.tfvars`), you choose one `lab_profile`:

| Profile | Topology | RAM Used | RAM Saved (on 128 GB Host) |
| :--- | :--- | :---: | :---: |
| **`vcp-lite-48gb`** | VyOS (1 GB) + 2x Nested ESXi (12 GB) + Existing Infra | **25 GB** | **~103 GB Free** |
| **`vcp-vcf-eco`** *(Default)* | VyOS (1 GB) + 3x Nested ESXi (20 GB) + Existing Infra | **61 GB** | **~67 GB Free!** |
| **`nested-prod-feel`** | VyOS (1 GB) + 3x Nested ESXi (32 GB) + Existing Infra | **97 GB** | **~31 GB Free** |
| **`vcf-core-minimal`** | VyOS (1 GB) + Direct Single-Host VCF 9.x Core Stack | **106 GB** | **~22 GB Free** |

By skipping **VCF Automation** (96 GB RAM on its own—better practiced on Broadcom's free Hands-on Labs) and enforcing **mandatory Thin Provisioning** across all virtual disks, the entire lab consumes only **~120–250 GB actual disk** on a 1 TB NVMe drive.

---

## Deploying the Entire Lab in 3 Commands

### 1. Clone & Fill ONE Admin Input File
```powershell
git clone https://github.com/mvp-imran/VMware-HomeLab.git
cd VMware-HomeLab
Copy-Item .\terraform\admin-inputs.tfvars.example .\terraform\admin-inputs.tfvars
```
Fill in your host IP, credentials, `192.168.1.1` router, and your existing AD/DNS/CA/DHCP/SFTP server IPs. (`admin-inputs.tfvars` is automatically `.gitignore`d.)

### 2. Deploy in One Click via Terraform
```powershell
.\deploy-homelab.ps1
```
The wrapper initializes the official `vmware/vsphere` provider, validates your configuration, provisions the Trunk 4095 & Management port groups, deploys and bootstraps the VyOS BGP/DHCP-Relay ToR router via cloud-init, and spins up your thin-provisioned nested ESXi cluster with virtual NVMe/SSD flags enabled.

### 3. Auto-Register DNS (A + PTR) & NSX TEP DHCP Scope on Your Existing AD Server
```powershell
.\scripts\setup-ad-dns-ca-sftp.ps1 -Domain "homelab.local" -DnsServerIp "192.168.1.10"
```
This script creates your Forward + Reverse DNS records, adds the VLAN 40 NSX Host TEP DHCP scope, and checks your Enterprise CA (`CertSvc`) and SFTP backup (`sshd`) services automatically.

---

## Practicing Real Production VCF 9.x Bring-Up & VCF 5.2 → 9.x Upgrades

Once your base lab is up, both repositories walk you step-by-step through:
- **VCF 9.x Greenfield Bring-Up** (including the single-host `feature.properties` lab override for single-node testing and Broadcom Download Token depot setup).
- **VCF 5.2.x → VCF 9.x In-Place Upgrade Sequence:**
  `Aria Ops → VCF Ops` → `SDDC Manager 9.x` → `Management Services & Identity Broker` → `NSX Manager/Hosts` → `vCenter 9.x` → `ESXi Rolling Upgrades` → **`NSX Edges LAST`**.
- **Production Backup/DR & Day-2 Operations:** 3-2-1-1-0 ransomware-resilient backups, CA certificate replacement, and automated pre-flight readiness scripts.

---

## Get Started & Contribute

- **Home Lab Repo:** https://github.com/mvp-imran/VMware-HomeLab
- **Production & VCP Repo:** https://github.com/mvp-imran/VMware-VCF-9x

If this saves you hours of homelab setup or helps your VCP-VCF / vExpert journey, drop a ⭐ on GitHub or share your own lab tips via a Pull Request!
