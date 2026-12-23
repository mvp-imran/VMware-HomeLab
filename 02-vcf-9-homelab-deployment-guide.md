# 02 — Step-by-Step VCF 9.x Deployment Guide for Home Lab (`SuperComputer`)

This guide walks you end-to-end through deploying **VMware Cloud Foundation (VCF) 9.x** on a single **128 GB RAM / 1 TB Disk** Home Lab host (`SuperComputer`), including the **single-host lab override**, **Broadcom depot token setup**, and **post-deployment RAM optimization**.

---

## Phase 1: Base Host & Infrastructure Services Preparation

### Step 1.1 — Install Base ESXi 9.x on `SuperComputer`
1. Download the **VMware ESXi 9.x ISO** from the Broadcom Support Portal (using your VMUG Advantage or evaluation entitlement).
2. Flash to USB (Rufus / Ventoy) and install ESXi onto `SuperComputer`.
3. Configure DCUI Management Network:
   - **IP:** `192.168.10.11/24` | **Gateway:** `192.168.10.1` | **DNS:** `192.168.10.2`
   - **Hostname:** `esxi01.homelab.local`
4. Enable **SSH** and **ESXi Shell** temporarily (Host → Actions → Services).
5. Configure **NTP** on ESXi (Manage → System → Time & date → Use Network Time Protocol → `192.168.10.2` and `pool.ntp.org`, Policy: *Start and stop with host*).
6. Regenerate the ESXi self-signed certificate so the CN/SAN matches `esxi01.homelab.local`:
   ```bash
   /sbin/generate-certificates
   /etc/init.d/hostd restart && /etc/init.d/vpxa restart
   ```

### Step 1.2 — Deploy Lab Router + DNS/NTP VMs (~2–4 GB RAM total)
1. **Router VM (VyOS or pfSense):** 1 vCPU, 1 GB RAM, 8 GB Thin Disk. Configure sub-interfaces/gateways for VLANs `10`, `20`, `30`, `40`, `50` with NAT to your home router for internet access.
2. **DNS & NTP VM (Ubuntu/Photon with BIND + Chrony, or Windows Server AD/DNS):** 2 vCPU, 2 GB RAM, 20 GB Thin Disk.
   - Create **every A and PTR record** from [01-homelab-architecture-and-sizing.md](01-homelab-architecture-and-sizing.md).
3. **Verify DNS & NTP before proceeding:** Run our pre-flight check script from your jump box:
   ```powershell
   .\scripts\homelab-prereq-check.ps1 -Domain "homelab.local" -DnsServer "192.168.10.2"
   ```

---

## Phase 2: Deploy & Configure the VCF Installer Appliance

### Step 2.1 — Deploy the VCF 9.x Installer OVA
1. Open the ESXi Host Client (`https://192.168.10.11/ui`).
2. Click **Create / Register VM** → **Deploy a virtual machine from an OVF or OVA file**.
3. Select the downloaded **VCF 9.x Installer OVA**.
4. **Storage:** Select your 1 TB NVMe datastore and choose **Thin Provisioning** *(critical for 1 TB lab!)*.
5. **Network:** Attach to the **Management** port group (`VLAN 10`).
6. **OVF Properties:**
   - Hostname: `vcf-installer.homelab.local`
   - IP: `192.168.10.20` | Netmask: `255.255.255.0` | Gateway: `192.168.10.1`
   - DNS: `192.168.10.2` | NTP: `192.168.10.2`
   - Set compliant 15+ character passwords for `root` and `admin`.
7. Power on the appliance and wait ~5 minutes for services to initialize.

### Step 2.2 — Apply the Single-Host Home Lab Override (Crucial!)
By default, the VCF 9.x Installer enforces a **minimum of 3 ESXi hosts for vSAN** (or 2 for external storage). Because `SuperComputer` is a single physical host, apply the well-known community lab override before launching the deployment wizard:

1. SSH into the VCF Installer appliance (`ssh vcf@192.168.10.20`, then `su -`).
2. Append the single-host feature flag (use the line matching your exact VCF 9.x build):
   ```bash
   # For VCF 9.0.0:
   echo "feature.vcf.internal.single.host.domain=true" >> /home/vcf/feature.properties

   # For VCF 9.0.1+ / 9.1.x:
   echo "feature.vcf.vgl-29121.single.host.domain=true" >> /home/vcf/feature.properties
   ```
3. Restart the VCF Installer/Operations service so the property takes effect:
   ```bash
   systemctl restart vcf-installer
   ```
   > **Note:** This flag is strictly for Home Lab / non-production testing. Never use it in production environments.

---

## Phase 3: Configure Broadcom Depot & Run VCF Bring-Up

### Step 3.1 — Connect Broadcom Download Token
1. Open the VCF Installer UI in your browser: `https://vcf-installer.homelab.local`
2. Log in with `admin@local` and your configured password.
3. Navigate to **Depot Settings**:
   - **Online Depot (Recommended if you have fast internet):** Enter your **Broadcom Download Token** generated from the Broadcom Support Portal (`support.broadcom.com` → My Downloads → Generate Token).
   - **Offline Depot (Recommended for 1 TB disk conservation):** Point to an external NAS/jump-box hosting the VCF 9.x offline bundle repository.
4. Download the required **VCF 9.x Install Binaries** (vCenter, NSX, SDDC Manager, VCF Operations, Fleet Manager).

### Step 3.2 — Launch the VCF 9.x Deployment Wizard
1. Click **Deploy VMware Cloud Foundation** → **New VCF Fleet**.
2. **Deployment Model:** Select **Simple (Single-Node)** to fit within 128 GB RAM.
3. **VCF Automation:** **Uncheck / Skip** VCF Automation (saves 96 GB RAM).
4. **General & DNS/NTP:** Enter `homelab.local`, DNS `192.168.10.2`, NTP `192.168.10.2`.
5. **VCF Operations & Fleet Manager:** Enter FQDNs and IPs from your IP table (`vcfops01`, `vcffleet01`, `vcfcoll01`).
6. **vCenter & NSX Manager:** Enter `vc01.homelab.local` (`192.168.10.21`) and `nsxmgr01.homelab.local` (`192.168.10.22`), deployment size = **Small / Medium (Lab minimum)**.
7. **Storage Selection:**
   - Choose **vSAN (Single-Host Thin)** if using a dedicated NVMe disk group/ESA device, **OR** **VMFS / NFS** if sharing the single 1 TB NVMe datastore.
   - Ensure **Thin Provisioning** is enabled.
8. **Host Configuration:** Add `esxi01.homelab.local` (`192.168.10.11`) with root credentials and accept the SSH thumbprint.
9. **Networking (vDS):** Map VLANs `10` (Mgmt), `20` (vMotion), `30` (vSAN), and `40` (Host Overlay).
10. **Run Pre-Validation:**
    - Review every check. Fix any DNS PTR, NTP skew, or password policy warnings until **100% green**.
11. Click **Deploy** and monitor progress (~90–150 minutes depending on NVMe speed).

---

## Phase 4: Post-Deployment Verification & 128 GB RAM Optimization

Once Bring-Up reports **Success**:

1. **Verify All Consoles:**
   - vCenter: `https://vc01.homelab.local/ui`
   - SDDC Manager: `https://sddc01.homelab.local`
   - NSX Manager: `https://nsxmgr01.homelab.local`
   - VCF Operations: `https://vcfops01.homelab.local`
2. **Take a Clean Baseline Backup:**
   - Configure **vCenter VAMI File-Based Backup** (`https://vc01.homelab.local:5480`) and **SDDC Manager SFTP Backup** to an external PC/NAS so you never lose your lab state.
3. **Reclaim RAM for Workload Testing (Optional Lab Tip):**
   - When you aren't actively testing VCF Operations dashboards, gracefully shut down `vcfops01` and `vcfcoll01` to free **~32 GB RAM** for NSX Edges, Kubernetes/Tanzu, or Terraform workload VMs.
   - Power them back on before running any VCF Lifecycle Management / Upgrade tasks!

---

## Common Home Lab Bring-Up Troubleshooting

| Error / Failure Stage | Root Cause | Quick Fix |
| :--- | :--- | :--- |
| **Host Validation Fails (<3 Hosts)** | Single-host flag not loaded | Verify `/home/vcf/feature.properties` syntax and restart `vcf-installer` service. |
| **DNS / PTR Pre-Check Fails** | Missing reverse lookup zone | Add `10.168.192.in-addr.arpa` PTR records for all hosts/appliances and flush DNS cache. |
| **NTP Skew / SSO Join Fails** | Time difference > 5 minutes | Sync `SuperComputer` BIOS clock and verify Chrony/NTP reachability on UDP 123. |
| **Out of Disk Space During Deploy** | Thick provisioning selected or bundles stored locally | Verify Thin Provisioning on datastore and move offline depot bundles to external USB/NAS. |
| **Broadcom Depot Auth Error (401/403)** | Expired or legacy credentials | Generate a fresh **Broadcom Download Token** and re-authenticate in Depot Settings. |
