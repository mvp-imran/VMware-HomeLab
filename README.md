# VMware-HomeLab: End-to-End VCF 9.x Deployment & Upgrade Guide (128 GB RAM / 1 TB Disk)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![VMware Cloud Foundation](https://img.shields.io/badge/VMware%20Cloud%20Foundation-9.x%20%7C%205.2.x-0091DA.svg)](#)
[![HomeLab Ready](https://img.shields.io/badge/HomeLab-128GB%20RAM%20%7C%201TB%20NVMe-success.svg)](#)

A practical, real-world, step-by-step **VMware Cloud Foundation (VCF)** Home Lab guide built for engineers, learners, and community builders running constrained single-host hardware (**128 GB RAM / 1 TB Disk**).

> **Companion Repository:** Looking for **Enterprise Production Architecture, Planning Workbooks, High Availability, Backup/DR, and VCP-VCF Study Guides**? Check out [VMware-VCP](https://github.com/mvp-imran/VMware-VCP).

---

## Reference Home Lab Hardware (`SuperComputer`)

This entire guide is engineered around a realistic single-node Home Lab server:

| Specification | Reference Lab Value | Engineering Strategy Applied |
| :--- | :--- | :--- |
| **HostName** | `SuperComputer` | Single physical bare-metal ESXi host (or Workstation/Proxmox nested base) |
| **Memory (RAM)** | **128 GB** | Simple (Single-Node) VCF 9.x Core Stack (~105 GB allocated) + **NVMe Memory Tiering**; skip VCF Automation (96 GB) |
| **Disk Space** | **1 TB (NVMe/SSD)** | **Mandatory Thin Provisioning** across all appliances + vSAN single-host override / local thin VMFS / NFS |
| **Network** | 1x/2x 1GbE–10GbE | Internal vSwitch/vDS with VLAN trunking (MTU 9000 for vSAN/Overlay) + lightweight Router/DNS/NTP VM |

---

## Architecture Overview (`SuperComputer` Single-Host VCF 9.x Lab)

```mermaid
flowchart TB
    subgraph HW["Physical Host: SuperComputer (128 GB RAM | 1 TB NVMe)"]
        subgraph Infra["Lab Infrastructure Services (~4 GB RAM)"]
            RTR["Router / NAT / BGP<br/>(VyOS / pfSense)"]
            DNS["DNS (A + PTR) & NTP<br/>(BIND / Windows AD / Photon)"]
        end

        subgraph VCF["VCF 9.x Management Domain (Simple Mode - Thin Provisioned)"]
            VC["vCenter Server<br/>4 vCPU | 21 GB RAM"]
            NSX["NSX Manager (Single Node)<br/>6 vCPU | 24 GB RAM"]
            SDDC["SDDC Manager / Installer<br/>4 vCPU | 16 GB RAM"]
            OPS["VCF Operations + Fleet Mgr + Collector<br/>12 vCPU | 44 GB RAM"]
        end

        subgraph Store["Storage Layer (1 TB Thin Pool)"]
            DS["NVMe Thin Datastore / Single-Host vSAN<br/>Actual Consumed: ~350–500 GB Thin"]
        end
    end

    Infra --> VCF
    VCF --> Store
```

---

## Repository Contents

| Guide / Script | Description |
| :--- | :--- |
| [deploy-homelab.ps1](deploy-homelab.ps1) / [deploy-homelab.sh](deploy-homelab.sh) | **One-Click Terraform Deployer** (Windows PowerShell & Linux/macOS) — deploys or destroys the complete production-feel Home Lab from a single input file. |
| [terraform/admin-inputs.tfvars.example](terraform/admin-inputs.tfvars.example) | **Single Admin Input File** — fill in your `SuperComputer` host IP, credentials, VLANs, IP plan, and lab profile (`nested-prod-feel` or `vcf-core-minimal`) in one place. |
| [terraform/](terraform/main.tf) | Modular Terraform IaC provisioning VLAN Trunk (4095), VyOS BGP/ToR Router, BIND9 (A+PTR) + Chrony NTP VM, 3x Nested ESXi 9.x thin hosts, and optional VCF 9.x Installer OVA. |
| [01-homelab-architecture-and-sizing.md](01-homelab-architecture-and-sizing.md) | Hardware reality check & **Minimum/Lowest Capacity Planning** for **128 GB RAM / 1 TB Disk** across both `nested-prod-feel` (~99 GB RAM) and `vcf-core-minimal` (~105 GB RAM). |
| [02-vcf-9-homelab-deployment-guide.md](02-vcf-9-homelab-deployment-guide.md) | Complete step-by-step **VCF 9.x greenfield deployment** on `SuperComputer`: base prep, DNS/NTP, VCF Installer OVA, single-host `feature.properties` override, Broadcom token depot, bring-up, and post-deploy tuning. |
| [03-vcf-5.2-to-9.x-homelab-upgrade-guide.md](03-vcf-5.2-to-9.x-homelab-upgrade-guide.md) | Step-by-step **in-place upgrade from VCF 5.2.x to VCF 9.x** in a home lab: snapshot/backup safety net, token auth update, Aria → VCF Operations transition, SDDC Manager, NSX, vCenter, ESXi, and NSX Edge upgrade sequence. |
| [scripts/setup-ad-dns-ca-sftp.ps1](scripts/setup-ad-dns-ca-sftp.ps1) | **5-in-1 Enterprise Infra Bootstrapper** — configures **Active Directory (AD DS), DNS (A+PTR), Enterprise Root CA (ADCS), NTP, and SFTP Backup Target** in one lean **4 GB RAM** VM! |
| [scripts/homelab-prereq-check.ps1](scripts/homelab-prereq-check.ps1) | PowerShell pre-flight verification script to test forward/reverse DNS (A & PTR), NTP reachability, and port connectivity before launching VCF Bring-Up or Upgrade. |

---

## One-Click Terraform Quick Start (Production-Feel on 128 GB / 1 TB)

1. **Copy the Single Admin Input File** and enter your `SuperComputer` details:
   ```powershell
   Copy-Item .\terraform\admin-inputs.tfvars.example .\terraform\admin-inputs.tfvars
   # Edit terraform/admin-inputs.tfvars (gitignored automatically so secrets never leak)
   ```
2. **Deploy the Entire Lab in One Click:**
   ```powershell
   # Windows PowerShell
   .\deploy-homelab.ps1

   # Or Linux / macOS
   chmod +x ./deploy-homelab.sh && ./deploy-homelab.sh
   ```
3. **What You Get Automatically (Real Production Practice Feel):**
   - **Production VLAN Segmentation:** Dedicated Management (`VLAN 10`), vMotion (`VLAN 20`, MTU 9000), vSAN (`VLAN 30`, MTU 9000), Host Overlay (`VLAN 40`, MTU 9000), and Edge BGP Uplink (`VLAN 50`, MTU 9000).
   - **Simulated Datacenter ToR Switch (VyOS):** Inter-VLAN routing, NAT internet, and **eBGP ASN 65000** ready for real **NSX Tier-0 North-South BGP peering**.
   - **Auto-Configured DNS (A + PTR) & NTP:** Cloud-init builds BIND9 forward/reverse zones + Chrony NTP for every lab host and VCF appliance automatically.
   - **3-Node Nested ESXi 9.x Cluster (`nested-prod-feel`):** Thin-provisioned with virtual SSD/NVMe flags so you can practice real **vSphere HA, DRS, vMotion, 3-node vSAN, NSX Multi-TEP, and rolling upgrades** on a single 128 GB box!
4. **Validate & Run VCF Bring-Up:** Run `.\scripts\homelab-prereq-check.ps1` and follow [02-vcf-9-homelab-deployment-guide.md](02-vcf-9-homelab-deployment-guide.md).

---

## Disclaimer & Community Learning

- Single-host overrides (`feature.properties`), nested ESXi, and memory overcommitment are **strictly for Home Lab learning, testing, and skill sharing**—never use unsupported lab overrides in production.
- For **100% Broadcom-supported Production Deployment & Upgrade standards**, refer to the companion [VMware-VCP](https://github.com/mvp-imran/VMware-VCP) repository.

## Contributing
Pull requests, troubleshooting notes, and lab optimization tips are welcome! Star ⭐ this repo if it helps your VMware learning journey.
