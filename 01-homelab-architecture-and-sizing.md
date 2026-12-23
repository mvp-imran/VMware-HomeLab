# 01 — Home Lab Architecture, Sizing & Reality Check (`SuperComputer`: 128 GB RAM / 1 TB Disk)

Deploying **VMware Cloud Foundation (VCF) 9.x** on a single physical host with **128 GB RAM and 1 TB disk** requires smart engineering. This guide explains the exact resource math, what fits, what to skip, and how to design your lab network so Bring-Up succeeds on the first try.

---

## 0. Minimum / Lowest Capacity Profiles (Save 60–75 GB RAM for Other Projects!)

To deliver a **real enterprise production feel** (including **Active Directory, Enterprise CA, DNS, NTP, SFTP Backups, BGP ToR, and 3-Node VCF/vSphere/vSAN/NSX**) while keeping **over half of `SuperComputer` (128 GB RAM / 1 TB Disk) FREE for other projects**, the Terraform stack (`terraform/admin-inputs.tfvars`) supports three profiles:

| Profile (`lab_profile`) | Topology Deployed | Always-On RAM Used | Free RAM Left on 128 GB Host | Actual Thin Disk Used | Best For |
| :--- | :--- | :---: | :---: | :---: | :--- |
| **`vcf-lean-shared`** *(Default — Lowest Footprint)* | **1x Consolidated Windows AD/DNS/CA/NTP/SFTP** (4 GB) + **VyOS BGP ToR** (1 GB) + **3x Nested ESXi 9.x** (16 GB each = 48 GB) | **53 GB** *(67 GB with vCenter Tiny)* | **61–75 GB FREE!** | **~120–240 GB Thin** *(~760 GB Free!)* | **Sharing `SuperComputer` with other labs** (K8s, AI, DevOps) while practicing 90% of VCF/VCP skills! |
| **`nested-prod-feel`** | AD/DNS/CA/NTP/SFTP (4 GB) + VyOS BGP ToR (1 GB) + **3x Nested ESXi 9.x** (32 GB each = 96 GB) | **101 GB** | **~27 GB Free** | **~180–350 GB Thin** | Running heavier nested workloads + NSX simultaneously |
| **`vcf-core-minimal`** | AD/DNS/CA/NTP/SFTP (4 GB) + VyOS ToR (1 GB) + Single-Host VCF 9.x Core Stack (Simple Mode) | **108 GB** | **~20 GB Free** | **~240–450 GB Thin** | Full VCF 9.x Installer Bring-Up & VCF 5.2 → 9.x in-place upgrades |

### How `vcf-lean-shared` Saves Massive RAM Without Losing Production Realism
1. **5-in-1 Enterprise Infra VM (`infra-ad-ca01` — Only 4 GB RAM!):** Instead of running separate VMs for AD, DNS, Enterprise CA, NTP, and SFTP Backup, one lean Windows Server VM (configured in one click via `scripts/setup-ad-dns-ca-sftp.ps1`) provides **all 5 production services**:
   - **Active Directory (AD DS)** for vCenter/VCF Identity Broker/NSX RBAC & LDAPS
   - **DNS (Forward A + Reverse PTR)** for all VCF/ESXi/NSX records
   - **Enterprise Root CA (ADCS)** for real **CA-signed certificate replacement** in SDDC Manager, vCenter & NSX
   - **Authoritative NTP** (`UDP 123`)
   - **SFTP Server** (`C:\VCF-Backups`) for automated vCenter VAMI (`:5480`), NSX, and SDDC Manager backups
2. **On-Demand Management Plane Strategy:** Keep the **53 GB core** running (or **67 GB** with vCenter Tiny), and power on **NSX Manager (+16–24 GB)**, **SDDC Manager (+16 GB)**, or **VCF Operations (+16 GB)** *only when practicing that specific module*—then shut them down cleanly so **60–75 GB RAM stays free** for your other workloads!

---

## 1. VCF 9.x Simple (Single-Node) Resource Breakdown

VCF 9.x supports a **Simple (Single-Node)** deployment model for non-HA lab/PoC environments. Here is the baseline footprint of each VCF 9.x management component:

| Component | vCPU | Allocated RAM | Provisioned Disk (Thick) | Actual Thin Disk Used (Fresh) | Deploy on 128 GB Lab? |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **vCenter Server** | 4 | 21 GB | ~642 GB | ~45–60 GB | **Yes (Required)** |
| **NSX Manager (1-Node)** | 6 | 24 GB | 300 GB | ~35–50 GB | **Yes (Required)** |
| **SDDC Manager / VCF Installer** | 4 | 16 GB | ~931 GB | ~40–60 GB | **Yes (Required)** |
| **VCF Operations** | 4 | 16 GB | ~290 GB | ~30–45 GB | **Yes (Required)** |
| **VCF Operations Collector** | 4 | 16 GB | ~280 GB | ~20–30 GB | **Yes (Required)** |
| **VCF Operations Fleet Manager** | 4 | 12 GB | ~206 GB | ~20–30 GB | **Yes (Required)** |
| **VCF Automation (Optional)** | 24 | 96 GB | ~626 GB | ~60–90 GB | **NO — Skip on 128 GB** |
| **TOTAL (Core Stack Only)** | **26 vCPU** | **105 GB RAM** | **~2.65 TB Thick** | **~190–275 GB Thin** | **Fits on `SuperComputer`!** |
| **TOTAL (With VCF Automation)** | **50 vCPU** | **201 GB RAM** | **~3.28 TB Thick** | **~250–365 GB Thin** | Requires 256 GB+ RAM |

---

## 2. Solving the Two Hardware Constraints on `SuperComputer`

### Constraint A: 128 GB Physical RAM vs. ~105 GB Core Stack
- **Headroom:** ~23 GB remains for ESXi hypervisor overhead, vSAN memory, and your infrastructure VMs (Router + DNS/NTP).
- **Solutions:**
  1. **Skip VCF Automation:** Do **not** deploy VCF Automation on a 128 GB single host (it demands 96 GB RAM alone).
  2. **Enable NVMe Memory Tiering (ESXi 8.0 U3+ / 9.x):** If `SuperComputer` has an extra NVMe drive (or partition), ESXi NVMe Memory Tiering can extend effective memory capacity up to 100–200% for lab workloads.
  3. **Power-Manage Optional Components:** Once Bring-Up completes, you can keep **VCF Operations / Collector** powered off during daily vSphere/NSX/Terraform testing to reclaim **~32–44 GB RAM** for nested workload VMs!

### Constraint B: 1 TB Disk Space vs. ~2.65 TB Thick Provisioned Disk
- **Why Thick Fails:** Thick-provisioning the VCF 9.x appliances immediately demands >2.6 TB and will fail Bring-Up on a 1 TB drive.
- **Solutions:**
  1. **Mandatory Thin Provisioning:** All appliances deployed via the VCF Installer / vSAN thin policy only consume **~200–300 GB actual disk** initially (growing to ~450–550 GB after downloading upgrade bundles).
  2. **Bundle Hygiene:** Keep your **Broadcom Offline Depot / Upgrade Bundles** on an external USB SSD or NAS (via NFS/SMB) rather than filling the 1 TB internal NVMe.
  3. **Snapshot Discipline:** Never leave VM snapshots active for days—consolidate/delete snapshots immediately after lab tests or upgrades.

---

## 3. Recommended Home Lab Network & VLAN Plan

Even in a single-host lab, **proper VLAN segmentation, DNS (A + PTR), and NTP are non-negotiable**—the VCF Installer pre-checks will block deployment if forward/reverse DNS or NTP fails.

| Network Purpose | VLAN ID | Subnet (CIDR) | Gateway | MTU | Notes |
| :--- | :---: | :--- | :--- | :---: | :--- |
| **Management** | `10` | `192.168.10.0/24` | `192.168.10.1` | 1500 | ESXi, vCenter, NSX Mgr, SDDC Mgr, VCF Ops |
| **vMotion** | `20` | `192.168.20.0/24` | `192.168.20.1` | 9000 | vMotion VMkernel traffic |
| **vSAN** | `30` | `192.168.30.0/24` | `192.168.30.1` | 9000 | vSAN VMkernel traffic |
| **Host Overlay (GENEVE)** | `40` | `192.168.40.0/24` | `192.168.40.1` | 9000 | NSX Host TEP pool (DHCP or static IP pool) |
| **Edge Overlay / Uplink** | `50` | `192.168.50.0/24` | `192.168.50.1` | 9000 | NSX Edge TEP & Tier-0 BGP uplink |

---

## 4. Reference IP & FQDN Table (Domain: `homelab.local`)

Create **both A (Forward) and PTR (Reverse)** records in your DNS server before starting Bring-Up:

| Component | Hostname / FQDN | IP Address |
| :--- | :--- | :--- |
| **Router / Gateway** | `rtr01.homelab.local` | `192.168.10.1` |
| **DNS & NTP Server** | `dns01.homelab.local` | `192.168.10.2` |
| **Physical / Lab ESXi Host** | `esxi01.homelab.local` (`SuperComputer`) | `192.168.10.11` |
| **VCF Installer Appliance** | `vcf-installer.homelab.local` | `192.168.10.20` |
| **vCenter Server** | `vc01.homelab.local` | `192.168.10.21` |
| **NSX Manager (Single Node)** | `nsxmgr01.homelab.local` | `192.168.10.22` |
| **SDDC Manager** | `sddc01.homelab.local` | `192.168.10.23` |
| **VCF Operations** | `vcfops01.homelab.local` | `192.168.10.24` |
| **VCF Ops Fleet Manager** | `vcffleet01.homelab.local` | `192.168.10.25` |
| **VCF Ops Collector** | `vcfcoll01.homelab.local` | `192.168.10.26` |

---

## 5. Password Policy Prerequisite (VCF 9.x Strict Baseline)

VCF 9.x enforces strict password complexity across all deployed appliances. Prepare your lab credentials in advance:
- **Length:** Minimum **15 characters** (recommended: 16–20 characters).
- **Complexity:** At least 1 uppercase, 1 lowercase, 1 digit, and 1 allowed special character (`! @ # $ % ^ *`).
- **Avoid:** Spaces, quotes (`' "`), backslashes (`\`), or dictionary words containing `vmware`, `admin`, or `root`.
