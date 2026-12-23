<#
.SYNOPSIS
    One-Click Existing Windows AD / DNS / DHCP / CA / SFTP Integration Script for VMware-HomeLab.
.DESCRIPTION
    Run this script on your EXISTING Windows Active Directory / DNS / DHCP / CA server
    (e.g., on 192.168.1.10) to automatically prepare everything required by VCF 9.x & VCP Home Lab:
      1. Creates Forward Lookup Zone (if missing) and all Lab A records.
      2. Creates Reverse Lookup Zone (192.168.10.0/24) and matching PTR records.
      3. Creates the NSX Host Overlay TEP DHCP Scope (VLAN 40: 192.168.40.50-192.168.40.150).
      4. Verifies Enterprise CA (CertSvc) & OpenSSH/SFTP Backup readiness.
.EXAMPLE
    .\setup-ad-dns-ca-sftp.ps1 -Domain "homelab.local" -DnsServerIp "192.168.1.10"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$Domain = "homelab.local",

    [Parameter(Mandatory = $false)]
    [string]$DnsServerIp = "192.168.1.10",

    [Parameter(Mandatory = $false)]
    [string]$MgmtSubnet = "192.168.10.0/24",

    [Parameter(Mandatory = $false)]
    [switch]$CreateNsxTepDhcpScope = $true
)

$ErrorActionPreference = "Continue"

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  VMware-HomeLab | Existing AD / DNS / DHCP / CA / SFTP Integrator" -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan

# Lab DNS Records matching terraform/admin-inputs.tfvars
$DnsRecords = @(
    @{ Host = "rtr01";         IP = "192.168.10.1"  },
    @{ Host = "esxi01";        IP = "192.168.10.11" },
    @{ Host = "esxi02";        IP = "192.168.10.12" },
    @{ Host = "esxi03";        IP = "192.168.10.13" },
    @{ Host = "vcf-installer"; IP = "192.168.10.20" },
    @{ Host = "vc01";          IP = "192.168.10.21" },
    @{ Host = "nsxmgr01";      IP = "192.168.10.22" },
    @{ Host = "sddc01";        IP = "192.168.10.23" },
    @{ Host = "vcfops01";      IP = "192.168.10.24" },
    @{ Host = "vcffleet01";    IP = "192.168.10.25" },
    @{ Host = "vcfcoll01";     IP = "192.168.10.26" }
)

# 1. Forward & Reverse DNS Zones + Records
if (Get-Module -ListAvailable -Name DnsServer) {
    Import-Module DnsServer
    Write-Host "`n[1/4] Configuring Forward & Reverse DNS Zones ($Domain & $MgmtSubnet)..." -ForegroundColor Yellow

    if (-not (Get-DnsServerZone -Name $Domain -ErrorAction SilentlyContinue)) {
        Add-DnsServerPrimaryZone -Name $Domain -ReplicationScope Domain
        Write-Host "  + Created Forward Zone: $Domain" -ForegroundColor Green
    }

    if (-not (Get-DnsServerZone -Name "10.168.192.in-addr.arpa" -ErrorAction SilentlyContinue)) {
        Add-DnsServerPrimaryZone -NetworkID $MgmtSubnet -ReplicationScope Domain
        Write-Host "  + Created Reverse Zone: 10.168.192.in-addr.arpa" -ForegroundColor Green
    }

    foreach ($Rec in $DnsRecords) {
        $Existing = Get-DnsServerResourceRecord -ZoneName $Domain -Name $Rec.Host -RRType A -ErrorAction SilentlyContinue
        if (-not $Existing) {
            Add-DnsServerResourceRecordA -ZoneName $Domain -Name $Rec.Host -IPv4Address $Rec.IP -CreatePtr
            Write-Host ("  + Added A + PTR: {0}.{1} <-> {2}" -f $Rec.Host, $Domain, $Rec.IP) -ForegroundColor Green
        } else {
            Write-Host ("  = Exists:        {0}.{1} ({2})" -f $Rec.Host, $Domain, $Rec.IP) -ForegroundColor Gray
        }
    }
} else {
    Write-Host "[WARN] DnsServer PowerShell module not found. Run this script on your Windows AD/DNS Server." -ForegroundColor Yellow
}

# 2. DHCP Scope for NSX Host Overlay TEPs (VLAN 40 relayed via VyOS)
if ($CreateNsxTepDhcpScope -and (Get-Module -ListAvailable -Name DhcpServer)) {
    Import-Module DhcpServer
    Write-Host "`n[2/4] Configuring NSX Host Overlay TEP DHCP Scope (VLAN 40: 192.168.40.0/24)..." -ForegroundColor Yellow

    $ScopeId = "192.168.40.0"
    if (-not (Get-DhcpServerv4Scope -ScopeId $ScopeId -ErrorAction SilentlyContinue)) {
        Add-DhcpServerv4Scope -Name "VCF-Lab-NSX-Host-TEP-VLAN40" `
            -StartRange "192.168.40.50" `
            -EndRange "192.168.40.150" `
            -SubnetMask "255.255.255.0" `
            -State Active
        Set-DhcpServerv4OptionValue -ScopeId $ScopeId -Router "192.168.40.1" -DnsServer $DnsServerIp -DnsDomain $Domain
        Write-Host "  + Created & Activated DHCP Scope: 192.168.40.50-150 (Router: 192.168.40.1)" -ForegroundColor Green
    } else {
        Write-Host "  = DHCP Scope $ScopeId already exists." -ForegroundColor Gray
    }
} else {
    Write-Host "`n[2/4] Skipping DHCP Scope (DhcpServer module not present on this host)." -ForegroundColor Gray
}

# 3. Verify Enterprise CA (ADCS) Service
Write-Host "`n[3/4] Checking Enterprise Certificate Authority (CertSvc)..." -ForegroundColor Yellow
$CaSvc = Get-Service -Name "CertSvc" -ErrorAction SilentlyContinue
if ($CaSvc -and $CaSvc.Status -eq "Running") {
    Write-Host "  [PASS] Microsoft Enterprise CA (CertSvc) is RUNNING. Ready for SDDC Manager / vCenter CA integration!" -ForegroundColor Green
} else {
    Write-Host "  [INFO] CertSvc not running on this host (if CA is on another server, verify HTTPS/RPC reachability)." -ForegroundColor Gray
}

# 4. Verify SFTP Backup Service (OpenSSH Server)
Write-Host "`n[4/4] Checking OpenSSH SFTP Service (for vCenter / NSX / SDDC Backups)..." -ForegroundColor Yellow
$SshSvc = Get-Service -Name "sshd" -ErrorAction SilentlyContinue
if ($SshSvc -and $SshSvc.Status -eq "Running") {
    Write-Host "  [PASS] OpenSSH/SFTP (sshd) is RUNNING. Ready for VCF automated backups!" -ForegroundColor Green
} else {
    Write-Host "  [INFO] OpenSSH Server (sshd) not active here. Install OpenSSH.Server or point admin-inputs.tfvars to your SFTP host." -ForegroundColor Gray
}

Write-Host "`n======================================================================" -ForegroundColor Cyan
Write-Host "  Existing Infra Integration Complete! Run homelab-prereq-check.ps1 next." -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan
