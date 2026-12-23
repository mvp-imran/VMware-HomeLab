<#
.SYNOPSIS
    One-Click Enterprise Infrastructure Bootstrapper for VCF Home Lab (4 GB RAM VM).
.DESCRIPTION
    Run inside your consolidated Windows Server 2022/2025 VM (infra-ad-ca01) to install
    and configure all 5 required enterprise VCF services in a single minimal VM:
      1. Active Directory Domain Services (AD DS)
      2. Enterprise DNS (Forward A + Reverse PTR zones for all VCF/ESXi/NSX hosts)
      3. Enterprise Certificate Authority (ADCS Root CA + Web Enrollment for SDDC Manager)
      4. Authoritative NTP Server (W32Time)
      5. OpenSSH SFTP Server (for vCenter VAMI, NSX, and SDDC Manager Backups)
.EXAMPLE
    # Step 1: Promote AD DS + DNS (reboots once)
    .\setup-ad-dns-ca-sftp.ps1 -Phase PromoteAD -DomainName "homelab.local" -NetbiosName "HOMELAB"

    # Step 2 (After reboot): Configure DNS Records, Enterprise CA, NTP & SFTP
    .\setup-ad-dns-ca-sftp.ps1 -Phase ConfigureServices -DomainName "homelab.local"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("PromoteAD", "ConfigureServices")]
    [string]$Phase,

    [Parameter(Mandatory = $false)]
    [string]$DomainName = "homelab.local",

    [Parameter(Mandatory = $false)]
    [string]$NetbiosName = "HOMELAB",

    [Parameter(Mandatory = $false)]
    [string]$NetworkPrefix = "192.168.10",

    [Parameter(Mandatory = $false)]
    [string]$UpstreamNtp = "pool.ntp.org"
)

$ErrorActionPreference = "Stop"

if ($Phase -eq "PromoteAD") {
    Write-Host "[1/2] Installing AD-Domain-Services, DNS, and ADCS-Cert-Authority roles..." -ForegroundColor Cyan
    Install-WindowsFeature -Name AD-Domain-Services, DNS, ADCS-Cert-Authority, ADCS-Web-Enrollment -IncludeManagementTools

    Write-Host "[2/2] Promoting new Active Directory Forest ($DomainName)..." -ForegroundColor Cyan
    Write-Host "You will be prompted for a SafeModeAdministratorPassword (DSRM)." -ForegroundColor Yellow
    Install-ADDSForest `
        -DomainName $DomainName `
        -DomainNetbiosName $NetbiosName `
        -InstallDns:$true `
        -Force:$true
    exit 0
}

if ($Phase -eq "ConfigureServices") {
    Write-Host "=== [1/4] Creating DNS Reverse Lookup Zone & VCF A/PTR Records ===" -ForegroundColor Cyan
    $ReverseZone = "10.168.192.in-addr.arpa"
    if (-not (Get-DnsServerZone -Name $ReverseZone -ErrorAction SilentlyContinue)) {
        Add-DnsServerPrimaryZone -NetworkID "$NetworkPrefix.0/24" -ReplicationScope Forest
    }

    $Records = @{
        "rtr01"         = "$NetworkPrefix.1"
        "infra-ad-ca01" = "$NetworkPrefix.2"
        "esxi01"        = "$NetworkPrefix.11"
        "esxi02"        = "$NetworkPrefix.12"
        "esxi03"        = "$NetworkPrefix.13"
        "vcf-installer" = "$NetworkPrefix.20"
        "vc01"          = "$NetworkPrefix.21"
        "nsxmgr01"      = "$NetworkPrefix.22"
        "sddc01"        = "$NetworkPrefix.23"
        "vcfops01"      = "$NetworkPrefix.24"
        "vcffleet01"    = "$NetworkPrefix.25"
        "vcfcoll01"     = "$NetworkPrefix.26"
    }

    foreach ($HostName in $Records.Keys) {
        $IP = $Records[$HostName]
        Add-DnsServerResourceRecordA -ZoneName $DomainName -Name $HostName -IPv4Address $IP -CreatePtr -AllowUpdateAny -ErrorAction SilentlyContinue
        Write-Host "  + DNS A & PTR: $HostName.$DomainName -> $IP" -ForegroundColor Green
    }

    Write-Host "=== [2/4] Configuring Enterprise Root CA (ADCS) for VCF Certificates ===" -ForegroundColor Cyan
    Install-AdcsCertificationAuthority `
        -CAType EnterpriseRootCA `
        -CACommonName "$NetbiosName-Enterprise-Root-CA" `
        -KeyLength 2048 `
        -HashAlgorithmName SHA256 `
        -ValidityPeriod Years `
        -ValidityPeriodUnits 10 `
        -Force

    Install-AdcsWebEnrollment -Force
    Write-Host "  + Enterprise Root CA & Web Enrollment configured." -ForegroundColor Green

    Write-Host "=== [3/4] Configuring Authoritative NTP Server (W32Time) ===" -ForegroundColor Cyan
    w32tm /config /manualpeerlist:"$UpstreamNtp,0x8" /syncfromflags:manual /reliable:YES /update
    Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpServer" -Name "Enabled" -Value 1
    Restart-Service w32time
    New-NetFirewallRule -DisplayName "Allow NTP UDP 123" -Direction Inbound -Protocol UDP -LocalPort 123 -Action Allow -ErrorAction SilentlyContinue | Out-Null
    Write-Host "  + NTP Server active on UDP 123." -ForegroundColor Green

    Write-Host "=== [4/4] Installing OpenSSH SFTP Server for vCenter/NSX/SDDC Backups ===" -ForegroundColor Cyan
    Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
    Start-Service sshd
    Set-Service -Name sshd -StartupType Automatic
    New-Item -ItemType Directory -Path "C:\VCF-Backups" -Force | Out-Null
    Write-Host "  + SFTP Backup Target ready at C:\VCF-Backups (SSH Port 22)." -ForegroundColor Green

    Write-Host "`nALL 5 ENTERPRISE INFRA SERVICES READY IN 4 GB RAM!" -ForegroundColor Green
}
