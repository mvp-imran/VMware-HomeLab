<div align="center">

# 🚀 VMware-HomeLab

### One-Click Terraform VMware Cloud Foundation (VCF 9.x) & VCP Home Lab

**Minimum Resources • Production Practice Feel • Existing AD / CA / DHCP Ready**

[![GitHub Stars](https://img.shields.io/github/stars/mvp-imran/VMware-HomeLab?style=for-the-badge&logo=github&color=gold)](https://github.com/mvp-imran/VMware-HomeLab/stargazers)
[![GitHub Forks](https://img.shields.io/github/forks/mvp-imran/VMware-HomeLab?style=for-the-badge&logo=github&color=blue)](https://github.com/mvp-imran/VMware-HomeLab/network/members)
[![License: MIT](https://img.shields.io/badge/License-MIT-success?style=for-the-badge)](LICENSE)
[![VCF 9.x](https://img.shields.io/badge/VMware%20Cloud%20Foundation-9.x%20%7C%205.2.x-0091DA?style=for-the-badge&logo=vmware)](https://github.com/mvp-imran/VMware-HomeLab)
[![Terraform](https://img.shields.io/badge/Terraform-One--Click%20IaC-7B42BC?style=for-the-badge&logo=terraform)](terraform/main.tf)

[⚡ One-Click Start](#-one-click-deployment-3-minutes) • [🏗️ Architecture](#️-architecture-1921681124--existing-adcaddhcp) • [📊 Eco Sizing](#-minimum-capacity-profiles-save-ram-for-other-workloads) • [📚 Guides](#-complete-learning-guides--scripts) • [🏢 Production Companion](https://github.com/mvp-imran/VMware-VCF-9x)

</div>

---

> **Why this repo exists:** Most VCF lab guides demand **256+ GB RAM** and build duplicate DNS/AD/DHCP VMs from scratch. This repository lets you deploy a **real enterprise-feel VMware Cloud Foundation & VCP lab** in **one click with Terraform**, using **minimum RAM** (leaving **~67 GB RAM free** on a 128 GB host!) while plugging directly into your **existing AD, DNS, Enterprise CA, DHCP, NTP, and SFTP** servers behind your **`192.168.1.1/24`** Internet Router.

---

## 📊 Minimum Capacity Profiles (Save RAM for Other Workloads!)

Pick **one line** (`lab_profile`) inside a single file ([`terraform/admin-inputs.tfvars`](terraform/admin-inputs.tfvars.example)):

| Profile (`lab_profile`)          | Topology Deployed                                                         |  RAM Used  | RAM Saved (on 128 GB) |  Thin Disk  | Best For                                                                             |
| :------------------------------- | :------------------------------------------------------------------------ | :--------: | :-------------------: | :---------: | :----------------------------------------------------------------------------------- |
| 🟢 **`vcp-lite-48gb`**           | VyOS (1 GB) + **2x Nested ESXi** (12 GB ea) + Existing AD/CA/DHCP         | **25 GB**  |   **~103 GB Free**    | ~80–150 GB  | 48–64 GB laptops / Core VCP-VVF                                                      |
| ⭐ **`vcp-vcf-eco`** _(Default)_ | VyOS BGP ToR (1 GB) + **3x Nested ESXi** (20 GB ea) + Existing AD/CA/DHCP | **61 GB**  |   **~67 GB Free!**    | ~120–250 GB | **Best Balance:** 3-node vSAN, HA/DRS, NSX eBGP, VCF learning + half your RAM saved! |
| 🔵 **`nested-prod-feel`**        | VyOS BGP ToR (1 GB) + **3x Nested ESXi** (32 GB ea) + Existing AD/CA/DHCP | **97 GB**  |    **~31 GB Free**    | ~180–350 GB | Heavy 3-node vSAN ESA + NSX Multi-TEP + Edge Cluster                                 |
| 🟣 **`vcf-core-minimal`**        | VyOS (1 GB) + Single-Host VCF 9.x Core Stack (Simple Mode)                | **106 GB** |    **~22 GB Free**    | ~220–450 GB | Direct VCF 9.x Bring-Up, SDDC Manager & VCF 5.2 → 9.x Upgrades                       |

---

## 🏗️ Architecture (`192.168.1.1/24` + Existing AD/CA/DHCP + VyOS BGP ToR)

```mermaid
flowchart LR
    subgraph LAN["Home / Office LAN (192.168.1.0/24)"]
        INET["🌐 Internet Router<br/>192.168.1.1/24"]
        INFRA["🏢 Existing Infra (0 GB Extra RAM!)<br/>AD • DNS (A+PTR) • Enterprise CA<br/>DHCP • NTP • SFTP Backup"]
    end

    subgraph HOST["Physical Host: SuperComputer (128 GB RAM | 1 TB Thin NVMe)"]
        TOR["🔀 VyOS Simulated ToR (1 GB RAM)<br/>WAN: 192.168.1.250/24<br/>NAT • eBGP ASN 65000 • DHCP Relay"]

        subgraph VLANS["Production-Style Isolated VLANs (Trunk 4095 | MTU 9000)"]
            direction TB
            V10["VLAN 10: Mgmt (192.168.10.0/24)"]
            V20["VLAN 20: vMotion (192.168.20.0/24)"]
            V30["VLAN 30: vSAN (192.168.30.0/24)"]
            V40["VLAN 40: NSX Host TEP (DHCP Relayed!)"]
            V50["VLAN 50: NSX Edge eBGP Uplink"]
        end

        subgraph CLUSTER["Eco Production-Feel Cluster (60 GB RAM Thin)"]
            E1["ESXi-01<br/>20 GB"]
            E2["ESXi-02<br/>20 GB"]
            E3["ESXi-03<br/>20 GB"]
        end
    end

    INET <--> TOR
    INFRA <--> TOR
    TOR <--> VLANS
    VLANS <--> CLUSTER
```

---

## ⚡ One-Click Deployment (3 Minutes)

### Step 1 — Clone & Fill ONE Admin Input File

```powershell
git clone https://github.com/mvp-imran/VMware-HomeLab.git
cd VMware-HomeLab
Copy-Item .\terraform\admin-inputs.tfvars.example .\terraform\admin-inputs.tfvars
```

Edit **`terraform/admin-inputs.tfvars`** with your `SuperComputer` IP, `192.168.1.1` router, and your existing AD/DNS/CA/DHCP/SFTP server IPs _(auto-gitignored so credentials never leak!)_.

### Step 2 — Run the One-Click Terraform Script

```powershell
# Windows PowerShell
.\deploy-homelab.ps1

# Linux / macOS
chmod +x ./deploy-homelab.sh && ./deploy-homelab.sh
```

### Step 3 — Auto-Register Lab DNS (A+PTR) & NSX TEP DHCP Scope on Your Existing AD Server

```powershell
# Run once on your existing Windows AD / DNS / DHCP server:
.\scripts\setup-ad-dns-ca-sftp.ps1 -Domain "homelab.local" -DnsServerIp "192.168.1.10"
```

<details>
<summary><b>🔧 Click to view: One-Line Static Route for Your 192.168.1.1 Internet Router</b></summary>

To let your existing AD/CA/DHCP servers on `192.168.1.0/24` talk directly to your lab VLANs without NAT issues, add static routes on your **`192.168.1.1`** router pointing to VyOS (`192.168.1.250`):

| Destination Subnet | Subnet Mask     | Next-Hop Gateway | Purpose                                        |
| :----------------- | :-------------- | :--------------- | :--------------------------------------------- |
| `192.168.10.0`     | `255.255.255.0` | `192.168.1.250`  | Lab Management VLAN (ESXi, vCenter, NSX, SDDC) |
| `192.168.40.0`     | `255.255.255.0` | `192.168.1.250`  | NSX Host Overlay TEP VLAN (DHCP Relayed)       |
| `192.168.50.0`     | `255.255.255.0` | `192.168.1.250`  | NSX Edge North-South BGP Uplinks               |

</details>

<details>
<summary><b>🧹 Click to view: Tear Down / Rebuild Lab in One Click</b></summary>

```powershell
# Cleanly destroy all Terraform-managed Home Lab VMs & port groups
.\deploy-homelab.ps1 -Destroy
```

</details>

---

## 📚 Complete Learning Guides & Scripts

| Resource                                                                                    | What You Will Master                                                                                                                          |
| :------------------------------------------------------------------------------------------ | :-------------------------------------------------------------------------------------------------------------------------------------------- |
| 📄 [01-homelab-architecture-and-sizing.md](01-homelab-architecture-and-sizing.md)           | Eco capacity planning (`vcp-lite-48gb` → `vcp-vcf-eco` → `vcf-core-minimal`), thin-provisioning math, NVMe Memory Tiering & IP/VLAN blueprint |
| 🚀 [02-vcf-9-homelab-deployment-guide.md](02-vcf-9-homelab-deployment-guide.md)             | End-to-end **VCF 9.x Bring-Up** on constrained hardware, single-host `feature.properties` override, Broadcom Depot Token & RAM tuning         |
| 🔄 [03-vcf-5.2-to-9.x-homelab-upgrade-guide.md](03-vcf-5.2-to-9.x-homelab-upgrade-guide.md) | Full **VCF 5.2.x → VCF 9.x in-place upgrade** sequence (`Aria → VCF Ops → SDDC Mgr → NSX → vCenter → ESXi → Edges LAST`)                      |
| ⚡ [deploy-homelab.ps1](deploy-homelab.ps1) / [deploy-homelab.sh](deploy-homelab.sh)        | One-click Terraform wrapper with validation, plan, apply & destroy                                                                            |
| 🧩 [scripts/setup-ad-dns-ca-sftp.ps1](scripts/setup-ad-dns-ca-sftp.ps1)                     | Auto-creates Forward A + Reverse PTR records & NSX VLAN 40 DHCP scope on your existing Windows AD/DNS/DHCP server                             |
| ✅ [scripts/homelab-prereq-check.ps1](scripts/homelab-prereq-check.ps1)                     | Automated pre-flight DNS (A+PTR) & NTP verification script before Bring-Up or Upgrade                                                         |
| 📝 [blog/01-eco-vcf-9-homelab-one-click-terraform.md](blog/01-eco-vcf-9-homelab-one-click-terraform.md) | **Article:** Building a Production-Feel VCF 9.x Home Lab in One Click with Terraform (~61 GB RAM)                                            |
| 🔐 [blog/02-nsx-zero-trust-dfw-and-ebgp-peering.md](blog/02-nsx-zero-trust-dfw-and-ebgp-peering.md) | **Article:** Zero-Trust Micro-Segmentation with NSX DFW & eBGP Tier-0 Peering                                                                 |
| 🎓 [blog/03-why-vmug-advantage-is-essential-for-vcf-homelabs.md](blog/03-why-vmug-advantage-is-essential-for-vcf-homelabs.md) | **Article:** Why VMUG Advantage Is the #1 Investment for VCF 9.x Home Labs & VCP Certification                                                |

---

## ❓ Frequently Asked Questions

<details>
<summary><b>Can I use this if I DON'T have existing AD, CA, or DHCP servers?</b></summary>

**Yes!** Simply set `use_existing_infra = false` in `terraform/admin-inputs.tfvars`. Terraform will automatically deploy a lightweight 2 GB Linux VM running **BIND9 (A + PTR)** and **Chrony NTP** for you.

</details>

<details>
<summary><b>Will this work for VCP-VCF & VCP-VVF exam hands-on practice?</b></summary>

**Yes!** The default `vcp-vcf-eco` profile gives you a **3-node nested ESXi cluster**, **vSAN**, **vDS**, **vMotion/HA/DRS**, **NSX with real eBGP peering**, **Enterprise CA certificates**, and **SFTP backups**—covering ~90% of VCP-VCF hands-on objectives while saving ~67 GB RAM on a 128 GB host.

</details>

---

<div align="center">

### 🏢 Ready for Enterprise Production Architecture?

Check out the companion repository: **[VMware-VCF-9x — Production VCF 9.x Planning, Deployment, Upgrade & Backup/DR Guide](https://github.com/mvp-imran/VMware-VCF-9x)**

**Found this helpful for your VMware & vExpert learning journey?**
⭐ **Star this repo** • 🍴 **Fork it for your lab** • 💬 **Open an Issue/PR with your tips!**

</div>
